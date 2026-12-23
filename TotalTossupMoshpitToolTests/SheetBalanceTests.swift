import Foundation
import Testing
@testable import TotalTossupMoshpitTool

/// The six hand-drawn sheets, against figures worked out independently: an
/// exact walk and 20,000 sampled plays of each, which agreed.
struct HandDrawnBalanceTests {
    static let sheets: [SheetFixture] = [
        SheetFixture(
            "D2 H3 D2 H1",
            "H3 D2 D2 H1",
            "H1 D2 D2 H3",
            "H1 D2 H3 D2",
            rooms: rooms("1111", "0011", "0011", "0000")
        ),
        SheetFixture(
            "D2 H3 D4 H3",
            "D4 H3 H3 D2",
            "D2 H3 H3 D4",
            "H3 D4 H3 D2",
            rooms: rooms("1110", "1100", "1100", "1000")
        ),
        SheetFixture(
            "H5 D4 D4 H5",
            "H3 D4 H3 D2",
            "H3 D2 D4 H3",
            "H5 D4 D4 H1",
            rooms: rooms("1110", "1110", "1100", "0000")
        ),
        SheetFixture(
            "D4 H5 H5 D4",
            "H1 D4 D4 H5",
            "H5 D4 D4 H3",
            "D4 H3 H5 D4"
        ),
        SheetFixture(
            "D2 H5  H5  D4",
            "H5 D6+ D6+ H5",
            "H5 D6+ D6+ H1",
            "D2 H3  H5  D2"
        ),
        SheetFixture(
            "H1 D6+ D6+ H5",
            "H3 D6+ D6+ H1",
            "D4 H7+ H7+ D4",
            "D2 H7+ H7+ D4"
        ),
    ]

    /// Rooms from four lines, top row first, `1` for a cell in room B.
    static func rooms(_ rows: String...) -> RoomMap {
        RoomMap(secondRoom: rows.enumerated().flatMap { line, text in
            text.enumerated().filter { $0.element == "1" }
                .map { GridCell(row: GridCell.gridSize - 1 - line, column: $0.offset) }
        })
    }

    static func balance(sheet: Int, kosToLose: Int) -> SheetBalance {
        SheetBalance(sheets[sheet - 1].analysis.balanceSetup!, kosToLose: kosToLose)!
    }

    @Test func theSheetsAreTheOnesMeasured() {
        for sheet in Self.sheets { #expect(sheet.analysis.issues == []) }
    }

    @Test(arguments: [
        (1, 1, 0.55454, 11.0277, 6...16),
        (1, 3, 0.54320, 13.3640, 8...18),
        (2, 2, 0.46293, 7.5603, 4...11),
        (3, 3, 0.52372, 6.8966, 4...10),
        (4, 1, 0.53736, 7.2431, 5...9),
        (4, 4, 0.48056, 7.7773, 5...10),
        (5, 5, 0.50155, 8.0059, 5...11),
        (6, 1, 0.50427, 5.8527, 3...8),
        (6, 6, 0.50583, 7.3465, 5...10),
    ])
    func matchesTheMeasuredFigures(sheet: Int, kosToLose: Int, humansWin: Double, rounds: Double, usual: ClosedRange<Int>) {
        let balance = Self.balance(sheet: sheet, kosToLose: kosToLose)
        #expect(abs(balance.humansWin - humansWin) < 0.00002)
        #expect(abs(balance.rounds - rounds) < 0.0002)
        #expect(balance.usualRounds == usual)
        #expect(balance.neverEnds == 0)
    }

    @Test func twoRoomsAndManyKnockoutsCanDeadlock() {
        // Each team loses all four squares of a different room, and nobody
        // is left who can reach a fifth.
        let balance = Self.balance(sheet: 1, kosToLose: 5)
        #expect(abs(balance.neverEnds - 0.3656) < 0.0002)
        #expect(abs(balance.humansWin - 0.53991) < 0.00002)
    }
}

struct BalanceRuleTests {
    private func oneRoom(humans: [Int], demons: [Int], extraSquares: Int = 0) -> SheetBalance.Setup {
        func squares(_ strengths: [Int]) -> [SheetBalance.Square] {
            strengths.map { .init(strength: $0) } + (0..<extraSquares).map { _ in .init(strength: strengths[0], isOnGrid: false) }
        }
        return .init(groups: [
            .init(team: .human, room: 0, squares: squares(humans)),
            .init(team: .demon, room: 0, squares: squares(demons)),
        ])
    }

