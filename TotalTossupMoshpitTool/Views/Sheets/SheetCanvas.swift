import SwiftUI

/// Draws a layout: the grid, the coin-flip labels and the entities. It does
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
    /// The coin-flip labels are left off thumbnails, where they are too small to read.
    var showsLabels = true
    /// The longest side to decode each entity's art at, in pixels.
    var artPixels = 400

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let cell = side / CGFloat(GridCell.gridSize)
            ZStack(alignment: .topLeading) {
                ForEach(GridCell.all, id: \.self) { gridCell in
                    Rectangle()
                        .fill(Self.isShaded(gridCell) ? Color(.systemGray5) : Color(.systemBackground))
                        .overlay {
                            if tintsRooms, layout.rooms[gridCell] == 1 {
                                Color.accentColor.opacity(0.25)
                            }
                            if highlight.contains(gridCell) {
                                Color.accentColor.opacity(0.3)
                            }
                        }
                        .border(Color.primary.opacity(0.25), width: 0.5)
                        .frame(width: cell, height: cell)
                        .offset(Self.origin(of: [gridCell], cell: cell))
                }
                ForEach(layout.placements) { placement in
                    let entity = entities[placement.entityID]
                    let covered = (entity?.footprint ?? .single).cells(at: placement.anchor)
                    let frame = Self.frame(of: covered, cell: cell)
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
                    // Leave room above a single-cell entity for its label.
                    .padding(.top, covered.count == 1 && showsLabels ? cell * 0.2 : cell * 0.06)
                    .padding([.horizontal, .bottom], cell * 0.06)
                    .frame(width: frame.width, height: frame.height)
                    .overlay {
                        if placement.id == selection {
                            RoundedRectangle(cornerRadius: cell * 0.08)
                                .strokeBorder(Color.accentColor, lineWidth: max(cell * 0.03, 2))
                        }
                    }
                    .offset(x: frame.minX, y: frame.minY)
                }
                ForEach(showsLabels ? GridCell.all : [], id: \.self) { gridCell in
                    Text(gridCell.flipLabel)
                        .font(.system(size: cell * 0.13, weight: .bold, design: .monospaced))
                        // A halo keeps the label readable over large art.
                        .shadow(color: Color(.systemBackground), radius: cell * 0.012)
                        .shadow(color: Color(.systemBackground), radius: cell * 0.012)
                        .shadow(color: Color(.systemBackground), radius: cell * 0.012)
                        .padding(.top, cell * 0.04)
                        .frame(width: cell, height: cell, alignment: .top)
                        .offset(Self.origin(of: [gridCell], cell: cell))
                }
                ForEach(flagged.sorted(), id: \.self) { gridCell in
                    Rectangle()
                        .strokeBorder(Color.orange, lineWidth: max(cell * 0.035, 2))
                        .frame(width: cell, height: cell)
                        .offset(Self.origin(of: [gridCell], cell: cell))
                }
                Path { path in
                    for wall in layout.rooms.walls {
                        let ends = Self.segment(for: wall, cell: cell)
                        path.move(to: ends.start)
                        path.addLine(to: ends.end)
                    }
                }
                .stroke(Color.primary, style: StrokeStyle(lineWidth: max(cell * 0.06, 4), lineCap: .square))
                .frame(width: side, height: side)
                .clipped()
                Rectangle()
                    .strokeBorder(Color.primary, lineWidth: max(cell * 0.02, 1.5))
                    .frame(width: side, height: side)
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    /// The pairs are shaded in a checkerboard, as on the printed sheets.
    static func isShaded(_ cell: GridCell) -> Bool {
        !(cell.row + cell.pairInRow).isMultiple(of: 2)
    }

    /// The rectangle bounding some cells. Row 0 is drawn at the bottom.
    static func frame(of cells: [GridCell], cell: CGFloat) -> CGRect {
        let rows = cells.map(\.row), columns = cells.map(\.column)
        guard let top = rows.max(), let bottom = rows.min(), let left = columns.min(), let right = columns.max() else {
            return .zero
        }
        return CGRect(
            x: CGFloat(left) * cell,
            y: CGFloat(GridCell.gridSize - 1 - top) * cell,
            width: CGFloat(right - left + 1) * cell,
            height: CGFloat(top - bottom + 1) * cell
        )
    }

    /// The two ends of the bold line along one wall.
    static func segment(for wall: RoomMap.Wall, cell: CGFloat) -> (start: CGPoint, end: CGPoint) {
        let first = frame(of: [wall.first], cell: cell)
        return wall.isHorizontal
            ? (CGPoint(x: first.minX, y: first.minY), CGPoint(x: first.maxX, y: first.minY))
            : (CGPoint(x: first.maxX, y: first.minY), CGPoint(x: first.maxX, y: first.maxY))
    }

    static func origin(of cells: [GridCell], cell: CGFloat) -> CGSize {
        let frame = frame(of: cells, cell: cell)
        return CGSize(width: frame.minX, height: frame.minY)
    }

    /// The cell under a point in a canvas of the given side. Points outside
    /// are pulled to the nearest edge cell.
    static func gridCell(at point: CGPoint, side: CGFloat) -> GridCell {
        let cell = side / CGFloat(GridCell.gridSize)
        let clamp = { (value: CGFloat) in min(max(Int((value / cell).rounded(.down)), 0), GridCell.gridSize - 1) }
        return GridCell(row: GridCell.gridSize - 1 - clamp(point.y), column: clamp(point.x))
    }
}
