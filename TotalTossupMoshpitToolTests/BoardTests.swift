import Foundation
import Testing
import UIKit
@testable import TotalTossupMoshpitTool

struct BoardShapeTests {
    @Test func eachShapeAddsItsBuffer() {
        #expect(BoardShape.compact.cells == GridCell.all)
        #expect((BoardShape.tall.rows, BoardShape.tall.columns) == (6, 4))
        #expect((BoardShape.square.rows, BoardShape.square.columns) == (6, 6))
        #expect(BoardShape.tall.cells.count == 24)
        #expect(BoardShape.square.cells.count == 36)

        let above = GridCell(row: 4, column: 1), beside = GridCell(row: 1, column: -1)
        #expect(!BoardShape.compact.contains(above))
        #expect(BoardShape.tall.contains(above))
        #expect(!BoardShape.tall.contains(beside))
        #expect(BoardShape.square.contains(beside))
        #expect(!BoardShape.square.contains(GridCell(row: 5, column: 0)))
    }

    @Test func aShapeMustKeepACellOnTheGrid() {
        let large = Footprint.largeSquare
        #expect(large.fits(at: GridCell(row: -1, column: 1), in: .tall))
        #expect(!large.fits(at: GridCell(row: -1, column: 1), in: .compact))
        #expect(large.fits(at: GridCell(row: 3, column: 1), in: .tall))
        #expect(!large.fits(at: GridCell(row: 1, column: -1), in: .tall))
        #expect(large.fits(at: GridCell(row: 1, column: -1), in: .square))
        // On a corner, one square of the four is on the grid.
        #expect(large.fits(at: GridCell(row: -1, column: -1), in: .square))
        #expect(large.fits(at: GridCell(row: 3, column: 3), in: .square))

        // A single cell in the buffer covers no grid cell.
        #expect(!Footprint.single.fits(at: GridCell(row: -1, column: 0), in: .tall))
        #expect(Footprint.single.clampedAnchor(near: GridCell(row: -1, column: 0), in: .tall) == GridCell(row: 0, column: 0))
        #expect(Footprint.single.clampedAnchor(near: GridCell(row: 4, column: 4), in: .square) == GridCell(row: 3, column: 3))
    }

    @Test func anchorsSnapToTheNearestFit() {
        let large = Footprint.largeSquare
        #expect(large.clampedAnchor(near: GridCell(row: 5, column: 1), in: .tall) == GridCell(row: 3, column: 1))
        #expect(large.clampedAnchor(near: GridCell(row: -1, column: -1), in: .tall) == GridCell(row: -1, column: 0))
        #expect(large.clampedAnchor(near: GridCell(row: -1, column: -1), in: .square) == GridCell(row: -1, column: -1))
        #expect(large.clampedAnchor(near: GridCell(row: 9, column: 9), in: .square) == GridCell(row: 3, column: 3))
        #expect(Footprint.rectangle(rows: 7, columns: 1).clampedAnchor(near: GridCell(row: 0, column: 0), in: .tall) == nil)
    }

    @Test func pointsMapToBufferCells() {
        let tall = BoardMetrics(board: .tall, cell: 100)
        #expect(tall.size == CGSize(width: 400, height: 600))
        #expect(tall.gridFrame == CGRect(x: 0, y: 100, width: 400, height: 400))
        #expect(tall.frame(of: [GridCell(row: 0, column: 0)]) == CGRect(x: 0, y: 400, width: 100, height: 100))
        #expect(tall.cell(at: CGPoint(x: 50, y: 50)) == GridCell(row: 4, column: 0))
        #expect(tall.cell(at: CGPoint(x: 50, y: 150)) == GridCell(row: 3, column: 0))
        #expect(tall.cell(at: CGPoint(x: 350, y: 599)) == GridCell(row: -1, column: 3))

        let square = BoardMetrics(board: .square, cell: 100)
        #expect(square.gridFrame == CGRect(x: 100, y: 100, width: 400, height: 400))
        #expect(square.cell(at: CGPoint(x: 50, y: 50)) == GridCell(row: 4, column: -1))
        #expect(square.cell(at: CGPoint(x: 900, y: 900)) == GridCell(row: -1, column: 4))
        #expect(BoardMetrics(board: .tall, fitting: CGSize(width: 400, height: 300)).cell == 50)
    }
}

