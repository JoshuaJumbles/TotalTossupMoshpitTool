#if DEBUG
import SwiftData
import UIKit

/// Stand-in entities for development and screenshots, with art drawn in
/// code. Launch with `-seedSampleEntities YES` to replace the library with them.
@MainActor
enum SampleEntities {
    static func seedIfAsked(_ context: ModelContext) {
        guard UserDefaults.standard.bool(forKey: "seedSampleEntities") else { return }
        try? context.delete(model: Entity.self)
        try? context.delete(model: Sheet.self)
        let entities = make()
        for entity in entities { context.insert(entity) }
        // Two without art, to show the stand-in drawn for each shape.
        let bend = Footprint([.init(rows: 0, columns: 0), .init(rows: 0, columns: 1), .init(rows: 1, columns: 1)])
        let serpent = Entity(name: "Serpent", team: .demon, strength: 3, footprint: bend)
        context.insert(serpent)
        context.insert(Entity(name: "Giant", team: .human, strength: 8, footprint: .rectangle(rows: 2, columns: 1)))
        let full = layout(using: entities)
        context.insert(Sheet(name: "Kings and Behemoths", layout: full))

        // Two more, so the browser has a split sheet and an unfinished one.
        var split = full
        split.rooms = RoomMap(secondRoom: GridCell.all.filter { $0.row >= 2 })
        let traits = Dictionary(uniqueKeysWithValues: entities.map { ($0.uuid, $0.traits) })
        if let imp = entities.first(where: { $0.strength == 2 }), let top = split.placement(at: GridCell(row: 3, column: 0), entities: traits) {
            split.remove(top.id)
            split.place(imp.traits, near: GridCell(row: 3, column: 0), entities: traits)
        }
        context.insert(Sheet(name: "Two Rooms", layout: split))

        var started = SheetLayout()
        for (index, entity) in entities.filter({ $0.footprint == .single }).enumerated() {
            started.place(entity.traits, near: GridCell(row: 0, column: index), entities: traits)
        }
        // The bent shape facing each way, to show it mirrored.
        let withSerpent = traits.merging([serpent.uuid: serpent.traits]) { first, _ in first }
        started.place(serpent.traits, near: GridCell(row: 2, column: 0), entities: withSerpent)
        if let other = started.place(serpent.traits, near: GridCell(row: 2, column: 2), entities: withSerpent) {
            started.flip(other.id, entities: withSerpent)
        }
        context.insert(Sheet(name: "Work in Progress", layout: started))
        context.insert(Sheet(name: "Tall Overhang", layout: tallLayout(using: entities)))
        try? context.save()
    }

    static func make() -> [Entity] {
        let specs: [(String, Team, Int, Footprint)] = [
            ("Bystander", .human, 1, .single),
            ("Hammerer", .human, 3, .single),
            ("Bomber", .human, 5, .single),
            ("King", .human, 7, .largeSquare),
            ("Imp", .demon, 2, .single),
            ("Fiend", .demon, 4, .single),
            ("Behemoth", .demon, 6, .largeSquare),
        ]
        return specs.enumerated().map { index, spec in
            let entity = Entity(name: spec.0, team: spec.1, strength: spec.2, footprint: spec.3)
            entity.rightArt = art(team: spec.1, facing: .right)
            // The chest, and larger on the large entities.
            entity.numberMarker = NumberMarker(point: .init(x: 0.5, y: 0.48), scale: spec.3 == .single ? 1 : 1.6)
            // Most have one drawing, mirrored to face left. A few have a
            // left-facing drawing of their own.
            if index.isMultiple(of: 3) {
                entity.leftArt = art(team: spec.1, facing: .left)
            }
            if spec.2 >= 3 {
                entity.damageSVG = Data(damageSVG.utf8)
            }
            return entity
        }
    }

