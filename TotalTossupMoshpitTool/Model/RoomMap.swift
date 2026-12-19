import Foundation

/// Which room each cell belongs to. A sheet is one room, or two rooms
/// separated by a bold line.
struct RoomMap: Hashable, Codable, Sendable {
    /// Rooms are numbered 0 and 1.
    static let rooms = [0, 1]
    static let minimumCellsPerRoom = 2

    /// Room 0 is shown as A and room 1 as B.
    static func name(of room: Int) -> String {
        room == 0 ? "A" : "B"
    }

    /// Bit `GridCell.index` is set for cells in room 1. Small enough to
    /// store as a single number.
    var mask: UInt16

    init(mask: UInt16 = 0) {
        self.mask = mask
    }

    init(secondRoom cells: some Sequence<GridCell>) {
        self.init()
        for cell in cells { self[cell] = 1 }
    }

    /// The whole sheet as one room.
    static let single = RoomMap()

    subscript(cell: GridCell) -> Int {
        get {
            guard cell.isOnGrid else { return 0 }
            return Int(mask >> UInt16(cell.index) & 1)
        }
        set {
            guard cell.isOnGrid else { return }
            let bit = UInt16(1) << UInt16(cell.index)
            if newValue == 0 { mask &= ~bit } else { mask |= bit }
        }
    }

    mutating func toggle(_ cell: GridCell) {
        self[cell] = 1 - self[cell]
    }

    func cells(in room: Int) -> [GridCell] {
        GridCell.all.filter { self[$0] == room }
    }

    /// 1 when every cell is in the same room, otherwise 2.
    var roomCount: Int {
        mask == 0 || mask == .max ? 1 : 2
    }

    /// Whether the room's cells form one region joined along edges.
    /// An empty room counts as connected.
    func isConnected(_ room: Int) -> Bool {
        let members = Set(cells(in: room))
        guard let start = members.first else { return true }
        var reached: Set<GridCell> = [start]
        var frontier = [start]
        while let cell = frontier.popLast() {
            for next in cell.neighbours where members.contains(next) && !reached.contains(next) {
                reached.insert(next)
                frontier.append(next)
            }
        }
        return reached.count == members.count
    }

    /// A stretch of the bold line: the edge shared by two neighbouring cells
    /// in different rooms. `first` is the lower or left cell of the two.
    struct Wall: Hashable, Sendable {
        var first: GridCell
        var second: GridCell

        /// True when the wall runs left to right, between a cell and the one above it.
        var isHorizontal: Bool { first.column == second.column }
    }

    /// Every edge where the bold line is drawn.
    var walls: [Wall] {
        GridCell.all.flatMap { cell in
            [GridCell(row: cell.row + 1, column: cell.column), GridCell(row: cell.row, column: cell.column + 1)]
                .filter { $0.isOnGrid && self[$0] != self[cell] }
                .map { Wall(first: cell, second: $0) }
        }
    }
}
