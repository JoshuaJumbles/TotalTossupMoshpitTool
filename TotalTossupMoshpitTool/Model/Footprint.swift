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

    /// The shape flipped left to right inside its bounding box.
    var mirrored: Footprint {
        Footprint(offsets.map { Offset(rows: $0.rows, columns: columns - 1 - $0.columns) })
    }

    /// The shape as it lies for a facing. A shape is defined facing right;
    /// facing left it is mirrored, like the art drawn on it.
    func facing(_ facing: Facing) -> Footprint {
        facing == .right ? self : mirrored
    }

    var cellCount: Int { offsets.count }
    var rows: Int { (offsets.map(\.rows).max() ?? 0) + 1 }
    var columns: Int { (offsets.map(\.columns).max() ?? 0) + 1 }

    /// The cells covered when anchored at `anchor`. Some may be off the grid.
    func cells(at anchor: GridCell) -> [GridCell] {
        offsets.map { GridCell(row: anchor.row + $0.rows, column: anchor.column + $0.columns) }
    }

    /// Whether the shape can sit at `anchor`: wholly on the board, buffer
    /// included, with at least one cell on the grid itself.
    func fits(at anchor: GridCell, in board: BoardShape = .compact) -> Bool {
        let covered = cells(at: anchor)
        return covered.allSatisfy(board.contains) && covered.contains(where: \.isOnGrid)
    }

    /// The anchor nearest to `anchor` where the shape fits, for snapping a
    /// drag near an edge. Nil if it fits nowhere on the board.
    func clampedAnchor(near anchor: GridCell, in board: BoardShape = .compact) -> GridCell? {
        board.cells
            .filter { fits(at: $0, in: board) }
            .min { distance(from: $0, to: anchor) < distance(from: $1, to: anchor) }
    }

    private func distance(from cell: GridCell, to other: GridCell) -> Int {
        let rows = cell.row - other.row, columns = cell.column - other.column
        return rows * rows + columns * columns
    }
}