struct OverhangAnalysisTests {
    let behemoth = EntityTraits(team: .demon, strength: 6, footprint: .largeSquare)
    let king = EntityTraits(team: .human, strength: 7, footprint: .largeSquare)

    var entities: [UUID: EntityTraits] { [behemoth.id: behemoth, king.id: king] }

    /// A demon hanging over the top edge, with or without a human over the bottom.
    func layout(_ board: BoardShape, withKing: Bool) -> SheetLayout {
        var layout = SheetLayout(board: board)
        layout.placements.append(Placement(entityID: behemoth.id, anchor: GridCell(row: 3, column: 1)))
        if withKing {
            layout.placements.append(Placement(entityID: king.id, anchor: GridCell(row: -1, column: 1)))
        }
        return layout
    }

    @Test func strengthCountsGridCellsAndHealthCountsEverySquare() {
        let analysis = SheetAnalysis(layout(.tall, withKing: true), entities: entities)
        #expect(analysis.strength(of: .demon) == 12)
        #expect(analysis.strength(of: .human) == 14)
        #expect(analysis.health(of: .demon) == 12)
        #expect(analysis.health(of: .human) == 12)
        #expect(analysis.occupants.count == 4)
        #expect(!analysis.issues.contains { if case .offGrid = $0 { true } else { false } })
        #expect(!analysis.issues.contains { if case .teamHealthMismatch = $0 { true } else { false } })
    }

    @Test func unevenOverhangIsAHealthWarning() {
        let analysis = SheetAnalysis(layout(.tall, withKing: false), entities: entities)
        #expect(analysis.issues.contains(.teamHealthMismatch(human: 0, demon: 12)))
        #expect(LayoutIssue.teamHealthMismatch(human: 30, demon: 24).message == "Humans have 30 HP and demons have 24.")
    }

    @Test func aBoardWithoutRoomFlagsTheOverhang() {
        let layout = layout(.compact, withKing: true)
        let analysis = SheetAnalysis(layout, entities: entities)
        #expect(analysis.issues.filter { if case .offGrid = $0 { true } else { false } }.count == 2)
        #expect(analysis.flaggedCells == [
            GridCell(row: 3, column: 1), GridCell(row: 3, column: 2),
            GridCell(row: 0, column: 1), GridCell(row: 0, column: 2),
        ])
        // Health is only compared where overhanging is allowed.
        #expect(!analysis.issues.contains { if case .teamHealthMismatch = $0 { true } else { false } })
        // Sideways room is not the same as room above and below.
        var sideways = SheetLayout(board: .tall)
        sideways.placements.append(Placement(entityID: king.id, anchor: GridCell(row: 1, column: -1)))
        #expect(SheetAnalysis(sideways, entities: entities).issues.contains(.offGrid(placement: sideways.placements[0].id)))
        sideways.board = .square
        #expect(!SheetAnalysis(sideways, entities: entities).issues.contains(.offGrid(placement: sideways.placements[0].id)))
    }

    @Test func anEntityWhollyInTheBufferIsFlagged() {
        var layout = SheetLayout(board: .tall)
        layout.placements.append(Placement(entityID: king.id, anchor: GridCell(row: 4, column: 0)))
        #expect(SheetAnalysis(layout, entities: entities).issues.contains(.offGrid(placement: layout.placements[0].id)))
    }

    @Test func roomsJudgeAnOverhangByItsGridCells() {
        var layout = layout(.tall, withKing: true)
        layout.rooms = SheetFixture.topAndBottom
        let analysis = SheetAnalysis(layout, entities: entities)
        #expect(!analysis.issues.contains { if case .splitAcrossRooms = $0 { true } else { false } })
        #expect(analysis.strength(inRoom: 1) == 12)
        #expect(analysis.strength(inRoom: 0) == 14)
    }
}

struct OverhangEditingTests {
    let king = EntityTraits(team: .human, strength: 7, footprint: .largeSquare)
    let imp = EntityTraits(team: .demon, strength: 2)

    var entities: [UUID: EntityTraits] { [king.id: king, imp.id: imp] }

