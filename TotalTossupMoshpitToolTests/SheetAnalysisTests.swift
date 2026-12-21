import Foundation
import Testing
@testable import TotalTossupMoshpitTool

/// Layouts copied from the hand-drawn sheets.
struct HandDrawnSheetTests {
    @Test func openingSheetIsValid() {
        let sheet = SheetFixture(
            "D2 H3 D2 H1",
            "H3 D2 D2 H1",
            "H1 D2 D2 H3",
            "H1 D2 H3 D2"
        )
        #expect(sheet.analysis.issues == [])
        #expect(sheet.analysis.strength(of: .human) == 16)
        #expect(sheet.analysis.strength(of: .demon) == 16)
    }

    @Test func aLargeDemonCountsOncePerCell() {
        let sheet = SheetFixture(
            "D2 H5  H5  D4",
            "H5 D6+ D6+ H5",
            "H5 D6+ D6+ H1",
            "D2 H3  H5  D2"
        )
        #expect(sheet.layout.placements.count == 13)
        #expect(sheet.analysis.issues == [])
        #expect(sheet.analysis.strength(of: .human) == 34)
        #expect(sheet.analysis.strength(of: .demon) == 34)
    }

    @Test func twoLargeEntitiesStackedInTheMiddleColumns() {
        let sheet = SheetFixture(
            "H1 D6+ D6+ H5",
            "H3 D6+ D6+ H1",
            "D4 H7+ H7+ D4",
            "D2 H7+ H7+ D4"
        )
        #expect(sheet.analysis.issues == [])
        #expect(sheet.analysis.strength(of: .human) == 38)
        #expect(sheet.analysis.strength(of: .demon) == 38)
        #expect(sheet.analysis.strength() == 76)
    }
}

struct LayoutRuleTests {
    @Test func anEmptySheetOnlyReportsEmptyCells() {
        let analysis = SheetAnalysis(SheetLayout(), entities: [:])
        #expect(analysis.issues == [.emptyCells(GridCell.all)])
        #expect(!analysis.isValid)
    }

    @Test func aPairOfTheSameTeamIsReported() {
        let sheet = SheetFixture(
            "D2 H2 D2 H2",
            "D2 H2 D2 H2",
            "D2 H2 D2 H2",
            "H2 H2 D2 D2"
        )
        #expect(sheet.analysis.issues == [
            .pairSameTeam(first: GridCell(row: 0, column: 0), team: .human),
            .pairSameTeam(first: GridCell(row: 0, column: 2), team: .demon),
        ])
    }

    @Test func aLargeEntityInTheOuterColumnsBreaksItsOwnPairs() {
        let sheet = SheetFixture(
            "D2  H2  D2 H2",
            "D2  H2  D2 H2",
            "H2+ H2+ D2 D2",
            "H2+ H2+ D2 D2"
        )
        let pairIssues = sheet.analysis.issues.filter {
            if case .pairSameTeam = $0 { true } else { false }
        }
        #expect(pairIssues.count == 4)
    }

    @Test func halfFilledPairsAreNotReported() {
        let sheet = SheetFixture(
            ".. .. .. ..",
            ".. .. .. ..",
            ".. .. .. ..",
            "H2 .. .. D2"
        )
        #expect(sheet.analysis.issues.count == 1)
        #expect(sheet.analysis.issues.first?.message == "14 cells are empty.")
    }

    @Test func unequalTeamsAreReported() {
        let sheet = SheetFixture(
            "D2 H3 D2 H2",
            "D2 H2 D2 H2",
            "D2 H2 D2 H2",
            "D2 H2 D2 H2"
        )
        #expect(sheet.analysis.issues == [.teamStrengthMismatch(human: 17, demon: 16)])
    }

    @Test func overlapsAndOverhangsAreReported() {
        var sheet = SheetFixture(
            "D2 H2 D2 H2",
            "D2 H2 D2 H2",
            "D2 H2 D2 H2",
            "D2 H2 D2 H2"
        )
        let big = EntityTraits(team: .demon, strength: 2, footprint: .largeSquare)
        sheet.entities[big.id] = big
        let placement = Placement(entityID: big.id, anchor: GridCell(row: 3, column: 0))
        sheet.layout.placements.append(placement)

        let analysis = sheet.analysis
        #expect(analysis.issues.contains(.offGrid(placement: placement.id)))
        #expect(analysis.issues.contains(.overlap(cell: GridCell(row: 3, column: 0))))
        #expect(analysis.issues.contains(.overlap(cell: GridCell(row: 3, column: 1))))
        // The later placement is on top.
        #expect(analysis.occupants[GridCell(row: 3, column: 1)] == placement)
        #expect(analysis.team(at: GridCell(row: 3, column: 1)) == .demon)
    }

    @Test func aPlacementWithoutItsEntityIsReported() {
        let placement = Placement(entityID: UUID(), anchor: GridCell(row: 0, column: 0))
        let analysis = SheetAnalysis(SheetLayout(placements: [placement]), entities: [:])
        #expect(analysis.issues.first == .missingEntity(placement: placement.id))
        #expect(analysis.occupants.isEmpty)
    }
}

