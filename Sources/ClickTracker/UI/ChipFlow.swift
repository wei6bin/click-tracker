import CoreGraphics

/// The arithmetic behind the overlay's chip layout: packing chips into rows,
/// and deciding how many of those rows the panel can actually show.
///
/// Kept apart from the SwiftUI layout so the rules can be checked directly -
/// an off-by-one here is the difference between a clean edge and a row of keys
/// sliced in half.
struct ChipFlow {
    var spacing: CGFloat

    struct Row: Equatable {
        var indices: [Int] = []
        var height: CGFloat = 0
    }

    /// Packs chips left to right, wrapping when the next one would not fit.
    /// A chip wider than the whole panel still gets a row to itself.
    func rows(for sizes: [CGSize], width: CGFloat) -> [Row] {
        guard !sizes.isEmpty else { return [] }

        var rows = [Row()]
        var x: CGFloat = 0

        for (index, size) in sizes.enumerated() {
            if !rows[rows.count - 1].indices.isEmpty, x + size.width > width {
                rows.append(Row())
                x = 0
            }
            rows[rows.count - 1].indices.append(index)
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
            x += size.width + spacing
        }
        return rows
    }

    func height<Rows: Collection>(of rows: Rows) -> CGFloat where Rows.Element == Row {
        rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, rows.count - 1))
    }

    /// The newest rows that fit the given height, whole.
    ///
    /// Rows are dropped from the top, entire, rather than sliced: the panel is
    /// small and the glyphs are large, so a row cut through the middle does not
    /// read as history scrolling away, it reads as the app having broken. What
    /// is left is always the most recent, because the key just pressed is the
    /// one worth showing.
    ///
    /// One row is always kept. A panel dragged shorter than a single row shows
    /// that row clipped, which is still a readable answer; showing nothing at
    /// all would look exactly like tracking having stopped.
    func visibleRows(_ rows: [Row], within height: CGFloat) -> ArraySlice<Row> {
        guard !rows.isEmpty else { return [] }

        var used: CGFloat = 0
        var first = rows.count
        for index in rows.indices.reversed() {
            let needed = first == rows.count ? rows[index].height : used + spacing + rows[index].height
            guard needed <= height else { break }
            used = needed
            first = index
        }
        return rows[min(first, rows.count - 1)...]
    }
}
