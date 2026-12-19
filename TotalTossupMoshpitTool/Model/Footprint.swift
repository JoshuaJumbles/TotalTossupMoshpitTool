import Foundation

/// The cells an entity covers, as offsets up and to the right of its anchor.
/// The anchor is the bottom-left corner of the shape's bounding box, so a
/// shape need not cover its own anchor (an L missing its corner, say).
struct Footprint: Hashable, Codable, Sendable {
    struct Offset: Hashable, Codable, Sendable, Comparable {
        var rows: Int
        var columns: Int

        static func < (lhs: Offset, rhs: Offset) -> Bool {
            (lhs.rows, lhs.columns) < (rhs.rows, rhs.columns)
        }
    }

    /// Sorted, without repeats, and shifted so the smallest row and column are 0.
    let offsets: [Offset]

    /// An empty list of offsets gives the single-cell footprint.
    init(_ offsets: [Offset]) {
        let minRow = offsets.map(\.rows).min() ?? 0
        let minColumn = offsets.map(\.columns).min() ?? 0
        let shifted = Set(offsets.map { Offset(rows: $0.rows - minRow, columns: $0.columns - minColumn) })
        self.offsets = shifted.isEmpty ? [Offset(rows: 0, columns: 0)] : shifted.sorted()
    }

    init(from decoder: Decoder) throws {
        self.init(try decoder.singleValueContainer().decode([Offset].self))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(offsets)
    }

    static let single = Footprint([])

    static func rectangle(rows: Int, columns: Int) -> Footprint {
        Footprint((0..<max(rows, 1)).flatMap { row in
            (0..<max(columns, 1)).map { Offset(rows: row, columns: $0) }
        })
    }

    static let largeSquare = rectangle(rows: 2, columns: 2)

    var cellCount: Int { offsets.count }
    var rows: Int { (offsets.map(\.rows).max() ?? 0) + 1 }
    var columns: Int { (offsets.map(\.columns).max() ?? 0) + 1 }

    /// The cells covered when anchored at `anchor`. Some may be off the grid.
    func cells(at anchor: GridCell) -> [GridCell] {
        offsets.map { GridCell(row: anchor.row + $0.rows, column: anchor.column + $0.columns) }
    }

    func fits(at anchor: GridCell) -> Bool {
        cells(at: anchor).allSatisfy(\.isOnGrid)
    }

    /// The anchor nearest to `anchor` that keeps the whole shape on the grid,
    /// for snapping a drag near an edge. Nil if the shape is larger than the grid.
    func clampedAnchor(near anchor: GridCell) -> GridCell? {
        guard rows <= GridCell.gridSize, columns <= GridCell.gridSize else { return nil }
        return GridCell(
            row: min(max(anchor.row, 0), GridCell.gridSize - rows),
            column: min(max(anchor.column, 0), GridCell.gridSize - columns)
        )
    }
}