struct RoomRuleTests {
    @Test func balancedRoomsAreValid() {
        let sheet = SheetFixture(
            "D2 H3 D2 H1",
            "H3 D2 D2 H1",
            "H1 D2 D2 H3",
            "H1 D2 H3 D2",
            rooms: SheetFixture.topAndBottom
        )
        #expect(sheet.analysis.issues == [])
        #expect(sheet.analysis.strength(inRoom: 0) == 16)
        #expect(sheet.analysis.strength(inRoom: 1) == 16)
        #expect(sheet.analysis.strength(of: .human, inRoom: 1) == 8)
    }

    @Test func unbalancedRoomsAreReported() {
        let sheet = SheetFixture(
            "D4 H4 D4 H4",
            "D4 H4 D4 H4",
            "D2 H2 D2 H2",
            "D2 H2 D2 H2",
            rooms: SheetFixture.topAndBottom
        )
        #expect(sheet.analysis.issues == [.roomStrengthMismatch(firstRoom: 16, secondRoom: 32)])
    }

    @Test func aLargeEntityAcrossTheLineIsReported() {
        let sheet = SheetFixture(
            "D2 H5  H5  D4",
            "H5 D6+ D6+ H5",
            "H5 D6+ D6+ H1",
            "D2 H3  H5  D2",
            rooms: SheetFixture.topAndBottom
        )
        let large = sheet.layout.placements.last!
        #expect(sheet.analysis.issues.contains(.splitAcrossRooms(placement: large.id)))
    }

    @Test func aOneCellRoomIsTooSmall() {
        let sheet = SheetFixture(
            "D2 H2 D2 H2",
            "D2 H2 D2 H2",
            "D2 H2 D2 H2",
            "D2 H2 D2 H2",
            rooms: RoomMap(secondRoom: [GridCell(row: 3, column: 3)])
        )
        #expect(sheet.analysis.issues == [
            .roomStrengthMismatch(firstRoom: 30, secondRoom: 2),
            .roomTooSmall(room: 1, cellCount: 1),
        ])
    }

    @Test func aRoomInTwoPiecesIsReported() {
        let sheet = SheetFixture(
            "D2 H2 D2 H2",
            "D2 H2 D2 H2",
            "D2 H2 D2 H2",
            "D2 H2 D2 H2",
            rooms: RoomMap(secondRoom: GridCell.all.filter { $0.column == 0 || $0.column == 3 })
        )
        #expect(sheet.analysis.issues == [.roomDisconnected(room: 1)])
    }

    @Test func roomRulesAreSkippedForOneRoom() {
        let sheet = SheetFixture(
            "D4 H4 D4 H4",
            "D4 H4 D4 H4",
            "D2 H2 D2 H2",
            "D2 H2 D2 H2"
        )
        #expect(sheet.analysis.issues == [])
    }

    @Test func layoutsRoundTripThroughJSON() throws {
        let sheet = SheetFixture(
            "D2 H5  H5  D4",
            "H5 D6+ D6+ H5",
            "H5 D6+ D6+ H1",
            "D2 H3  H5  D2",
            rooms: SheetFixture.topAndBottom
        )
        let data = try JSONEncoder().encode(sheet.layout)
        #expect(try JSONDecoder().decode(SheetLayout.self, from: data) == sheet.layout)
    }
}

