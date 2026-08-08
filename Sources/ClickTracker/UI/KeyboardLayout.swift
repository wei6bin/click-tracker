import Foundation

/// A US ANSI keyboard, described by virtual key code so a press can be matched
/// to its place on the board regardless of the typing layout in use.
enum KeyboardLayout {

    /// One key. `width` is in units, where a letter key is 1.
    struct KeyCap: Hashable {
        let keyCode: UInt16
        let label: String
        var width: CGFloat = 1
        /// Word labels ("shift", "return") need to be smaller than glyph labels.
        var isWordLabel: Bool { label.count > 2 }
    }

    /// A slot in a row. The arrow cluster puts two half-height keys in one slot,
    /// which is the only place the grid is not one key per slot.
    enum Slot: Identifiable {
        case key(KeyCap)
        case stacked(top: KeyCap, bottom: KeyCap)
        case gap(CGFloat)

        var id: String {
            switch self {
            case .key(let cap): "k\(cap.keyCode)"
            case .stacked(let top, let bottom): "s\(top.keyCode)-\(bottom.keyCode)"
            case .gap(let width): "g\(width)"
            }
        }

        var width: CGFloat {
            switch self {
            case .key(let cap): cap.width
            case .stacked(let top, _): top.width
            case .gap(let width): width
                }
        }
    }

    struct Row: Identifiable {
        let id: Int
        let slots: [Slot]
        /// Height in units. The function row is shorter, as on a real keyboard.
        var height: CGFloat = 1
    }

    /// Every row totals this many units, so the rows line up into a block.
    static let unitsPerRow: CGFloat = 15

