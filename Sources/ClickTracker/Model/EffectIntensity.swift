import Foundation

/// How much the overlay reacts to being typed at.
///
/// One setting rather than a row of switches: the effects are a single idea -
/// the panel answering back - and picking them apart into "pop", "glow" and
/// "debris" would ask the user to assemble that idea themselves.
enum EffectIntensity: String, CaseIterable, Identifiable {
    case off
    case subtle
    case full

    /// `subtle` rather than `off`: the panel is meant to be restrained, and the
    /// way to keep it restrained is for the middle setting to be quiet, not for
    /// the feature to arrive switched off.
    static let fallback = EffectIntensity.subtle

    var id: String { rawValue }

    var name: String {
        switch self {
        case .off: "Off"
        case .subtle: "Subtle"
        case .full: "Full"
        }
    }

    var isOn: Bool { self != .off }

    /// Scales every distance, count and opacity the effects use at once, so the
    /// difference between the settings is one number rather than three parallel
    /// sets of constants that can drift apart.
    var scale: Double {
        switch self {
        case .off: 0
        case .subtle: 0.62
        case .full: 1
        }
    }

    /// Whether a key throws sparks as it lands.
    ///
    /// Held back below `full` on purpose. A key's first moment on screen is the
    /// one where it has to be read, and debris around a glyph someone is still
    /// reading is the one thing this panel must never do. At `full` the sparks
    /// start on the chip's edge and move away from it, so they still never
    /// cross the letter.
    var showsArrivalSparks: Bool { self == .full }

    /// How long the panel must stay on screen after the last key is cleared, so
    /// that the keys breaking up are not cut off mid-air by the window going.
    var settleDelay: TimeInterval {
        isOn ? 1.05 : 0.3
    }
}
