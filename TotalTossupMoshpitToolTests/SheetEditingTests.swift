import Foundation
import SwiftData
import Testing
@testable import TotalTossupMoshpitTool

struct SheetEditingTests {
    let human = EntityTraits(team: .human, strength: 3)
    let demon = EntityTraits(team: .demon, strength: 2)
    let giant = EntityTraits(team: .demon, strength: 6, footprint: .largeSquare)

    var entities: [UUID: EntityTraits] {
        [human.id: human, demon.id: demon, giant.id: giant]
    }

    private func cell(_ row: Int, _ column: Int) -> GridCell { GridCell(row: row, column: column) }

    @Test func placingFacesThePairPartner() {
        var layout = SheetLayout()
        let left = layout.place(human, near: cell(0, 2), entities: entities)
        let right = layout.place(demon, near: cell(0, 3), entities: entities)
        #expect(left?.facing == .right)
        #expect(right?.facing == .left)
        #expect(layout.placements.count == 2)
    }

    @Test func placingReplacesWhatIsThere() {
        var layout = SheetLayout()
        layout.place(human, near: cell(1, 1), entities: entities)
        let second = layout.place(demon, near: cell(1, 1), entities: entities)
        #expect(layout.placements == [second])
    }

    @Test func aLargeEntityIsNudgedOntoTheGridAndClearsItsCells() {
        var layout = SheetLayout()
        layout.place(human, near: cell(3, 3), entities: entities)
        layout.place(human, near: cell(2, 2), entities: entities)
        let kept = layout.place(demon, near: cell(1, 3), entities: entities)
        let big = layout.place(giant, near: cell(3, 3), entities: entities)
        #expect(big?.anchor == cell(2, 2))
        #expect(big?.facing == .right)
        #expect(layout.placements == [kept, big])
        #expect(SheetAnalysis(layout, entities: entities).issues.allSatisfy {
            if case .overlap = $0 { false } else if case .offGrid = $0 { false } else { true }
        })
    }

    @Test func theTopPlacementIsFoundOnACell() {
        var layout = SheetLayout()
        let big = layout.place(giant, near: cell(0, 1), entities: entities)
        #expect(layout.placement(at: cell(1, 2), entities: entities) == big)
        #expect(layout.placement(at: cell(2, 2), entities: entities) == nil)
    }

    @Test func movingToAnEmptyCell() throws {
        var layout = SheetLayout()
        let placed = layout.place(human, near: cell(0, 0), entities: entities)!
        layout.move(placed.id, near: cell(2, 3), entities: entities)
        #expect(layout.placements.map(\.anchor) == [cell(2, 3)])
        #expect(layout.placements[0].facing == placed.facing)
    }

    @Test func movingOntoTheSameShapeSwaps() throws {
        var layout = SheetLayout()
        let first = layout.place(human, near: cell(0, 0), entities: entities)!
        let second = layout.place(demon, near: cell(3, 3), entities: entities)!
        layout.move(first.id, near: cell(3, 3), entities: entities)
        #expect(layout.placements.first { $0.id == first.id }?.anchor == cell(3, 3))
        #expect(layout.placements.first { $0.id == second.id }?.anchor == cell(0, 0))
    }

    @Test func movingALargeEntityRemovesWhatItLandsOn() throws {
        var layout = SheetLayout()
        let big = layout.place(giant, near: cell(0, 1), entities: entities)!
        layout.place(human, near: cell(2, 1), entities: entities)
        layout.place(demon, near: cell(2, 2), entities: entities)
        let kept = layout.place(human, near: cell(3, 0), entities: entities)
        layout.move(big.id, near: cell(1, 1), entities: entities)
        #expect(Set(layout.placements.map(\.id)) == [big.id, kept!.id])
        #expect(layout.placements.first { $0.id == big.id }?.anchor == cell(1, 1))
    }

    @Test func movingPastTheEdgeStopsAtTheEdge() throws {
        var layout = SheetLayout()
        let big = layout.place(giant, near: cell(0, 0), entities: entities)!
        layout.move(big.id, near: cell(5, -2), entities: entities)
        #expect(layout.placements[0].anchor == cell(2, 0))
    }

    @Test func movingToTheSamePlaceChangesNothing() throws {
        var layout = SheetLayout()
        let placed = layout.place(human, near: cell(1, 1), entities: entities)!
        let before = layout
        layout.move(placed.id, near: cell(1, 1), entities: entities)
        layout.move(UUID(), near: cell(0, 0), entities: entities)
        #expect(layout == before)
    }

    @Test func flippingAndRemoving() throws {
        var layout = SheetLayout()
        let placed = layout.place(human, near: cell(0, 0), entities: entities)!
        layout.flip(placed.id, entities: entities)
        #expect(layout.placements[0].facing == .left)
        layout.flip(placed.id, entities: entities)
        #expect(layout.placements[0].facing == .right)
        layout.remove(placed.id)
        #expect(layout.placements.isEmpty)
    }
}

