import AppKit
import SwiftUI

/// The colour the replay keyboard uses for heat and for the flash under the
/// playhead.
///
/// Fixed colours rather than the system accent: the board is read as a heat
/// map, so the shades need to stay put whatever the user's accent colour is,
/// and they have to hold up against both a light and a dark window.
enum KeyboardTheme: String, CaseIterable, Identifiable {
    case blue
    case teal
    case green
    case amber
    case magenta
    case graphite

    static let fallback = KeyboardTheme.blue

    var id: String { rawValue }

    var name: String {
        switch self {
        case .blue: "Blue"
        case .teal: "Teal"
        case .green: "Green"
        case .amber: "Amber"
        case .magenta: "Magenta"
        case .graphite: "Graphite"
        }
    }

    var color: Color {
        switch self {
        case .blue: Color(red: 0.25, green: 0.52, blue: 0.96)
        case .teal: Color(red: 0.13, green: 0.67, blue: 0.71)
        case .green: Color(red: 0.24, green: 0.70, blue: 0.38)
        case .amber: Color(red: 0.94, green: 0.63, blue: 0.19)
        case .magenta: Color(red: 0.85, green: 0.35, blue: 0.68)
        case .graphite: Color(red: 0.55, green: 0.57, blue: 0.62)
        }
    }

    /// The colour ladders the overlay's specks are drawn from.
    var particleTints: ParticleTints {
        ParticleTints(theme: ParticleTints.ladder(to: color), ember: ParticleTints.emberLadder)
    }
}

/// White through to a colour, in a handful of steps.
///
/// A short ladder rather than a blend worked out per speck: nobody can tell
/// eight steps from a continuum at two points across, and this way the blending
/// happens once per redraw instead of once per particle.
struct ParticleTints {

    let theme: [Color]
    let ember: [Color]

    func ladder(for tint: Particle.Tint) -> [Color] {
        switch tint {
        case .theme: theme
        case .ember: ember
        }
    }

    /// The orange a portal sparks in. Fixed rather than themed, because the
    /// ring is a quotation and only reads as one in the colour it is quoting.
    private static let ember = Color(red: 1, green: 0.55, blue: 0.11)

    static let emberLadder = ladder(to: ember)

    static func ladder(to tint: Color, steps: Int = 8) -> [Color] {
        let sRGB = NSColorSpace.sRGB
        guard let end = NSColor(tint).usingColorSpace(sRGB),
              let white = NSColor.white.usingColorSpace(sRGB)
        else { return [.white] }

        return (0..<steps).map { step in
            let mix = CGFloat(step) / CGFloat(steps - 1)
            return Color(nsColor: white.blended(withFraction: mix, of: end) ?? white)
        }
    }
}
