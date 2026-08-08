import SwiftUI

/// The contents of the floating overlay: recent key presses flowing into
/// whatever shape the panel has been dragged to. Rows fill from the bottom, so
/// the key you just pressed is always the one you can see; once the panel runs
/// out of room the oldest rows drop out whole, so nothing is ever half shown.
///
/// Nothing here draws the panel itself. The keys are meant to look like they
/// are floating on the desktop, so the frame around them only appears when the
/// pointer is over it.
///
/// The typing effects sit either side of that: the keys take the kick and the
/// glow, and a canvas above them draws whatever has been thrown. A key's life
/// is split into three, and each part allows something different. Arriving, it
/// pops and the stack gives - and then it is left alone, because for as long as
/// it is on screen to be read, nothing may be drawn over it. Leaving, it can
/// come apart however it likes: it has already been read.
struct OverlayView: View {

    /// The space chip frames are measured in, shared with the canvas that
    /// throws specks from them.
    private static let space = "overlay"

    let session: Session
    let chrome: OverlayChrome
    let trust: TrustState
    let effects: TypingEffects

    var body: some View {
        ZStack {
            VStack(spacing: 8) {
                // Without the permission the panel still twitches with clicks and
                // modifiers, which reads as "the app is broken". Say what is wrong
                // where the user is already looking.
                if !trust.isTrusted { permissionWarning }

                if session.recent.isEmpty {
                    idleHint
                } else {
                    strokes.modifier(ImpactMotion(effects: effects))
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if effects.intensity.isOn {
                ParticleCanvas(effects: effects, tints: effects.theme.particleTints)
            }
        }
        .coordinateSpace(name: Self.space)
        .background {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: OverlayGeometryKey.self,
                    value: OverlayGeometry(bounds: proxy.size)
                )
            }
        }
        .onPreferenceChange(OverlayGeometryKey.self) { geometry in
            effects.updateFrames(geometry.chips, bounds: geometry.bounds)
        }
        .onChange(of: session.recent.map(\.id)) {
            effects.sync(with: session.recent)
        }
    }

    private var strokes: some View {
        FlowLayout(spacing: 8) {
            ForEach(session.recent) { stroke in
                KeyChip(stroke: stroke, accent: effects.theme.color, pops: effects.intensity.isOn)
                    .reportingFrame(id: stroke.id, in: Self.space, while: effects.intensity.isOn)
                    .transition(.asymmetric(insertion: insertion, removal: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        // The layout parks rows it has no room for far above the panel; this is
        // what keeps them there rather than letting them draw over the desktop.
        .clipped()
    }

    /// With the effects on, the chip owns its own scale so it can overshoot and
    /// settle; two scales converging on 1 from opposite sides would fight.
    private var insertion: AnyTransition {
        effects.intensity.isOn ? .opacity : .scale(scale: 0.6).combined(with: .opacity)
    }

    /// Carries its own shadows for the same reason the chips do: there is no
    /// panel behind it most of the time.
    private var permissionWarning: some View {
        VStack(spacing: 3) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color(red: 1, green: 0.79, blue: 0.29))

            Text("Keyboard access off")
                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Click to enable ClickTracker in Accessibility settings")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.75))
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .shadow(color: .black.opacity(0.85), radius: 1.5)
        .shadow(color: .black.opacity(0.55), radius: 5)
        .contentShape(.rect)
        .onTapGesture { KeyMonitor.openAccessibilitySettings() }
        .help("Open Privacy & Security › Accessibility")
    }

    /// With nothing typed and the pointer away, the panel shows nothing at all.
    /// Hovering it is what confirms you have found the thing.
    private var idleHint: some View {
        Image(systemName: "keyboard")
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(.white.opacity(0.4))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(chrome.isHovered ? 1 : 0)
            .animation(.easeInOut(duration: 0.18), value: chrome.isHovered)
    }

}

/// The kick and the glow, applied to the stack of keys as a whole.
///
/// Both are deliberately applied here rather than per chip. A hundred and fifty
/// chips each animating their own offset would be a hundred and fifty things
/// for the layout to keep track of; one stack that gives when it is struck
/// reads as the same thing and costs one modifier.
private struct ImpactMotion: ViewModifier {

    let effects: TypingEffects

    func body(content: Content) -> some View {
        // Pulled out of the observable before the keyframes are built, so the
        // animation runs against the value that triggered it.
        let impulse = effects.impulse
        let heat = effects.heat

        content
            .compositingGroup()
            // Traces the glyphs rather than boxing them: the panel is invisible
            // most of the time, so the only thing there is to light up is the
            // keys themselves.
            .shadow(color: effects.theme.color.opacity(heat * 0.8), radius: 4 + 14 * heat)
            .keyframeAnimator(initialValue: CGFloat.zero, trigger: impulse) { view, offset in
                view.offset(y: offset)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(impulse.amount, duration: 0.05)
                    SpringKeyframe(0, duration: 0.42, spring: .bouncy)
                }
            }
    }
}

/// A single key, or key combination. It carries its own contrast rather than
/// relying on a panel behind it: a tight shadow to cut an edge against light
/// backgrounds, and a soft one to lift it off busy ones.
private struct KeyChip: View {

    /// Where the chip starts before it settles. Big enough to read as a landing
    /// rather than as a fade, small enough that the glyph is legible the whole
    /// way down.
    private static let landingScale: CGFloat = 1.34

    let stroke: DisplayStroke
    let accent: Color
    let pops: Bool

    @State private var landed = false

    /// How wide a shortcut's name is allowed to get. Past this it truncates
    /// rather than widening: the panel is a few inches across, and one chip
    /// wide enough to hold `Paste and Match Style` would push a row of ordinary
    /// keys off the screen to say something the chord above it already implies.
    private static let actionWidth: CGFloat = 132

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 3) {
                Text(stroke.label)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(stroke.isModifierOnly ? 0.72 : 1))

                if stroke.repeatCount > 1 {
                    Text("×\(stroke.repeatCount)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.65))
                        .monospacedDigit()
                }
            }

            // Under the chord rather than beside it. The chord is what was
            // pressed and the name is what it did, and stacking them keeps a
            // named shortcut one chip wide instead of one chip long.
            if let action = stroke.action {
                Text(action)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: Self.actionWidth, alignment: .leading)
            }
        }
        .fixedSize(horizontal: stroke.action == nil, vertical: true)
        .shadow(color: .black.opacity(0.85), radius: 1.5)
        .shadow(color: .black.opacity(0.55), radius: 5)
        .scaleEffect(landed ? 1 : Self.landingScale)
        // A bloom in the theme colour that is gone by the time the chip has
        // settled, so the key flashes as it lands and then sits there plainly.
        .shadow(color: accent.opacity(landed ? 0 : 0.85), radius: landed ? 0 : 12)
        // A held key bumps the ×N of a chip that is already there and so never
        // lands again. Without this, holding a key would be the one way to type
        // that the panel did not react to at all.
        .keyframeAnimator(initialValue: CGFloat(1), trigger: stroke.repeatCount) { view, scale in
            view.scaleEffect(scale)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(1.16, duration: 0.06)
                SpringKeyframe(1, duration: 0.3, spring: .bouncy)
            }
        }
        .onAppear {
            guard pops else { return landed = true }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.52)) { landed = true }
        }
    }
}

