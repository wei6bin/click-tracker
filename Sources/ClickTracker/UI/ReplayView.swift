import SwiftUI

/// The replay window: a virtual keyboard showing where every press landed,
/// with a transport for playing the session back through it.
struct ReplayView: View {
    let session: Session
    let engine: ReplayEngine
    let settings: AppSettings
    var onReload: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            keyboard
            Divider()
            transport
        }
        .frame(minWidth: 620, idealWidth: 860, minHeight: 380, idealHeight: 520)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Keyboard

    private var keyboard: some View {
        // The hint sits below the board rather than over it - an overlay would
        // cover the very keys this window exists to show.
        VStack(spacing: 8) {
            VirtualKeyboardView(
                heat: heat,
                active: engine.activeKeyCodes,
                tint: settings.keyboardTheme.color
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if engine.isEmpty {
                Text("Nothing recorded yet - type something, then hit Reload")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Per-key totals normalised against the busiest key.
    private var heat: [UInt16: Double] {
        let busiest = Double(session.busiestKeyCodeCount)
        guard busiest > 0 else { return [:] }
        return session.countsByKeyCode.mapValues { Double($0) / busiest }
    }

    // MARK: - Transport

    private var transport: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    engine.togglePlayback()
                } label: {
                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                        .frame(width: 22, height: 18)
                }
                .disabled(engine.isEmpty)
                .help(engine.isPlaying ? "Pause" : "Play")

                Button {
                    engine.seek(to: 0)
                } label: {
                    Image(systemName: "backward.end.fill")
                        .frame(width: 22, height: 18)
                }
                .disabled(engine.isEmpty)
                .help("Back to start")

                Slider(
                    value: Binding(
                        get: { engine.playhead },
                        set: { engine.seek(to: $0) }
                    ),
                    in: 0...max(engine.duration, 0.001)
                )
                .disabled(engine.isEmpty)

                Text("\(engine.pressesPlayed) / \(engine.events.count)")
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 96, alignment: .trailing)
            }

            HStack(spacing: 12) {
                Picker("Speed", selection: Binding(
                    get: { engine.speed },
                    set: { engine.speed = $0 }
                )) {
                    Text("0.5×").tag(0.5)
                    Text("1×").tag(1.0)
                    Text("2×").tag(2.0)
                    Text("4×").tag(4.0)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .disabled(engine.isEmpty)

                // The last key the playhead passed, so a fast replay is still
                // readable when the flash on the board is too brief to catch.
                Text(engine.currentLabel)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .frame(minWidth: 60, alignment: .leading)

                Spacer()

                colourPicker

                Button("Reload", action: onReload)
                    .fixedSize()
                    .help("Pick up everything typed since this window opened")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    /// Swatches rather than a dropdown: the choice is a colour, so showing the
    /// colours is the whole interface.
    private var colourPicker: some View {
        HStack(spacing: 6) {
            ForEach(KeyboardTheme.allCases) { theme in
                let isSelected = settings.keyboardTheme == theme
                Button {
                    settings.keyboardTheme = theme
                } label: {
                    Circle()
                        .fill(theme.color)
                        .frame(width: 14, height: 14)
                        .overlay {
                            Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1)
                        }
                        .padding(2)
                        .overlay {
                            Circle()
                                .strokeBorder(isSelected ? theme.color : .clear, lineWidth: 1.5)
                        }
                }
                .buttonStyle(.plain)
                .help(theme.name)
                .accessibilityLabel(theme.name)
            }
        }
        .animation(.easeOut(duration: 0.12), value: settings.keyboardTheme)
    }
}