@MainActor
struct SheetTests {
    @Test func aSheetStoresItsLayout() throws {
        let container = try ModelContainer(
            for: Entity.self, Sheet.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let sheet = Sheet(name: "Opening")
        container.mainContext.insert(sheet)
        let before = sheet.modifiedAt

        var layout = SheetLayout()
        layout.place(EntityTraits(team: .human, strength: 1), near: GridCell(row: 2, column: 1), entities: [:])
        layout.rooms.toggle(GridCell(row: 0, column: 0))
        sheet.layout = layout
        try container.mainContext.save()

        let fetched = try #require(try ModelContext(container).fetch(FetchDescriptor<Sheet>()).first)
        #expect(fetched.layout == layout)
        #expect(fetched.modifiedAt > before)
        #expect(fetched.displayName == "Opening")
        #expect(Sheet().displayName == "Untitled Sheet")
        #expect(Sheet().layout == SheetLayout())
    }

    @Test func theSampleSheetBreaksNoRules() {
        let entities = SampleEntities.make()
        let layout = SampleEntities.layout(using: entities)
        let traits = Dictionary(uniqueKeysWithValues: entities.map { ($0.uuid, $0.traits) })
        let analysis = SheetAnalysis(layout, entities: traits)
        #expect(layout.placements.count == 10)
        #expect(analysis.issues == [])
        #expect(analysis.strength(of: .human) == 38)
    }

    @Test func pointsMapToCells() {
        #expect(BoardMetrics(board: .compact, cell: 100).cell(at: CGPoint(x: 10, y: 10)) == GridCell(row: 3, column: 0))
        #expect(BoardMetrics(board: .compact, cell: 100).cell(at: CGPoint(x: 399, y: 399)) == GridCell(row: 0, column: 3))
        #expect(BoardMetrics(board: .compact, cell: 100).cell(at: CGPoint(x: 150, y: 250)) == GridCell(row: 1, column: 1))
        #expect(BoardMetrics(board: .compact, cell: 100).cell(at: CGPoint(x: -30, y: 900)) == GridCell(row: 0, column: 0))
        #expect(BoardMetrics(board: .compact, cell: 100).frame(of: [GridCell(row: 1, column: 1), GridCell(row: 2, column: 2)])
            == CGRect(x: 100, y: 100, width: 200, height: 200))
    }
}

@MainActor
struct SheetBrowserTests {
    @Test func aCopyKeepsTheLayoutUnderANewIdentity() {
        var layout = SheetLayout()
        layout.place(EntityTraits(team: .demon, strength: 2), near: GridCell(row: 1, column: 1), entities: [:])
        layout.rooms.toggle(GridCell(row: 3, column: 3))
        let sheet = Sheet(name: "Opening", layout: layout)
        let copy = sheet.copy()
        #expect(copy.name == "Opening copy")
        #expect(copy.layout == layout)
        #expect(copy.uuid != sheet.uuid)
        #expect(Sheet().copy().name == "Untitled Sheet copy")
    }

    @Test func sortingByNameReadsNumbersAsNumbers() {
        let sheets = ["Sheet 10", "sheet 2", "Arena", "Sheet 1"].map { Sheet(name: $0) }
        #expect(SheetSort.name.sorted(sheets).map(\.name) == ["Arena", "Sheet 1", "sheet 2", "Sheet 10"])
    }

    @Test func sortingByDate() {
        let first = Sheet(name: "First"), second = Sheet(name: "Second"), third = Sheet(name: "Third")
        let start = Date(timeIntervalSinceReferenceDate: 0)
        for (offset, sheet) in [first, second, third].enumerated() {
            sheet.createdAt = start.addingTimeInterval(Double(offset))
            sheet.modifiedAt = start.addingTimeInterval(Double(offset))
        }
        first.modifiedAt = start.addingTimeInterval(100)
        #expect(SheetSort.recent.sorted([second, third, first]).map(\.name) == ["First", "Third", "Second"])
        #expect(SheetSort.oldest.sorted([second, third, first]).map(\.name) == ["First", "Second", "Third"])
    }
}

/// A shape that is not the same both ways round lies mirrored when its
/// entity faces left.
struct MirroredShapeTests {
    /// Two cells along the bottom with a third above the right one.
    static let bend = Footprint([.init(rows: 0, columns: 0), .init(rows: 0, columns: 1), .init(rows: 1, columns: 1)])
    let serpent = EntityTraits(team: .demon, strength: 3, footprint: MirroredShapeTests.bend)
    let human = EntityTraits(team: .human, strength: 1)

    var entities: [UUID: EntityTraits] { [serpent.id: serpent, human.id: human] }

    private func cell(_ row: Int, _ column: Int) -> GridCell { GridCell(row: row, column: column) }

