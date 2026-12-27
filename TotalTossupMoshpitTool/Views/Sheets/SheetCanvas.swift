import SwiftUI

/// Where a board's cells are drawn. Row 0 is at the bottom, and the buffer
/// around the grid, if the board has one, is part of the drawing.
struct BoardMetrics {
    let board: BoardShape
    /// The side of one cell.
    let cell: CGFloat

    init(board: BoardShape, cell: CGFloat) {
        self.board = board
        self.cell = cell
    }

    /// The largest board that fits in `size`.
    init(board: BoardShape, fitting size: CGSize) {
        self.init(board: board, cell: min(size.width / CGFloat(board.columns), size.height / CGFloat(board.rows)))
    }

    var size: CGSize {
        CGSize(width: CGFloat(board.columns) * cell, height: CGFloat(board.rows) * cell)
    }

    /// Width over height.
    var aspectRatio: CGFloat { CGFloat(board.columns) / CGFloat(board.rows) }

    /// The 4×4 grid itself.
    var gridFrame: CGRect {
        frame(of: [GridCell(row: 0, column: 0), GridCell(row: GridCell.gridSize - 1, column: GridCell.gridSize - 1)])
    }

    /// The rectangle bounding some cells.
    func frame(of cells: [GridCell]) -> CGRect {
        let rows = cells.map(\.row), columns = cells.map(\.column)
        guard let top = rows.max(), let bottom = rows.min(), let left = columns.min(), let right = columns.max() else {
            return .zero
        }
        return CGRect(
            x: CGFloat(left + board.bufferColumns) * cell,
            y: CGFloat(GridCell.gridSize - 1 + board.bufferRows - top) * cell,
            width: CGFloat(right - left + 1) * cell,
            height: CGFloat(top - bottom + 1) * cell
        )
    }

    func origin(of cells: [GridCell]) -> CGSize {
        let frame = frame(of: cells)
        return CGSize(width: frame.minX, height: frame.minY)
    }

    /// The pair label's letter size, against a cell's side.
    static let pairLabelSize = 0.15
    /// How far down its row a pair's label sits, against a cell's side:
    /// halfway, so the two sides of the pair face each other across it.
    static let pairLabelDrop = 0.5

    /// The middle of a pair's label: on the line between its two cells,
    /// halfway down the row.
    func pairLabelCentre(of pair: GridCell) -> CGPoint {
        let frame = frame(of: [pair, pair.pairPartner])
        return CGPoint(x: frame.midX, y: frame.minY + cell * Self.pairLabelDrop)
    }

    /// The stretch of the line between a pair's cells left out for its label.
    func pairLabelGap(of pair: GridCell) -> ClosedRange<CGFloat> {
        let centre = pairLabelCentre(of: pair).y
        let half = cell * Self.pairLabelSize * 0.55
        return (centre - half)...(centre + half)
    }

    /// The two ends of the bold line along one wall.
    func segment(for wall: RoomMap.Wall) -> (start: CGPoint, end: CGPoint) {
        let first = frame(of: [wall.first])
        return wall.isHorizontal
            ? (CGPoint(x: first.minX, y: first.minY), CGPoint(x: first.maxX, y: first.minY))
            : (CGPoint(x: first.maxX, y: first.minY), CGPoint(x: first.maxX, y: first.maxY))
    }

    /// The cell under a point, buffer cells included. Points outside the
    /// board are pulled to the nearest edge cell.
    func cell(at point: CGPoint) -> GridCell {
        let column = min(max(Int((point.x / cell).rounded(.down)), 0), board.columns - 1)
        let line = min(max(Int((point.y / cell).rounded(.down)), 0), board.rows - 1)
        return GridCell(
            row: GridCell.gridSize - 1 + board.bufferRows - line,
            column: column - board.bufferColumns
        )
    }
}

/// Draws a layout: the grid, the pair labels and the entities. It does
/// no editing itself, so the editor and exports can share it.
struct SheetCanvas: View {
    let layout: SheetLayout
    /// The library, keyed by entity uuid.
    let entities: [UUID: Entity]
    /// A placement to outline.
    var selection: UUID?
    /// Cells to tint, such as where a dragged entity will land.
    var highlight: [GridCell] = []
    /// Cells that break a rule, marked with a warning border.
    var flagged: Set<GridCell> = []
    /// Tints room B so the two rooms can be told apart while painting them.
    var tintsRooms = false
    /// The pair labels are left off thumbnails, where they are too small to read.
    var showsLabels = true
    /// Outlines the buffer's squares, to show while editing where an entity
    /// can hang over the edge.
    var showsBuffer = false
    /// The longest side to decode each entity's art at, in pixels.
    var artPixels = 400

