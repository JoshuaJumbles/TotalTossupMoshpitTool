import Foundation

enum Team: String, Codable, CaseIterable, Sendable {
    case human, demon

    var opponent: Team { self == .human ? .demon : .human }
}

enum Facing: String, Codable, CaseIterable, Sendable {
    case left, right

    var flipped: Facing { self == .left ? .right : .left }
}

/// One square of the 4×4 sheet. Row 0 is the bottom row and column 0 the
/// left column, matching the coin-flip labels printed on a sheet.
struct GridCell: Hashable, Codable, Sendable, Comparable {
    static let gridSize = 4

    var row: Int
    var column: Int

    init(row: Int, column: Int) {
        self.row = row
        self.column = column
    }

    /// Every cell on the grid, bottom row first, left to right.
    static let all: [GridCell] = (0..<gridSize).flatMap { row in
        (0..<gridSize).map { GridCell(row: row, column: $0) }
    }

    var isOnGrid: Bool {
        (0..<Self.gridSize).contains(row) && (0..<Self.gridSize).contains(column)
    }

    /// Position in `all`: 0 at the bottom left, 15 at the top right.
    var index: Int { row * Self.gridSize + column }

    static func < (lhs: GridCell, rhs: GridCell) -> Bool {
        (lhs.row, lhs.column) < (rhs.row, rhs.column)
    }

    // MARK: Coin flips

    /// The four flips that land on this cell: two for the row, then two for
    /// the column. `0000` is the bottom left and `1111` the top right.
    var flipLabel: String {
        Self.bits(row) + Self.bits(column)
    }

    /// The cell four flips land on, or nil unless given exactly four of `0` and `1`.
    init?(flips: String) {
        let digits = flips.compactMap { $0 == "0" ? 0 : $0 == "1" ? 1 : nil }
        guard flips.count == 4, digits.count == 4 else { return nil }
        self.init(row: digits[0] * 2 + digits[1], column: digits[2] * 2 + digits[3])
    }

    private static func bits(_ value: Int) -> String {
        "\(value >> 1 & 1)\(value & 1)"
    }

    // MARK: Pairs

    /// The last flip chooses between two side-by-side cells. Each row holds
    /// two such pairs: 0 on the left and 1 on the right.
    var pairInRow: Int { column / 2 }

    /// The other cell the last flip could have landed on.
    var pairPartner: GridCell { GridCell(row: row, column: column ^ 1) }

    /// The four cells sharing an edge with this one that are on the grid.
    var neighbours: [GridCell] {
        [
            GridCell(row: row + 1, column: column),
            GridCell(row: row - 1, column: column),
            GridCell(row: row, column: column + 1),
            GridCell(row: row, column: column - 1),
        ].filter(\.isOnGrid)
    }
}