    @Test func matchingTeamsAreExactlyEven() {
        let mix = [1, 3, 3, 5, 5, 5, 5, 5]
        for kos in 1...4 {
            let balance = SheetBalance(oneRoom(humans: mix, demons: mix), kosToLose: kos)!
            #expect(abs(balance.humansWin - 0.5) < 1e-9)
        }
    }

    @Test func theFirstKnockoutTakesTwoWoundsOnEverySquareAndOneMore() {
        #expect(oneRoom(humans: [4, 4], demons: [4, 4]).marksToFirstKO == 5)
        #expect(oneRoom(humans: [4, 4], demons: [4, 4], extraSquares: 2).marksToFirstKO == 9)
    }

    @Test func aSingleAttackerDecidesItAtOnce() {
        // One cell a side, strength 3: whoever is landed on first deals the
        // three marks that knock the other out.
        let balance = SheetBalance(oneRoom(humans: [3], demons: [3]), kosToLose: 1)!
        #expect(balance.rounds == 1)
        #expect(balance.usualRounds == 1...1)
        #expect(balance.humansWin == 0.5)
    }

    @Test func squaresOffTheGridAddHealthButNeverAttack() {
        // The fourth sheet's teams with one more square of health each: 19
        // marks to the first knockout instead of 17.
        let humans = [1, 3, 3, 5, 5, 5, 5, 5]
        let demons = [Int](repeating: 4, count: 8)
        let compact = SheetBalance(oneRoom(humans: humans, demons: demons), kosToLose: 1)!
        let padded = SheetBalance(oneRoom(humans: humans, demons: demons, extraSquares: 1), kosToLose: 1)!
        #expect(abs(compact.humansWin - 0.5374) < 0.0005)
        #expect(abs(padded.humansWin - 0.4810) < 0.0015)
        #expect(padded.rounds > compact.rounds)
    }

    @Test func aRaceBetweenBigAndSmallHitsComesOutAsCounted() {
        // Two squares a side, so five marks for the first knockout. Humans
        // hit for 3 and need two rounds; demons hit for 1 and need five.
        // The demons win only if at most one of the first six rounds is the
        // humans': 7 of the 64 ways those rounds can fall.
        let balance = SheetBalance(oneRoom(humans: [3, 3], demons: [1, 1]), kosToLose: 1)!
        #expect(abs(balance.humansWin - 57.0 / 64) < 1e-12)
    }

    @Test func anOverhangingEntityCountsInTheRoomItStandsIn() {
        // A 2×2 demon with its top half above the grid, in room B.
        var fixture = SheetFixture(
            "H1 D2 H1 D2",
            "H1 D2 H1 D2",
            "H1 D2 H1 D2",
            "H1 D2 H1 D2",
            rooms: SheetFixture.topAndBottom
        )
        fixture.layout.board = .tall
        let top = GridCell(row: 3, column: 1)
        let old = fixture.layout.placements.first { $0.anchor == top }!
        fixture.layout.placements.removeAll { $0.id == old.id }
        let large = EntityTraits(team: .demon, strength: 2, footprint: .rectangle(rows: 2, columns: 1))
        fixture.entities[large.id] = large
        fixture.layout.placements.append(Placement(entityID: large.id, anchor: top))

        let groups = fixture.analysis.balanceSetup!.groups
        let roomB = groups.first { $0.team == .demon && $0.room == 1 }!
        #expect(roomB.squares.count == 5)
        #expect(roomB.squares.filter { !$0.isOnGrid }.count == 1)
        #expect(groups.first { $0.team == .demon && $0.room == 0 }!.squares.count == 4)
    }

    @Test func anUnfinishedSheetHasNoBalance() {
        #expect(SheetAnalysis(SheetLayout(), entities: [:]).balanceSetup == nil)
    }
}
