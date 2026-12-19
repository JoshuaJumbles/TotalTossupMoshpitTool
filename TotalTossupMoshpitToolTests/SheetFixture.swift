import Foundation
@testable import TotalTossupMoshpitTool

/// Builds a layout from four lines of text, top row first, the way a sheet
/// reads on paper. `H3` is a strength 3 human on one cell, `D2` a strength 2
/// demon, `..` an empty cell. Cells marked with a `+` (as in `D6+`) that share
/// a team and strength are one large entity.
struct SheetFixture {
    var layout = SheetLayout()
    var entities: [UUID: EntityTraits] = [:]

    init(_ rows: String..., rooms: RoomMap = .single) {
        precondition(rows.count == GridCell.gridSize)
        layout.rooms = rooms
        var large: [String: [GridCell]] = [:]

        for (line, text) in rows.enumerated() {
            let tokens = text.split(separator: " ").map(String.init)
            precondition(tokens.count == GridCell.gridSize)
            for (column, token) in tokens.enumerated() where token != ".." {
                let cell = GridCell(row: GridCell.gridSize - 1 - line, column: column)
                if token.hasSuffix("+") {
                    large[String(token.dropLast()), default: []].append(cell)
                } else {
                    place(token, footprint: .single, anchor: cell)
                }
            }
        }
        for (token, cells) in large.sorted(by: { $0.key < $1.key }) {
            let anchor = GridCell(row: cells.map(\.row).min()!, column: cells.map(\.column).min()!)
            let footprint = Footprint(cells.map { .init(rows: $0.row - anchor.row, columns: $0.column - anchor.column) })
            place(token, footprint: footprint, anchor: anchor)
        }
    }

    private mutating func place(_ token: String, footprint: Footprint, anchor: GridCell) {
        let team: Team = token.first == "H" ? .human : .demon
        let entity = EntityTraits(team: team, strength: Int(token.dropFirst())!, footprint: footprint)
        entities[entity.id] = entity
        layout.placements.append(Placement(entityID: entity.id, anchor: anchor))
    }

    var analysis: SheetAnalysis { SheetAnalysis(layout, entities: entities) }

    /// The top half and bottom half as the two rooms.
    static let topAndBottom = RoomMap(secondRoom: GridCell.all.filter { $0.row >= 2 })
}
