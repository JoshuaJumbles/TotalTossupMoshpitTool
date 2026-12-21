import SwiftUI

/// An entity as it appears on a sheet: its art for one facing, optionally
/// with the damage markings on top. Entities without art get a stand-in.
struct EntityArtView: View {
    let entity: Entity
    var facing: Facing = .right
    var showsDamage = false
    /// The longest side to decode the art at, in pixels.
    var maxPixels = 600

    var body: some View {
        let footprint = entity.footprint
        ZStack {
            if let art = ArtCache.shared.image(for: entity, facing: facing, maxPixels: maxPixels) {
                Image(uiImage: art.image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .scaleEffect(x: art.isMirrored ? -1 : 1)
            } else {
                placeholder
            }
            if showsDamage, let svg = entity.damageSVG {
                SVGOverlayView(svg: svg)
                    .allowsHitTesting(false)
            }
        }
        .aspectRatio(CGFloat(footprint.columns) / CGFloat(footprint.rows), contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("\(entity.displayName), strength \(entity.strength), facing \(facing.rawValue)")
    }

    /// The entity's shape, dashed, in its team's shade. The symbol and
    /// strength sit on the anchor cell, so the rest of the shape stays clear.
    private var placeholder: some View {
        GeometryReader { proxy in
            let footprint = entity.footprint
            let bounds = CGRect(origin: .zero, size: proxy.size)
            let line = max(footprint.frame(of: footprint.badgeOffset, in: bounds).width * 0.02, 1)
            // Inset, so the stroke along the outline stays inside the view.
            let rect = bounds.insetBy(dx: line / 2, dy: line / 2)
            let outline = footprint.outline(in: rect)
            let badge = footprint.frame(of: footprint.badgeOffset, in: rect)
            let side = badge.width
            ZStack(alignment: .topLeading) {
                outline
                    .fill(entity.team == .human ? Color(.systemBackground) : Color(.systemGray3))
                outline
                    .stroke(.primary.opacity(0.5), style: StrokeStyle(lineWidth: line, lineJoin: .round, dash: [side * 0.06]))
                VStack(spacing: 0) {
                    Image(systemName: entity.team == .human ? "figure.arms.open" : "flame.fill")
                        .font(.system(size: side * 0.3))
                    Text("\(entity.strength)")
                        .font(.system(size: side * 0.3, weight: .heavy, design: .rounded))
                }
                .foregroundStyle(.primary)
                .frame(width: badge.width, height: badge.height)
                .offset(x: badge.minX, y: badge.minY)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
    }
}

extension Footprint {
    /// The cell a placeholder's symbol and strength are drawn on: the anchor,
    /// or the lowest, leftmost cell of a shape that does not cover its anchor.
    var badgeOffset: Offset {
        let anchor = Offset(rows: 0, columns: 0)
        return offsets.contains(anchor) ? anchor : offsets[0]
    }

    /// Where one cell of the shape is drawn when the whole shape is fitted,
    /// centred, into `rect`. Row 0 is at the bottom.
    func frame(of offset: Offset, in rect: CGRect) -> CGRect {
        let cell = min(rect.width / CGFloat(columns), rect.height / CGFloat(rows))
        let left = rect.midX - cell * CGFloat(columns) / 2
        let top = rect.midY - cell * CGFloat(rows) / 2
        return CGRect(
            x: left + CGFloat(offset.columns) * cell,
            y: top + CGFloat(rows - 1 - offset.rows) * cell,
            width: cell,
            height: cell
        )
    }

    /// The outline of the cells covered, joined into one shape with no
    /// lines between neighbouring cells.
    func outline(in rect: CGRect) -> Path {
        let cells = offsets.map { CGPath(rect: frame(of: $0, in: rect), transform: nil) }
        return Path(cells.dropFirst().reduce(cells[0]) { $0.union($1) })
    }
}
