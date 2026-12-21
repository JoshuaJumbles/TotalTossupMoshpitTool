import Foundation

/// What the layout rules need to know about an entity. Art and damage
/// markings play no part in them.
struct EntityTraits: Hashable, Codable, Sendable, Identifiable {
    var id: UUID
    var team: Team
    var strength: Int
    var footprint: Footprint

    init(id: UUID = UUID(), team: Team, strength: Int, footprint: Footprint = .single) {
        self.id = id
        self.team = team
        self.strength = strength
        self.footprint = footprint
    }
}

/// One entity put down on a sheet. The same entity can be placed many times.
struct Placement: Hashable, Codable, Sendable, Identifiable {
    var id: UUID
    var entityID: UUID
    /// The bottom-left corner of the entity's footprint.
    var anchor: GridCell
    var facing: Facing

    init(id: UUID = UUID(), entityID: UUID, anchor: GridCell, facing: Facing = .right) {
        self.id = id
        self.entityID = entityID
        self.anchor = anchor
        self.facing = facing
    }
}

/// The arrangement on a sheet: where the entities are and how the rooms are
/// drawn. Any arrangement can be stored; `SheetAnalysis` reports what is
/// wrong with it.
struct SheetLayout: Hashable, Codable, Sendable {
    var placements: [Placement] = []
    var rooms: RoomMap = .single
    /// How much buffer surrounds the grid for entities to hang over its edge.
    var board: BoardShape = .compact

    private enum CodingKeys: String, CodingKey {
        case placements, rooms, board
    }
}

extension SheetLayout {
    /// Sheets saved before boards had shapes have no `board`, and one from a
    /// newer version may name a shape this one does not know. Both read as
    /// compact, which keeps their placements and flags any overhang.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        placements = try container.decodeIfPresent([Placement].self, forKey: .placements) ?? []
        rooms = try container.decodeIfPresent(RoomMap.self, forKey: .rooms) ?? .single
        let name = try container.decodeIfPresent(String.self, forKey: .board)
        board = name.flatMap(BoardShape.init(rawValue:)) ?? .compact
    }
}