struct FlaggedCellTests {
    @Test func aValidSheetFlagsNothing() {
        let sheet = SheetFixture(
            "D2 H3 D2 H1",
            "H3 D2 D2 H1",
            "H1 D2 D2 H3",
            "H1 D2 H3 D2"
        )
        #expect(sheet.analysis.flaggedCells.isEmpty)
    }

    @Test func bothCellsOfASameTeamPairAreFlagged() {
        let sheet = SheetFixture(
            "D2 H2 D2 H2",
            "D2 H2 D2 H2",
            "D2 H2 D2 H2",
            "H2 H2 D2 H2"
        )
        #expect(sheet.analysis.flaggedCells == [GridCell(row: 0, column: 0), GridCell(row: 0, column: 1)])
    }

    @Test func anEntityAcrossTheRoomsIsFlaggedWhole() {
        let sheet = SheetFixture(
            "D2 H5  H5  D4",
            "H5 D6+ D6+ H5",
            "H5 D6+ D6+ H1",
            "D2 H3  H5  D2",
            rooms: SheetFixture.topAndBottom
        )
        #expect(sheet.analysis.flaggedCells == [
            GridCell(row: 1, column: 1), GridCell(row: 1, column: 2),
            GridCell(row: 2, column: 1), GridCell(row: 2, column: 2),
        ])
    }

    @Test func emptyCellsAndUnevenTotalsFlagNothing() {
        let sheet = SheetFixture(
            ".. .. .. ..",
            ".. .. .. ..",
            ".. .. .. ..",
            "H5 D2 .. ..",
            rooms: SheetFixture.topAndBottom
        )
        #expect(!sheet.analysis.issues.isEmpty)
        #expect(sheet.analysis.flaggedCells.isEmpty)
    }

    @Test func roomMessagesNameTheRoom() {
        #expect(LayoutIssue.roomTooSmall(room: 1, cellCount: 1).message == "Room B has 1 cell; it needs at least 2.")
        #expect(LayoutIssue.roomDisconnected(room: 0).message == "Room A is in separate pieces.")
        #expect(LayoutIssue.roomStrengthMismatch(firstRoom: 16, secondRoom: 22).message == "Room A totals 16 and room B totals 22.")
    }
}

@MainActor
struct WallDrawingTests {
    @Test func aWallUnderTheTopRowRunsAlongItsLowerEdge() {
        let wall = RoomMap.Wall(first: GridCell(row: 2, column: 1), second: GridCell(row: 3, column: 1))
        let ends = BoardMetrics(board: .compact, cell: 100).segment(for: wall)
        #expect(ends.start == CGPoint(x: 100, y: 100))
        #expect(ends.end == CGPoint(x: 200, y: 100))
    }

    @Test func aWallBetweenColumnsRunsDownTheSharedEdge() {
        let wall = RoomMap.Wall(first: GridCell(row: 0, column: 1), second: GridCell(row: 0, column: 2))
        let ends = BoardMetrics(board: .compact, cell: 100).segment(for: wall)
        #expect(ends.start == CGPoint(x: 200, y: 300))
        #expect(ends.end == CGPoint(x: 200, y: 400))
    }
}
