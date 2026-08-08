import SwiftUI

/// A drawn keyboard and mouse showing where the presses landed.
///
/// Two things are layered on them: a standing heat tint from the session's
/// per-key totals, and a bright flash for whatever the replay is passing over
/// right now.
struct VirtualKeyboardView: View {
    /// Presses per key code, already normalised to 0...1.
    let heat: [UInt16: Double]
    /// Key codes lit by the replay playhead.
    let active: Set<UInt16>
    /// Colour used for heat and for the flash under the playhead.
    let tint: Color

    /// Spacing between keys, in units. Taken out of each key's own cell so
    /// every row lines up exactly, whatever mix of key widths it holds.
    private let gap: CGFloat = 0.07

    var body: some View {
        GeometryReader { geometry in
            // Scaled to whichever dimension runs out first, so the whole board
            // is visible at any window size rather than being cropped.
            let unit = min(
                geometry.size.width / KeyboardLayout.unitsPerRow,
                geometry.size.height / KeyboardLayout.contentHeightUnits
            )
            VStack(spacing: 0) {
                ForEach(KeyboardLayout.rows) { row in
                    rowView(row, unit: unit)
                }
                MouseView(
                    unit: unit,
                    tint: tint,
                    leftHeat: heat[KeyNamer.Mouse.leftKeyCode] ?? 0,
                    rightHeat: heat[KeyNamer.Mouse.rightKeyCode] ?? 0,
                    isLeftActive: active.contains(KeyNamer.Mouse.leftKeyCode),
                    isRightActive: active.contains(KeyNamer.Mouse.rightKeyCode)
                )
                .padding(.top, KeyboardLayout.mouseGapUnits * unit)
            }
            .frame(
                width: unit * KeyboardLayout.unitsPerRow,
                height: unit * KeyboardLayout.contentHeightUnits
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func rowView(_ row: KeyboardLayout.Row, unit: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(row.slots) { slot in
                slotView(slot, unit: unit)
                    .frame(width: slot.width * unit, height: row.height * unit)
            }
        }
    }

    @ViewBuilder
    private func slotView(_ slot: KeyboardLayout.Slot, unit: CGFloat) -> some View {
        switch slot {
        case .key(let cap):
            KeyCapView(cap: cap, unit: unit, tint: tint, heat: heat[cap.keyCode] ?? 0, isActive: active.contains(cap.keyCode))
                .padding(gap * unit / 2)

        case .stacked(let top, let bottom):
            VStack(spacing: 0) {
                KeyCapView(cap: top, unit: unit, tint: tint, heat: heat[top.keyCode] ?? 0, isActive: active.contains(top.keyCode))
                    .padding(gap * unit / 2)
                KeyCapView(cap: bottom, unit: unit, tint: tint, heat: heat[bottom.keyCode] ?? 0, isActive: active.contains(bottom.keyCode))
                    .padding(gap * unit / 2)
            }

        case .gap:
            Color.clear
        }
    }
}

/// Shared colouring, so a mouse button and a key report the same amount of use
/// with the same shade.
enum KeyTint {
    static func fill(heat: Double, isActive: Bool, tint: Color) -> Color {
        guard !isActive else { return tint }
        // Square-rooted so the long tail of rarely-used keys stays visible
        // instead of washing out next to the space bar.
        return tint.opacity(heat > 0 ? 0.08 + 0.42 * sqrt(heat) : 0.04)
    }

    static func border(isActive: Bool) -> Color {
        isActive ? .white.opacity(0.7) : .primary.opacity(0.12)
    }

    static func label(isActive: Bool) -> AnyShapeStyle {
        isActive ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary)
    }
}

private struct KeyCapView: View {
    let cap: KeyboardLayout.KeyCap
    let unit: CGFloat
    let tint: Color
    let heat: Double
    let isActive: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: unit * 0.14, style: .continuous)
            .fill(KeyTint.fill(heat: heat, isActive: isActive, tint: tint))
            .overlay {
                RoundedRectangle(cornerRadius: unit * 0.14, style: .continuous)
                    .strokeBorder(KeyTint.border(isActive: isActive), lineWidth: isActive ? 1.5 : 1)
            }
            .overlay {
                Text(cap.label)
                    .font(.system(
                        size: unit * (cap.isWordLabel ? 0.2 : 0.3),
                        weight: isActive ? .bold : .medium,
                        design: .rounded
                    ))
                    .foregroundStyle(KeyTint.label(isActive: isActive))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, unit * 0.08)
            }
            .animation(.easeOut(duration: 0.09), value: isActive)
    }
}

/// The mouse, drawn as a mouse: a rounded body with the two buttons split
/// across its top. Clicks are not keys and should not have to look like them.
private struct MouseView: View {
    let unit: CGFloat
    let tint: Color
    let leftHeat: Double
    let rightHeat: Double
    let isLeftActive: Bool
    let isRightActive: Bool

    var body: some View {
        let width = unit * KeyboardLayout.mouseWidthUnits
        let height = unit * KeyboardLayout.mouseHeightUnits
        let shape = RoundedRectangle(cornerRadius: width * 0.46, style: .continuous)

        VStack(spacing: 0) {
            HStack(spacing: 0) {
                button(label: "L", heat: leftHeat, isActive: isLeftActive)
                divider(vertical: true)
                button(label: "R", heat: rightHeat, isActive: isRightActive)
            }
            .frame(height: height * 0.44)

            divider(vertical: false)

            Rectangle()
                .fill(KeyTint.fill(heat: 0, isActive: false, tint: tint))
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color.primary.opacity(0.14), lineWidth: 1) }
    }

    private func button(label: String, heat: Double, isActive: Bool) -> some View {
        Rectangle()
            .fill(KeyTint.fill(heat: heat, isActive: isActive, tint: tint))
            .overlay {
                Text(label)
                    .font(.system(size: unit * 0.26, weight: isActive ? .bold : .medium, design: .rounded))
                    .foregroundStyle(KeyTint.label(isActive: isActive))
            }
            .animation(.easeOut(duration: 0.09), value: isActive)
    }

    private func divider(vertical: Bool) -> some View {
        Rectangle()
            .fill(Color.primary.opacity(0.14))
            .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
    }
}
