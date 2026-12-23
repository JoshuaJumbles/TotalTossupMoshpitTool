import Foundation

/// The edits the sheet editor makes. Each keeps the layout free of overlaps
/// and of overhangs the board has no room for, so those only arise from
/// data made elsewhere or from choosing a smaller board.
extension SheetLayout {
    /// The cells a placement covers. A placement whose entity is missing
    /// from `entities` is treated as covering its anchor only.
    func cells(of placement: Placement, entities: [UUID: EntityTraits]) -> [GridCell] {
        footprint(of: placement, entities: entities).cells(at: placement.anchor)
    }

    /// A placement's shape as it lies on the sheet: mirrored when it faces left.
    func footprint(of placement: Placement, entities: [UUID: EntityTraits]) -> Footprint {
        (entities[placement.entityID]?.footprint ?? .single).facing(placement.facing)
    }

    /// The placement drawn on a cell: the last one covering it.
    func placement(at cell: GridCell, entities: [UUID: EntityTraits]) -> Placement? {
        placements.last { cells(of: $0, entities: entities).contains(cell) }
    }

    /// Puts an entity down on or near a cell, nudged inward if its shape
    /// would hang past the board, and removes whatever it lands on.
    @discardableResult
    mutating func place(_ entity: EntityTraits, near cell: GridCell, entities: [UUID: EntityTraits]) -> Placement? {
        guard let anchor = entity.footprint.clampedAnchor(near: cell, in: board) else { return nil }
        let covered = Set(entity.footprint.cells(at: anchor))
        placements = placements.filter { covered.isDisjoint(with: cells(of: $0, entities: entities)) }
        let placement = Placement(
            entityID: entity.id,
            anchor: anchor,
            facing: Self.defaultFacing(for: entity.footprint, at: anchor)
        )
        placements.append(placement)
        return placement
    }

    /// Moves a placement so its anchor is on or near a cell. If it lands
    /// exactly on one placement of the same shape the two swap places;
    /// otherwise whatever it lands on is removed.
    mutating func move(_ id: UUID, near cell: GridCell, entities: [UUID: EntityTraits]) {
        guard let index = placements.firstIndex(where: { $0.id == id }) else { return }
        let footprint = footprint(of: placements[index], entities: entities)
        guard let anchor = footprint.clampedAnchor(near: cell, in: board) else { return }
        let origin = placements[index].anchor
        guard anchor != origin else { return }

        let covered = Set(footprint.cells(at: anchor))
        let displaced = placements.filter {
            $0.id != id && !covered.isDisjoint(with: cells(of: $0, entities: entities))
        }
        if displaced.count == 1, let other = displaced.first, other.anchor == anchor,
           self.footprint(of: other, entities: entities) == footprint,
           let otherIndex = placements.firstIndex(where: { $0.id == other.id }) {
            placements[otherIndex].anchor = origin
        } else {
            let removed = Set(displaced.map(\.id))
            placements.removeAll { removed.contains($0.id) }
        }
        if let index = placements.firstIndex(where: { $0.id == id }) {
            placements[index].anchor = anchor
        }
    }

    mutating func remove(_ id: UUID) {
        placements.removeAll { $0.id == id }
    }

    /// Turns a placement to face the other way. A shape that is not the
    /// same both ways round is mirrored where it stands, which can cover
    /// different cells: it is nudged if it no longer fits there, and
    /// whatever it now lands on is removed.
    mutating func flip(_ id: UUID, entities: [UUID: EntityTraits]) {
        guard let index = placements.firstIndex(where: { $0.id == id }) else { return }
        var flipped = placements[index]
        flipped.facing = flipped.facing.flipped
        let footprint = footprint(of: flipped, entities: entities)
        guard let anchor = footprint.clampedAnchor(near: flipped.anchor, in: board) else { return }
        flipped.anchor = anchor
        let covered = Set(footprint.cells(at: anchor))
        placements[index] = flipped
        placements = placements.filter { $0.id == id || covered.isDisjoint(with: cells(of: $0, entities: entities)) }
    }

    /// Single-cell entities start out facing their pair partner, squaring
    /// up for the last flip. Larger ones start facing right.
    static func defaultFacing(for footprint: Footprint, at anchor: GridCell) -> Facing {
        guard footprint == .single else { return .right }
        return anchor.column.isMultiple(of: 2) ? .right : .left
    }
}
