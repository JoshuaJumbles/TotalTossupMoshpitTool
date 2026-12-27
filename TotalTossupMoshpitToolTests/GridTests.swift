import Foundation
import Testing
@testable import TotalTossupMoshpitTool

struct GridCellTests {
    @Test func flipLabelsMatchThePrintedSheets() {
        #expect(GridCell(row: 0, column: 0).flipLabel == "0000")
        #expect(GridCell(row: 3, column: 3).flipLabel == "1111")
        #expect(GridCell(row: 0, column: 3).flipLabel == "0011")
        #expect(GridCell(row: 3, column: 0).flipLabel == "1100")
        #expect(GridCell(row: 2, column: 1).flipLabel == "1001")
    }

    @Test func flipsRoundTripForEveryCell() {
        #expect(GridCell.all.count == 16)
        for cell in GridCell.all {
            #expect(GridCell(flips: cell.flipLabel) == cell)
        }
        #expect(Set(GridCell.all.map(\.flipLabel)).count == 16)
    }

    @Test func badFlipsAreRejected() {
        #expect(GridCell(flips: "") == nil)
        #expect(GridCell(flips: "010") == nil)
        #expect(GridCell(flips: "01012") == nil)
        #expect(GridCell(flips: "01a1") == nil)
    }

    @Test func theLastFlipChoosesBetweenPairPartners() {
        for cell in GridCell.all {
            let partner = cell.pairPartner
            #expect(partner != cell)
            #expect(partner.pairPartner == cell)
            #expect(partner.row == cell.row)
            #expect(partner.pairInRow == cell.pairInRow)
            #expect(partner.flipLabel.dropLast() == cell.flipLabel.dropLast())
        }
    }

    @Test func aPairIsLabelledByItsFirstThreeFlips() {
        #expect(GridCell(row: 0, column: 0).pairLabel == "OOO")
        #expect(GridCell(row: 0, column: 3).pairLabel == "OOX")
        #expect(GridCell(row: 3, column: 2).pairLabel == "XXX")
        #expect(GridCell(row: 2, column: 1).pairLabel == "XOO")
        #expect(GridCell(row: 1, column: 2).pairLabel == "OXX")
        for cell in GridCell.all {
            #expect(cell.pairLabel == cell.pairPartner.pairLabel)
        }
        #expect(Set(GridCell.all.map(\.pairLabel)).count == 8)
        #expect(Set(GridCell.all.map(\.pairDescription)).count == 16)
        #expect(GridCell(row: 0, column: 2).pairDescription == "OOX left")
        #expect(GridCell(row: 0, column: 3).pairDescription == "OOX right")
    }

    @Test func aPairsLabelSitsOnTheLineBetweenItsCells() {
        let metrics = BoardMetrics(board: .tall, cell: 100)
        let pair = GridCell(row: 3, column: 2)
        let centre = metrics.pairLabelCentre(of: pair)
        #expect(centre.x == metrics.frame(of: [pair]).maxX)
        #expect(metrics.frame(of: [pair]).contains(CGPoint(x: centre.x - 1, y: centre.y)))
        let gap = metrics.pairLabelGap(of: pair)
        #expect(gap.contains(centre.y))
        #expect(gap.lowerBound > metrics.frame(of: [pair]).minY)
    }

    @Test func neighboursStayOnTheGrid() {
        #expect(GridCell(row: 0, column: 0).neighbours.count == 2)
        #expect(GridCell(row: 0, column: 1).neighbours.count == 3)
        #expect(GridCell(row: 1, column: 1).neighbours.count == 4)
    }
}

struct FootprintTests {
    @Test func shapesAreNormalised() {
        let shifted = Footprint([.init(rows: 2, columns: 3), .init(rows: 3, columns: 3), .init(rows: 2, columns: 3)])
        #expect(shifted.offsets == [.init(rows: 0, columns: 0), .init(rows: 1, columns: 0)])
        #expect(shifted == Footprint.rectangle(rows: 2, columns: 1))
        #expect(Footprint([]) == .single)
    }