// MARK: - Chip geometry

/// The panel's size, and where each chip sits inside it.
///
/// Both travel up the same preference so they arrive together: a chip frame is
/// meaningless without the bounds to judge whether it is on screen, and two
/// preferences would deliver them a layout pass apart.
struct OverlayGeometry: Equatable {
    var bounds: CGSize = .zero
    var chips: [Int: CGRect] = [:]
}

struct OverlayGeometryKey: PreferenceKey {
    static let defaultValue = OverlayGeometry()

    static func reduce(value: inout OverlayGeometry, nextValue: () -> OverlayGeometry) {
        let next = nextValue()
        // Order between the bounds reader and the chips is not promised, so
        // each field is merged rather than overwritten.
        if next.bounds != .zero { value.bounds = next.bounds }
        value.chips.merge(next.chips) { _, new in new }
    }
}

private extension View {
    /// Reports where this chip landed, so a burst thrown from it starts in the
    /// right place - including the burst thrown as it leaves, which is the one
    /// moment there is nothing left to measure.
    func reportingFrame(id: Int, in space: String, while enabled: Bool) -> some View {
        background {
            if enabled {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: OverlayGeometryKey.self,
                        value: OverlayGeometry(chips: [id: proxy.frame(in: .named(space))])
                    )
                }
            }
        }
    }
}

/// Lays subviews out left to right, wrapping to a new row when the next one
/// would not fit. A narrow panel becomes a single column, a wide one a single
/// row, with no special cases for either.
///
/// Rows fill from the bottom, and only the rows that fit whole are shown: the
/// key just pressed is always on screen, and the panel never displays a row of
/// glyphs cut through the middle.
private struct FlowLayout: Layout {

    /// Where rows that did not make the cut are put. Every subview has to be
    /// placed exactly once, so the ones with no room are parked far above the
    /// panel instead of being left unplaced - they are clipped away entirely
    /// rather than peeking over the top edge.
    private static let offstage: CGFloat = -10_000

    var spacing: CGFloat = 8

    private var flow: ChipFlow { ChipFlow(spacing: spacing) }

    /// Never taller than it was offered: the panel is a fixed size the user
    /// chose, and content is dropped to fit it rather than the other way round.
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let rows = flow.rows(for: sizes(of: subviews), width: width)
        let visible = flow.visibleRows(rows, within: proposal.height ?? .infinity)
        return CGSize(width: width, height: flow.height(of: visible))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let sizes = sizes(of: subviews)
        let rows = flow.rows(for: sizes, width: bounds.width)
        let visible = flow.visibleRows(rows, within: bounds.height)

        for index in rows.indices where index < visible.startIndex {
            for subview in rows[index].indices {
                subviews[subview].place(
                    at: CGPoint(x: bounds.minX, y: Self.offstage),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(sizes[subview])
                )
            }
        }

        // Pinned to the bottom edge, so the newest row sits where the eye
        // already is and a half-empty panel grows upward.
        var y = bounds.maxY - flow.height(of: visible)
        for row in visible {
            var x = bounds.minX
            for index in row.indices {
                let size = sizes[index]
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func sizes(of subviews: Subviews) -> [CGSize] {
        subviews.map { $0.sizeThatFits(.unspecified) }
    }
}