    @Test func placingFollowsTheBoard() {
        var compact = SheetLayout()
        #expect(compact.place(king, near: GridCell(row: -1, column: 1), entities: entities)?.anchor == GridCell(row: 0, column: 1))

        var tall = SheetLayout(board: .tall)
        #expect(tall.place(king, near: GridCell(row: -1, column: 1), entities: entities)?.anchor == GridCell(row: -1, column: 1))
        #expect(tall.place(imp, near: GridCell(row: 4, column: 0), entities: entities)?.anchor == GridCell(row: 3, column: 0))

        // A second large entity sharing a buffer square replaces the first.
        tall.place(king, near: GridCell(row: -1, column: 2), entities: entities)
        #expect(tall.placements.map(\.anchor) == [GridCell(row: 3, column: 0), GridCell(row: -1, column: 2)])
    }

    @Test func movingCanPushAnEntityOverTheEdge() {
        var layout = SheetLayout(board: .square)
        let placed = layout.place(king, near: GridCell(row: 1, column: 0), entities: entities)!
        layout.move(placed.id, near: GridCell(row: 1, column: -3), entities: entities)
        #expect(layout.placements[0].anchor == GridCell(row: 1, column: -1))
        layout.board = .compact
        // Choosing a smaller board keeps the entity; the analysis flags it.
        #expect(layout.placements.count == 1)
        layout.move(placed.id, near: GridCell(row: 1, column: -3), entities: entities)
        #expect(layout.placements[0].anchor == GridCell(row: 1, column: 0))
    }

    @Test func olderAndNewerSheetsStillRead() throws {
        let old = Data(#"{"placements":[],"rooms":{"mask":3}}"#.utf8)
        let decoded = try JSONDecoder().decode(SheetLayout.self, from: old)
        #expect(decoded.board == .compact)
        #expect(decoded.rooms.mask == 3)

        let future = Data(#"{"placements":[],"rooms":{"mask":0},"board":"hexagon"}"#.utf8)
        #expect(try JSONDecoder().decode(SheetLayout.self, from: future).board == .compact)

        var tall = SheetLayout(board: .tall)
        tall.place(king, near: GridCell(row: -1, column: 1), entities: entities)
        #expect(try JSONDecoder().decode(SheetLayout.self, from: JSONEncoder().encode(tall)) == tall)
    }
}

@MainActor
struct OverhangSampleTests {
    let library = SampleEntities.make()

    @Test func theTallSampleFollowsEveryRule() {
        let layout = SampleEntities.tallLayout(using: library)
        let traits = Dictionary(uniqueKeysWithValues: library.map { ($0.uuid, $0.traits) })
        let analysis = SheetAnalysis(layout, entities: traits)
        #expect(layout.placements.count == 14)
        #expect(analysis.issues == [])
        #expect(analysis.strength(of: .human) == 32)
        #expect(analysis.strength(of: .demon) == 32)
        #expect(analysis.health(of: .human) == 30)
        #expect(analysis.health(of: .demon) == 30)
    }

    @Test func theExportDescribesTheOverhang() throws {
        let sheet = Sheet(name: "Tall", layout: SampleEntities.tallLayout(using: library))
        let document = SheetDocument(sheet: sheet, library: library)
        #expect(document.layout == .tall)
        #expect(document.grid.bufferRows == 1)
        #expect(document.grid.bufferColumns == 0)
        #expect(document.totals.strength == .init(human: 32, demon: 32, rooms: [64]))
        #expect(document.totals.health == .init(human: 30, demon: 30))

        let king = try #require(document.entities.first { $0.strength == 7 })
        let placed = try #require(document.placements.first { $0.entity == king.id })
        #expect(placed.anchor.row == -1)
        #expect(placed.anchor.flips == nil)
        #expect(placed.cells == ["0001", "0010"])
        #expect(placed.squaresOffGrid == 2)
        #expect(document.placements.filter { $0.squaresOffGrid == 0 }.count == 12)

        let url = try Exporter.dataFile(for: sheet, library: library)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("\"layout\" : \"tall\""))
        #expect(try ExportFormat.decoder().decode(SheetDocument.self, from: Data(contentsOf: url)) == document)
    }

    @Test func theImageGrowsByTheBuffer() throws {
        let tall = try #require(Exporter.image(of: SampleEntities.tallLayout(using: library), library: library, side: 400))
        #expect(tall.size == CGSize(width: 400, height: 600))
        var square = SampleEntities.layout(using: library)
        square.board = .square
        #expect(try #require(Exporter.image(of: square, library: library, side: 400)).size == CGSize(width: 600, height: 600))
    }
}