    var body: some View {
        GeometryReader { proxy in
            let metrics = BoardMetrics(board: layout.board, fitting: proxy.size)
            let cell = metrics.cell
            ZStack(alignment: .topLeading) {
                ForEach(layout.board.cells, id: \.self) { gridCell in
                    Group {
                        if gridCell.isOnGrid {
                            Rectangle()
                                .fill(Color(.systemBackground))
                                .overlay {
                                    if Self.isShaded(gridCell) {
                                        ShadePattern(cell: gridCell)
                                    }
                                }
                                .overlay {
                                    if tintsRooms, layout.rooms[gridCell] == 1 {
                                        Color.accentColor.opacity(0.25)
                                    }
                                }
                        } else if showsBuffer {
                            Rectangle()
                                .strokeBorder(Color.primary.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                .padding(cell * 0.04)
                        } else {
                            Color.clear
                        }
                    }
                    .overlay {
                        if highlight.contains(gridCell) {
                            Color.accentColor.opacity(0.3)
                        }
                    }
                    .frame(width: cell, height: cell)
                    .offset(metrics.origin(of: [gridCell]))
                }
                gridLines(metrics)
                // The grid's border goes under the entities, so one hanging
                // over an edge is drawn across it.
                Rectangle()
                    .strokeBorder(Color.primary, lineWidth: max(cell * 0.02, 1.5))
                    .frame(width: metrics.gridFrame.width, height: metrics.gridFrame.height)
                    .offset(x: metrics.gridFrame.minX, y: metrics.gridFrame.minY)
                ForEach(layout.placements) { placement in
                    let entity = entities[placement.entityID]
                    let covered = (entity?.footprint ?? .single).facing(placement.facing).cells(at: placement.anchor)
                    let frame = metrics.frame(of: covered)
                    Group {
                        if let entity {
                            EntityArtView(entity: entity, facing: placement.facing, maxPixels: artPixels)
                        } else {
                            Image(systemName: "questionmark.square.dashed")
                                .resizable()
                                .scaledToFit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(cell * 0.06)
                    .frame(width: frame.width, height: frame.height)
                    .overlay {
                        if placement.id == selection {
                            RoundedRectangle(cornerRadius: cell * 0.08)
                                .strokeBorder(Color.accentColor, lineWidth: max(cell * 0.03, 2))
                        }
                    }
                    .offset(x: frame.minX, y: frame.minY)
                }
                ForEach(flagged.sorted(), id: \.self) { gridCell in
                    Rectangle()
                        .strokeBorder(Color.orange, lineWidth: max(cell * 0.035, 2))
                        .frame(width: cell, height: cell)
                        .offset(metrics.origin(of: [gridCell]))
                }
                Path { path in
                    for wall in layout.rooms.walls {
                        let ends = metrics.segment(for: wall)
                        path.move(to: ends.start)
                        path.addLine(to: ends.end)
                    }
                }
                .stroke(Color.primary, style: StrokeStyle(lineWidth: max(cell * 0.06, 4), lineCap: .square))
                .frame(width: metrics.size.width, height: metrics.size.height)
                // The line's square ends would otherwise poke past the border.
                .clipShape(Path(metrics.gridFrame))
                // Last, so a warning border or a room line along the same edge
                // runs behind the label rather than through it.
                ForEach(showsLabels ? Self.pairs : [], id: \.self) { pair in
                    let centre = metrics.pairLabelCentre(of: pair)
                    Text(pair.pairLabel)
                        .font(.system(size: cell * BoardMetrics.pairLabelSize, weight: .heavy, design: .rounded))
                        .tracking(cell * 0.012)
                        // A halo keeps the label readable over large art.
                        .shadow(color: Color(.systemBackground), radius: cell * 0.012)
                        .shadow(color: Color(.systemBackground), radius: cell * 0.012)
                        .shadow(color: Color(.systemBackground), radius: cell * 0.012)
                        .fixedSize()
                        .position(centre)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: metrics.size.width, height: metrics.size.height, alignment: .topLeading)
            // An entity the board has no room for is cut off at its edge
            // rather than drawn over whatever surrounds the canvas.
            .clipped()
        }
        .aspectRatio(BoardMetrics(board: layout.board, cell: 1).aspectRatio, contentMode: .fit)
    }

    /// The left cell of every pair, which stands for the pair.
    static let pairs = GridCell.all.filter { $0.column.isMultiple(of: 2) }

    /// The lines of the grid. The lines around a pair are the stronger ones;
    /// the line between a pair's two cells is fine and breaks for the label.
    private func gridLines(_ metrics: BoardMetrics) -> some View {
        let cell = metrics.cell
        let grid = metrics.gridFrame
        return ZStack {
            Path { path in
                for line in 1..<GridCell.gridSize {
                    let y = grid.minY + CGFloat(line) * cell
                    path.move(to: CGPoint(x: grid.minX, y: y))
                    path.addLine(to: CGPoint(x: grid.maxX, y: y))
                }
                for column in stride(from: 2, to: GridCell.gridSize, by: 2) {
                    let x = grid.minX + CGFloat(column) * cell
                    path.move(to: CGPoint(x: x, y: grid.minY))
                    path.addLine(to: CGPoint(x: x, y: grid.maxY))
                }
            }
            .stroke(Color.primary.opacity(0.55), lineWidth: max(cell * 0.012, 1))
            Path { path in
                for pair in Self.pairs {
                    let frame = metrics.frame(of: [pair])
                    let gap = showsLabels ? metrics.pairLabelGap(of: pair) : nil
                    path.move(to: CGPoint(x: frame.maxX, y: frame.minY))
                    if let gap {
                        path.addLine(to: CGPoint(x: frame.maxX, y: gap.lowerBound))
                        path.move(to: CGPoint(x: frame.maxX, y: gap.upperBound))
                    }
                    path.addLine(to: CGPoint(x: frame.maxX, y: frame.maxY))
                }
            }
            .stroke(Color.primary.opacity(0.35), lineWidth: max(cell * 0.006, 0.5))
        }
        .frame(width: metrics.size.width, height: metrics.size.height)
    }

    /// The pairs are shaded in a checkerboard, as on the printed sheets.
    static func isShaded(_ cell: GridCell) -> Bool {
        !(cell.row + cell.pairInRow).isMultiple(of: 2)
    }
}
