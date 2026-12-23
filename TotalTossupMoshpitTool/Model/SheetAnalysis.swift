import Foundation

/// Something about a layout that breaks the game's rules. None of these stop
/// a layout being saved; they are shown as warnings while editing.
enum LayoutIssue: Hashable, Sendable {
    /// The placement refers to an entity that is not in the library.
    case missingEntity(placement: UUID)
    /// Part of the placement hangs past the board's buffer, or none of it
    /// is on the grid.
    case offGrid(placement: UUID)
    /// More than one placement covers the cell.
    case overlap(cell: GridCell)
    /// Cells with nothing on them.
    case emptyCells([GridCell])
    /// Both cells the last flip chooses between hold the same team.
    /// `first` is the left cell of the pair.
    case pairSameTeam(first: GridCell, team: Team)
    /// The two teams' total strengths differ.
    case teamStrengthMismatch(human: Int, demon: Int)
    /// The two teams' total health differs. Only checked where entities can
    /// hang over the edge; on a compact board the pair rule already ensures it.
    case teamHealthMismatch(human: Int, demon: Int)
    /// The two rooms' total strengths differ.
    case roomStrengthMismatch(firstRoom: Int, secondRoom: Int)
    /// The bold line cuts through a large entity.
    case splitAcrossRooms(placement: UUID)
    /// A room has fewer cells than the rules allow.
    case roomTooSmall(room: Int, cellCount: Int)
    /// A room's cells are not joined into one region.
    case roomDisconnected(room: Int)

    var message: String {
        switch self {
        case .missingEntity:
            "A placed entity is no longer in the library."
        case .offGrid:
            "An entity hangs further over the edge than this layout allows."
        case .overlap(let cell):
            "More than one entity covers \(cell.flipLabel)."
        case .emptyCells(let cells):
            cells.count == 1
                ? "\(cells[0].flipLabel) is empty."
                : "\(cells.count) cells are empty."
        case .pairSameTeam(let first, let team):
            "\(first.flipLabel) and \(first.pairPartner.flipLabel) are both \(team.rawValue)s; the last flip needs one of each."
        case .teamStrengthMismatch(let human, let demon):
            "Humans total \(human) and demons total \(demon)."
        case .teamHealthMismatch(let human, let demon):
            "Humans have \(human) HP and demons have \(demon)."
        case .roomStrengthMismatch(let firstRoom, let secondRoom):
            "Room A totals \(firstRoom) and room B totals \(secondRoom)."
        case .splitAcrossRooms:
            "A large entity is split between the two rooms."
        case .roomTooSmall(let room, let cellCount):
            "Room \(RoomMap.name(of: room)) has \(cellCount) cell\(cellCount == 1 ? "" : "s"); it needs at least \(RoomMap.minimumCellsPerRoom)."
        case .roomDisconnected(let room):
            "Room \(RoomMap.name(of: room)) is in separate pieces."
        }
    }
}

/// Everything derived from a layout: who is on each cell, the strength
/// totals, and the rules it breaks.
struct SheetAnalysis: Sendable {
    /// The placement shown on each covered cell. Where placements overlap,
    /// the later one in the layout wins, as it is drawn on top.
    private(set) var occupants: [GridCell: Placement] = [:]
    private(set) var issues: [LayoutIssue] = []
    /// Cells to point out on the sheet: those in a same-team pair, under an
    /// overlap, or covered by an entity that overhangs or straddles the rooms.
    private(set) var flaggedCells: Set<GridCell> = []

    /// Every square of an entity is worth this much health, on the grid or off it.
    static let healthPerSquare = 3

    private var teams: [GridCell: Team] = [:]
    private var strengths: [GridCell: Int] = [:]
    private var squares: [Team: Int] = [:]
    /// Each team's squares by room, for working out how the sheet plays.
    private(set) var balanceGroups: [SheetBalance.Group] = Team.allCases.flatMap { team in
        RoomMap.rooms.map { SheetBalance.Group(team: team, room: $0, squares: []) }
    }
    private let rooms: RoomMap

