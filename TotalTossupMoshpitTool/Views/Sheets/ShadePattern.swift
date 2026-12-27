import SwiftUI

/// The shading of a pair's cells: short dashes scattered at every angle, in
/// a dim ink, as on the printed sheets. The dashes are worked out from the
/// cell's place on the grid, so a sheet looks the same every time it is
/// drawn and in its exported image, and the pattern runs unbroken across
/// the two cells of a pair.
struct ShadePattern: View {
    let cell: GridCell

    var body: some View {
        GeometryReader { proxy in
            let side = proxy.size.width
            Path { path in
                for dash in Self.dashes(in: cell) {
                    path.move(to: CGPoint(x: dash.start.x * side, y: dash.start.y * side))
                    path.addLine(to: CGPoint(x: dash.end.x * side, y: dash.end.y * side))
                }
            }
            .stroke(Color.primary.opacity(Self.ink), style: StrokeStyle(lineWidth: max(side * Self.weight, 0.5), lineCap: .round))
        }
        .clipped()
        .accessibilityHidden(true)
    }

    /// Dashes along one side of a cell.
    static let density = 9
    /// A dash's length against a cell's side, shortest to longest.
    static let length = 0.045...0.085
    /// A dash's thickness against a cell's side.
    static let weight = 0.022
    /// How dark the dashes are: dim, so entities and labels stand out.
    static let ink = 0.38

    struct Dash: Equatable {
        /// In cell sides from the cell's top left corner; a dash near an
        /// edge can run past it.
        var start: CGPoint
        var end: CGPoint
    }

    /// The dashes drawn on a cell. One sits in each square of a fine
    /// lattice laid over the whole grid, nudged off centre and turned by
    /// amounts fixed by the square. A ring of the neighbouring cells'
    /// squares is included, so a dash crossing an edge is drawn from both
    /// sides.
    static func dashes(in cell: GridCell) -> [Dash] {
        let step = 1 / Double(density)
        var dashes: [Dash] = []
        for line in -1...density {
            for column in -1...density {
                // The square's place on the lattice over the whole grid.
                let x = cell.column * density + column
                let y = (GridCell.gridSize - 1 - cell.row) * density + line
                var random = Scatter(x: x, y: y)
                let centre = CGPoint(
                    x: (Double(column) + 0.5 + random.next(in: -0.32...0.32)) * step,
                    y: (Double(line) + 0.5 + random.next(in: -0.32...0.32)) * step
                )
                let angle = random.next(in: 0...Double.pi)
                let half = random.next(in: length) / 2
                let reach = CGPoint(x: cos(angle) * half, y: sin(angle) * half)
                dashes.append(Dash(
                    start: CGPoint(x: centre.x - reach.x, y: centre.y - reach.y),
                    end: CGPoint(x: centre.x + reach.x, y: centre.y + reach.y)
                ))
            }
        }
        return dashes
    }
}

/// Numbers that look random but are fixed by a place on the lattice.
struct Scatter {
    private var state: UInt64

    init(x: Int, y: Int) {
        state = UInt64(truncatingIfNeeded: x &* 73_856_093 ^ y &* 19_349_663) &+ 0x9E37_79B9_7F4A_7C15
    }

    /// SplitMix64.
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func next(in range: ClosedRange<Double>) -> Double {
        let unit = Double(next() >> 11) / Double(1 << 53)
        return range.lowerBound + unit * (range.upperBound - range.lowerBound)
    }
}