    static let rows: [Row] = [
        Row(id: 0, slots: [
            .key(KeyCap(keyCode: 53, label: "esc", width: 1.5)),
            .key(KeyCap(keyCode: 122, label: "F1")),
            .key(KeyCap(keyCode: 120, label: "F2")),
            .key(KeyCap(keyCode: 99, label: "F3")),
            .key(KeyCap(keyCode: 118, label: "F4")),
            .key(KeyCap(keyCode: 96, label: "F5")),
            .key(KeyCap(keyCode: 97, label: "F6")),
            .key(KeyCap(keyCode: 98, label: "F7")),
            .key(KeyCap(keyCode: 100, label: "F8")),
            .key(KeyCap(keyCode: 101, label: "F9")),
            .key(KeyCap(keyCode: 109, label: "F10")),
            .key(KeyCap(keyCode: 103, label: "F11")),
            .key(KeyCap(keyCode: 111, label: "F12")),
            .gap(1.5),
        ], height: 0.62),

        Row(id: 1, slots: [
            .key(KeyCap(keyCode: 50, label: "`")),
            .key(KeyCap(keyCode: 18, label: "1")),
            .key(KeyCap(keyCode: 19, label: "2")),
            .key(KeyCap(keyCode: 20, label: "3")),
            .key(KeyCap(keyCode: 21, label: "4")),
            .key(KeyCap(keyCode: 23, label: "5")),
            .key(KeyCap(keyCode: 22, label: "6")),
            .key(KeyCap(keyCode: 26, label: "7")),
            .key(KeyCap(keyCode: 28, label: "8")),
            .key(KeyCap(keyCode: 25, label: "9")),
            .key(KeyCap(keyCode: 29, label: "0")),
            .key(KeyCap(keyCode: 27, label: "-")),
            .key(KeyCap(keyCode: 24, label: "=")),
            .key(KeyCap(keyCode: 51, label: "delete", width: 2)),
        ]),

        Row(id: 2, slots: [
            .key(KeyCap(keyCode: 48, label: "tab", width: 1.5)),
            .key(KeyCap(keyCode: 12, label: "Q")),
            .key(KeyCap(keyCode: 13, label: "W")),
            .key(KeyCap(keyCode: 14, label: "E")),
            .key(KeyCap(keyCode: 15, label: "R")),
            .key(KeyCap(keyCode: 17, label: "T")),
            .key(KeyCap(keyCode: 16, label: "Y")),
            .key(KeyCap(keyCode: 32, label: "U")),
            .key(KeyCap(keyCode: 34, label: "I")),
            .key(KeyCap(keyCode: 31, label: "O")),
            .key(KeyCap(keyCode: 35, label: "P")),
            .key(KeyCap(keyCode: 33, label: "[")),
            .key(KeyCap(keyCode: 30, label: "]")),
            .key(KeyCap(keyCode: 42, label: "\\", width: 1.5)),
        ]),

        Row(id: 3, slots: [
            .key(KeyCap(keyCode: 57, label: "caps", width: 1.75)),
            .key(KeyCap(keyCode: 0, label: "A")),
            .key(KeyCap(keyCode: 1, label: "S")),
            .key(KeyCap(keyCode: 2, label: "D")),
            .key(KeyCap(keyCode: 3, label: "F")),
            .key(KeyCap(keyCode: 5, label: "G")),
            .key(KeyCap(keyCode: 4, label: "H")),
            .key(KeyCap(keyCode: 38, label: "J")),
            .key(KeyCap(keyCode: 40, label: "K")),
            .key(KeyCap(keyCode: 37, label: "L")),
            .key(KeyCap(keyCode: 41, label: ";")),
            .key(KeyCap(keyCode: 39, label: "'")),
            .key(KeyCap(keyCode: 36, label: "return", width: 2.25)),
        ]),

        Row(id: 4, slots: [
            .key(KeyCap(keyCode: 56, label: "shift", width: 2.25)),
            .key(KeyCap(keyCode: 6, label: "Z")),
            .key(KeyCap(keyCode: 7, label: "X")),
            .key(KeyCap(keyCode: 8, label: "C")),
            .key(KeyCap(keyCode: 9, label: "V")),
            .key(KeyCap(keyCode: 11, label: "B")),
            .key(KeyCap(keyCode: 45, label: "N")),
            .key(KeyCap(keyCode: 46, label: "M")),
            .key(KeyCap(keyCode: 43, label: ",")),
            .key(KeyCap(keyCode: 47, label: ".")),
            .key(KeyCap(keyCode: 44, label: "/")),
            .key(KeyCap(keyCode: 60, label: "shift", width: 2.75)),
        ]),

        Row(id: 5, slots: [
            .key(KeyCap(keyCode: 63, label: "fn")),
            .key(KeyCap(keyCode: 59, label: "ctrl")),
            .key(KeyCap(keyCode: 58, label: "opt")),
            .key(KeyCap(keyCode: 55, label: "cmd", width: 1.25)),
            .key(KeyCap(keyCode: 49, label: "", width: 5.5)),
            .key(KeyCap(keyCode: 54, label: "cmd", width: 1.25)),
            .key(KeyCap(keyCode: 61, label: "opt")),
            .key(KeyCap(keyCode: 123, label: "←")),
            .stacked(
                top: KeyCap(keyCode: 126, label: "↑"),
                bottom: KeyCap(keyCode: 125, label: "↓")
            ),
            .key(KeyCap(keyCode: 124, label: "→")),
        ]),
    ]

    /// Height of the keys alone.
    static var rowsHeightUnits: CGFloat {
        rows.reduce(0) { $0 + $1.height }
    }

    // MARK: - Mouse

    // The mouse is drawn as a mouse rather than as two more keys, so its
    // proportions live here next to the board they are measured against.
    static let mouseWidthUnits: CGFloat = 2.0
    static let mouseHeightUnits: CGFloat = 2.8
    static let mouseGapUnits: CGFloat = 0.5

    /// Height of the whole illustration: keys, gap, and mouse.
    static var contentHeightUnits: CGFloat {
        rowsHeightUnits + mouseGapUnits + mouseHeightUnits
    }
}