    /// - Parameter entities: the library, keyed by entity id.
    init(_ layout: SheetLayout, entities: [UUID: EntityTraits]) {
        rooms = layout.rooms
        var claims: [GridCell: Int] = [:]

        for placement in layout.placements {
            guard let entity = entities[placement.entityID] else {
                issues.append(.missingEntity(placement: placement.id))
                continue
            }
            let covered = entity.footprint.facing(placement.facing).cells(at: placement.anchor)
            let onGrid = covered.filter(\.isOnGrid)
            squares[entity.team, default: 0] += covered.count
            // Squares hanging off the grid are in no room of their own; they
            // share the room the rest of the entity stands in.
            if let home = onGrid.first.map({ layout.rooms[$0] }) {
                for cell in covered {
                    let room = cell.isOnGrid ? layout.rooms[cell] : home
                    let group = balanceGroups.firstIndex { $0.team == entity.team && $0.room == room }!
                    balanceGroups[group].squares.append(.init(strength: entity.strength, isOnGrid: cell.isOnGrid))
                }
            }
            if onGrid.isEmpty || !covered.allSatisfy(layout.board.contains) {
                issues.append(.offGrid(placement: placement.id))
                flaggedCells.formUnion(onGrid)
            }
            if Set(onGrid.map { layout.rooms[$0] }).count > 1 {
                issues.append(.splitAcrossRooms(placement: placement.id))
                flaggedCells.formUnion(onGrid)
            }
            for cell in onGrid {
                claims[cell, default: 0] += 1
                occupants[cell] = placement
                teams[cell] = entity.team
                // A large entity counts its strength once per grid cell:
                // every cell is a separate result of the four flips. Squares
                // hanging off the grid cannot be flipped, so add nothing.
                strengths[cell] = entity.strength
            }
        }

        for cell in GridCell.all where claims[cell, default: 0] > 1 {
            issues.append(.overlap(cell: cell))
            flaggedCells.insert(cell)
        }
        let empty = GridCell.all.filter { occupants[$0] == nil }
        if !empty.isEmpty {
            issues.append(.emptyCells(empty))
        }
        for cell in GridCell.all where cell.column.isMultiple(of: 2) {
            if let team = teams[cell], team == teams[cell.pairPartner] {
                issues.append(.pairSameTeam(first: cell, team: team))
                flaggedCells.formUnion([cell, cell.pairPartner])
            }
        }
        if strength(of: .human) != strength(of: .demon) {
            issues.append(.teamStrengthMismatch(human: strength(of: .human), demon: strength(of: .demon)))
        }
        if layout.board != .compact, health(of: .human) != health(of: .demon) {
            issues.append(.teamHealthMismatch(human: health(of: .human), demon: health(of: .demon)))
        }
        if layout.rooms.roomCount == 2 {
            if strength(inRoom: 0) != strength(inRoom: 1) {
                issues.append(.roomStrengthMismatch(firstRoom: strength(inRoom: 0), secondRoom: strength(inRoom: 1)))
            }
            for room in RoomMap.rooms {
                let count = layout.rooms.cells(in: room).count
                if count < RoomMap.minimumCellsPerRoom {
                    issues.append(.roomTooSmall(room: room, cellCount: count))
                }
                if !layout.rooms.isConnected(room) {
                    issues.append(.roomDisconnected(room: room))
                }
            }
        }
    }

    var isValid: Bool { issues.isEmpty }

    func team(at cell: GridCell) -> Team? { teams[cell] }

    /// A team's total health: every square its entities cover, including
    /// those hanging off the grid.
    func health(of team: Team) -> Int {
        squares[team, default: 0] * Self.healthPerSquare
    }

    /// Total strength, optionally narrowed to one team, one room, or both.
    func strength(of team: Team? = nil, inRoom room: Int? = nil) -> Int {
        GridCell.all
            .filter { team == nil || teams[$0] == team }
            .filter { room == nil || rooms[$0] == room }
            .reduce(0) { $0 + strengths[$1, default: 0] }
    }
}