    @Test func largeSquareCoversFourCells() {
        let cells = Footprint.largeSquare.cells(at: GridCell(row: 1, column: 1))
        #expect(Set(cells) == [
            GridCell(row: 1, column: 1), GridCell(row: 1, column: 2),
            GridCell(row: 2, column: 1), GridCell(row: 2, column: 2),
        ])
    }

    @Test func fittingAndClamping() {
        let square = Footprint.largeSquare
        #expect(square.fits(at: GridCell(row: 2, column: 2)))
        #expect(!square.fits(at: GridCell(row: 3, column: 2)))
        #expect(square.clampedAnchor(near: GridCell(row: 3, column: 3)) == GridCell(row: 2, column: 2))
        #expect(square.clampedAnchor(near: GridCell(row: -1, column: 1)) == GridCell(row: 0, column: 1))
        #expect(Footprint.rectangle(rows: 5, columns: 1).clampedAnchor(near: GridCell(row: 0, column: 0)) == nil)
    }

    @Test func shapesNeedNotCoverTheirAnchor() {
        // An L missing its bottom-left corner.
        let shape = Footprint([.init(rows: 0, columns: 1), .init(rows: 1, columns: 0), .init(rows: 1, columns: 1)])
        #expect(shape.cellCount == 3)
        #expect(!shape.cells(at: GridCell(row: 0, column: 0)).contains(GridCell(row: 0, column: 0)))
    }

    @Test func codableRoundTrip() throws {
        let data = try JSONEncoder().encode(Footprint.largeSquare)
        #expect(try JSONDecoder().decode(Footprint.self, from: data) == .largeSquare)
    }
}

struct RoomMapTests {
    @Test func aNewMapIsOneRoom() {
        #expect(RoomMap.single.roomCount == 1)
        #expect(RoomMap.single.walls.isEmpty)
        #expect(RoomMap(secondRoom: GridCell.all).roomCount == 1)
    }

    @Test func togglingMovesACellBetweenRooms() {
        var map = RoomMap.single
        let cell = GridCell(row: 3, column: 2)
        map.toggle(cell)
        #expect(map[cell] == 1)
        #expect(map.roomCount == 2)
        #expect(map.cells(in: 1) == [cell])
        map.toggle(cell)
        #expect(map == .single)
    }

    @Test func aStraightSplitHasFourWalls() {
        let map = SheetFixture.topAndBottom
        #expect(map.walls.count == 4)
        #expect(map.walls.allSatisfy { $0.isHorizontal && $0.first.row == 1 && $0.second.row == 2 })
        #expect(map.isConnected(0) && map.isConnected(1))
    }

    @Test func aWalledOffCornerHasTwoWalls() {
        let map = RoomMap(secondRoom: [GridCell(row: 3, column: 3)])
        #expect(map.walls.count == 2)
        #expect(map.walls.filter(\.isHorizontal).count == 1)
    }

    @Test func oppositeCornersAreNotConnected() {
        let map = RoomMap(secondRoom: [GridCell(row: 0, column: 0), GridCell(row: 3, column: 3)])
        #expect(!map.isConnected(1))
        #expect(map.isConnected(0))
    }

    @Test func aRoomCutInTwoByTheOtherIsNotConnected() {
        let map = RoomMap(secondRoom: GridCell.all.filter { $0.column == 1 })
        #expect(map.isConnected(1))
        #expect(!map.isConnected(0))
    }
}

struct ShadePatternTests {
    @Test func aCellsDashesAreTheSameEveryTime() {
        let cell = GridCell(row: 2, column: 1)
        #expect(ShadePattern.dashes(in: cell) == ShadePattern.dashes(in: cell))
        #expect(ShadePattern.dashes(in: cell) != ShadePattern.dashes(in: GridCell(row: 2, column: 2)))
    }

    @Test func dashesStayShortAndNearTheirCell() {
        for cell in GridCell.all {
            for dash in ShadePattern.dashes(in: cell) {
                let length = hypot(dash.end.x - dash.start.x, dash.end.y - dash.start.y)
                #expect(length >= ShadePattern.length.lowerBound - 0.0001)
                #expect(length <= ShadePattern.length.upperBound + 0.0001)
                for point in [dash.start, dash.end] {
                    #expect((-0.2...1.2).contains(point.x) && (-0.2...1.2).contains(point.y))
                }
            }
        }
    }

    /// A dash that crosses the edge between two cells is drawn by both, in
    /// the same place, so the pattern has no seam inside a pair.
    @Test func thePatternRunsUnbrokenAcrossAPair() {
        let left = GridCell(row: 1, column: 2)
        let fromLeft = ShadePattern.dashes(in: left).map { ($0.start.x - 1, $0.start.y, $0.end.x - 1, $0.end.y) }
        let fromRight = ShadePattern.dashes(in: left.pairPartner).map { ($0.start.x, $0.start.y, $0.end.x, $0.end.y) }
        let shared = fromLeft.filter { dash in
            fromRight.contains { abs($0.0 - dash.0) < 0.0001 && abs($0.1 - dash.1) < 0.0001 && abs($0.2 - dash.2) < 0.0001 && abs($0.3 - dash.3) < 0.0001 }
        }
        // The two columns of lattice squares either side of the edge.
        #expect(shared.count == 2 * (ShadePattern.density + 2))
    }
}