    @Test func mirroringFlipsWithinTheBoundingBox() {
        let mirrored = Self.bend.mirrored
        #expect(mirrored.offsets == [.init(rows: 0, columns: 0), .init(rows: 0, columns: 1), .init(rows: 1, columns: 0)])
        #expect(mirrored.mirrored == Self.bend)
        #expect(Self.bend.facing(.right) == Self.bend)
        #expect(Self.bend.facing(.left) == mirrored)
        #expect(Footprint.largeSquare.mirrored == .largeSquare)
        // A shape that does not cover its own anchor keeps its bounding box.
        let hook = Footprint([.init(rows: 0, columns: 1), .init(rows: 1, columns: 0), .init(rows: 1, columns: 1)])
        #expect(hook.mirrored.offsets == [.init(rows: 0, columns: 0), .init(rows: 1, columns: 0), .init(rows: 1, columns: 1)])
    }

    @Test func flippingMirrorsTheCellsCovered() {
        var layout = SheetLayout()
        let placed = layout.place(serpent, near: cell(0, 0), entities: entities)!
        #expect(Set(layout.cells(of: placed, entities: entities)) == [cell(0, 0), cell(0, 1), cell(1, 1)])
        layout.flip(placed.id, entities: entities)
        #expect(layout.placements[0].anchor == cell(0, 0))
        #expect(Set(layout.cells(of: layout.placements[0], entities: entities)) == [cell(0, 0), cell(0, 1), cell(1, 0)])
    }

    @Test func flippingRemovesWhatTheShapeLandsOn() {
        var layout = SheetLayout()
        let placed = layout.place(serpent, near: cell(0, 0), entities: entities)!
        let kept = layout.place(human, near: cell(1, 2), entities: entities)!
        // The corner the shape leaves open, which it covers once mirrored.
        layout.place(human, near: cell(1, 0), entities: entities)
        #expect(layout.placements.count == 3)
        layout.flip(placed.id, entities: entities)
        #expect(Set(layout.placements.map(\.id)) == [placed.id, kept.id])
    }

    @Test func aCellFreedByFlippingCanBeFilled() {
        var layout = SheetLayout()
        let placed = layout.place(serpent, near: cell(0, 0), entities: entities)!
        layout.flip(placed.id, entities: entities)
        layout.place(human, near: cell(1, 1), entities: entities)
        #expect(layout.placements.count == 2)
        #expect(layout.placement(at: cell(1, 0), entities: entities)?.id == placed.id)
    }

    @Test func theRulesCountTheMirroredCells() {
        var layout = SheetLayout()
        let placed = layout.place(serpent, near: cell(0, 0), entities: entities)!
        layout.flip(placed.id, entities: entities)
        let analysis = SheetAnalysis(layout, entities: entities)
        #expect(analysis.occupants[cell(1, 0)]?.id == placed.id)
        #expect(analysis.occupants[cell(1, 1)] == nil)
        #expect(analysis.strength(of: .demon) == 9)
    }

    @Test func aFlipThatNoLongerFitsIsNudgedOntoTheBoard() {
        // On a square board, only the upper cell of the bend is on the grid:
        // the anchor is in the buffer's corner. Mirrored there, none would be.
        var layout = SheetLayout(board: .square)
        let placed = layout.place(serpent, near: cell(-1, -1), entities: entities)!
        #expect(placed.anchor == cell(-1, -1))
        layout.flip(placed.id, entities: entities)
        let flipped = layout.placements[0]
        #expect(flipped.facing == .left)
        #expect(Self.bend.mirrored.fits(at: flipped.anchor, in: .square))
    }

    @Test func swappingNeedsTheSameShapeTheSameWayRound() {
        var layout = SheetLayout()
        let first = layout.place(serpent, near: cell(0, 0), entities: entities)!
        let second = layout.place(serpent, near: cell(2, 0), entities: entities)!
        layout.flip(second.id, entities: entities)
        layout.move(first.id, near: cell(2, 0), entities: entities)
        // Not a swap: the mirrored one is in the way and is removed.
        #expect(layout.placements.map(\.id) == [first.id])
    }

    @MainActor @Test func theExportListsTheMirroredCells() {
        let entity = Entity(name: "Serpent", team: .demon, strength: 3, footprint: Self.bend)
        var layout = SheetLayout()
        let traits = [entity.uuid: entity.traits]
        let placed = layout.place(entity.traits, near: cell(0, 0), entities: traits)!
        layout.flip(placed.id, entities: traits)
        let document = SheetDocument(sheet: Sheet(name: "Bend", layout: layout), library: [entity])
        #expect(document.placements[0].facing == .left)
        #expect(Set(document.placements[0].cells) == ["0000", "0001", "0100"])
        // The entity itself is always described facing right.
        #expect(document.entities[0].footprint == Self.bend)
    }
}

@MainActor
struct MirroredPlaceholderTests {
    @Test func theBadgeStaysOnItsCellOfTheShape() {
        let bend = MirroredShapeTests.bend
        #expect(bend.badgeOffset(facing: .right) == .init(rows: 0, columns: 0))
        #expect(bend.badgeOffset(facing: .left) == .init(rows: 0, columns: 1))
        #expect(bend.mirrored.offsets.contains(bend.badgeOffset(facing: .left)))
    }
}
