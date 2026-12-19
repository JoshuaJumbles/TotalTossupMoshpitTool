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
}