    /// The hand-drawn sheet with a large demon above a large human, built
    /// from the sample entities.
    static func layout(using entities: [Entity]) -> SheetLayout {
        layout(using: entities, board: .compact, rows: [
            "H1 .. .. H5",
            "H3 D6 .. H1",
            "D4 .. .. D4",
            "D2 H7 .. D4",
        ])
    }

    /// A tall board with a large demon hanging over the top edge and a large
    /// human over the bottom, each half on the grid. 32 strength and 30 HP a side.
    static func tallLayout(using entities: [Entity]) -> SheetLayout {
        layout(using: entities, board: .tall, rows: [
            ".. .. .. ..",
            "H5 D6 .. H5",
            "D4 H3 D4 H3",
            "D2 H1 D2 H1",
            "D4 .. .. D4",
            ".. H7 .. ..",
        ])
    }

    /// Builds a layout from text, top row first, buffer rows included.
    private static func layout(using entities: [Entity], board: BoardShape, rows: [String]) -> SheetLayout {
        let traits = Dictionary(uniqueKeysWithValues: entities.map { ($0.uuid, $0.traits) })
        var layout = SheetLayout(board: board)
        // Each large entity is written once, at its lower-left cell.
        for (line, text) in rows.enumerated() {
            for (column, token) in text.split(separator: " ").enumerated() where token != ".." {
                let team: Team = token.first == "H" ? .human : .demon
                guard let entity = entities.first(where: { $0.team == team && "\($0.strength)" == token.dropFirst() }) else { continue }
                let cell = GridCell(row: rows.count - 1 - line - board.bufferRows, column: column - board.bufferColumns)
                layout.place(entity.traits, near: cell, entities: traits)
            }
        }
        return layout
    }

    /// A stick figure with one arm raised on the side it faces. Its chest
    /// is left clear for the strength number.
    static func art(team: Team, facing: Facing) -> Data {
        let size = CGSize(width: 600, height: 600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).pngData { _ in
            let direction: CGFloat = facing == .right ? 1 : -1
            let fill: UIColor = team == .human ? .white : UIColor(white: 0.55, alpha: 1)

            let limbs = UIBezierPath()
            limbs.lineCapStyle = .round
            limbs.lineJoinStyle = .round
            limbs.move(to: CGPoint(x: 300, y: 380)); limbs.addLine(to: CGPoint(x: 190, y: 560))
            limbs.move(to: CGPoint(x: 300, y: 380)); limbs.addLine(to: CGPoint(x: 410, y: 560))
            limbs.move(to: CGPoint(x: 300, y: 230)); limbs.addLine(to: CGPoint(x: 300 + direction * 190, y: 90))
            limbs.move(to: CGPoint(x: 300, y: 230)); limbs.addLine(to: CGPoint(x: 300 - direction * 150, y: 330))
            if team == .demon {
                limbs.move(to: CGPoint(x: 265, y: 80)); limbs.addLine(to: CGPoint(x: 240, y: 20))
                limbs.move(to: CGPoint(x: 335, y: 80)); limbs.addLine(to: CGPoint(x: 360, y: 20))
            }
            for (width, color) in [(CGFloat(76), UIColor.black), (52, fill)] {
                limbs.lineWidth = width
                color.setStroke()
                limbs.stroke()
            }

            let torso = UIBezierPath(roundedRect: CGRect(x: 215, y: 170, width: 170, height: 240), cornerRadius: 60)
            let head = UIBezierPath(ovalIn: CGRect(x: 240, y: 50, width: 120, height: 120))
            for shape in [torso, head] {
                fill.setFill(); shape.fill()
                UIColor.black.setStroke(); shape.lineWidth = 12; shape.stroke()
            }
        }
    }

    static let damageSVG = """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 600" fill="none" stroke="#d1242f" stroke-width="16" stroke-linecap="round">
      <path d="M150 140 L230 220 M230 140 L150 220"/>
      <path d="M380 420 L460 500 M460 420 L380 500"/>
      <path d="M400 150 L470 250 M430 140 L500 240"/>
    </svg>
    """
}
#endif
