import SwiftUI

/// An entity as it appears on a sheet: its art for one facing with its
/// strength number, optionally with the damage markings on top. Entities
/// without art get a stand-in.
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
                // Markings are drawn for the right-facing shape and follow
                // it when it is mirrored.
                SVGOverlayView(svg: svg)
                    .scaleEffect(x: facing == .left ? -1 : 1)
                    .allowsHitTesting(false)
            }
        }
        .aspectRatio(CGFloat(footprint.columns) / CGFloat(footprint.rows), contentMode: .fit)
        .overlay { number }
        .accessibilityElement()
        .accessibilityLabel("\(entity.displayName), strength \(entity.strength), facing \(facing.rawValue)")
    }

    /// The strength, drawn where the entity's marker puts it. The stand-in
    /// for missing art shows the strength itself.
    @ViewBuilder private var number: some View {
        if entity.art(facing: facing) != nil, let marker = entity.numberMarker, let point = entity.numberPoint(facing: facing) {
            GeometryReader { proxy in
                let cell = proxy.size.width / CGFloat(entity.footprint.columns)
                StrengthNumberView(strength: entity.strength, size: cell * marker.size)
                    .position(x: proxy.size.width * point.x, y: proxy.size.height * point.y)
            }
            .allowsHitTesting(false)
        }
    }

    /// The entity's shape, dashed, in its team's shade. The symbol and
    /// strength sit on the anchor cell, so the rest of the shape stays clear.
    private var placeholder: some View {
        GeometryReader { proxy in
            let footprint = entity.footprint.facing(facing)
            let bounds = CGRect(origin: .zero, size: proxy.size)
            // The symbol stays on the same cell of the shape as it mirrors.
            let badgeOffset = entity.footprint.badgeOffset(facing: facing)
            let line = max(footprint.frame(of: badgeOffset, in: bounds).width * 0.02, 1)
            // Inset, so the stroke along the outline stays inside the view.
            let rect = bounds.insetBy(dx: line / 2, dy: line / 2)
            let outline = footprint.outline(in: rect)
            let badge = footprint.frame(of: badgeOffset, in: rect)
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

/// A strength number as drawn on art: the hand-drawn digits, the same for
/// every entity, with a white edge so the number stands out from whatever
/// is drawn beneath it.
struct StrengthNumberView: View {
    let strength: Int
    /// The size of the number, in points: the digits stand about 0.72 of
    /// this tall, as a typeface's would at this font size.
    let size: CGFloat

    private static let edgeSteps = 16

    var body: some View {
        let edge = size * StrengthDigits.edge
        ZStack {
            // Copies of the number in a ring make the edge. Unlike a shadow
            // it stays crisp, and it comes out the same in exported images.
            ForEach(0..<Self.edgeSteps, id: \.self) { step in
                let angle = Double(step) / Double(Self.edgeSteps) * 2 * .pi
                digits(template: true)
                    .foregroundStyle(.white)
                    .offset(x: cos(angle) * edge, y: sin(angle) * edge)
            }
            digits(template: false)
        }
        .fixedSize()
        .accessibilityHidden(true)
    }

    private func digits(template: Bool) -> some View {
        let height = size * StrengthDigits.height
        // Each digit is drawn in the middle of a wide canvas, so the
        // canvases of a longer number overlap to bring the digits together.
        return HStack(spacing: -height * StrengthDigits.overlap) {
            ForEach(Array(StrengthDigits.names(for: strength).enumerated()), id: \.offset) { _, name in
                Image(decorative: name)
                    .renderingMode(template ? .template : .original)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(height: height)
            }
        }
    }
}

/// The hand-drawn digits in the asset catalog: ten drawings on canvases of
/// one size, black on clear, each digit in the middle of its canvas.
enum StrengthDigits {
    /// A canvas's height against the number's size. The ink fills 0.83 of
    /// the canvas, which makes the digits 0.72 of the size tall.
    static let height = 0.72 / 0.83
    /// How far neighbouring canvases overlap, against a canvas's height.
    static let overlap = 0.3
    /// The white edge's width against the number's size.
    static let edge = 0.035

    static func name(for digit: Int) -> String { "Digits/\(digit)" }

    /// The drawings that spell a number, most significant digit first.
    static func names(for number: Int) -> [String] {
        String(max(number, 0)).compactMap(\.wholeNumberValue).map(name(for:))
    }
}

extension Footprint {
    /// The cell a placeholder's symbol and strength are drawn on: the anchor,
    /// or the lowest, leftmost cell of a shape that does not cover its anchor.
    var badgeOffset: Offset {
        let anchor = Offset(rows: 0, columns: 0)
        return offsets.contains(anchor) ? anchor : offsets[0]
    }

    /// The badge cell's place in the shape as it lies for a facing.
    func badgeOffset(facing: Facing) -> Offset {
        let offset = badgeOffset
        return facing == .right ? offset : Offset(rows: offset.rows, columns: columns - 1 - offset.columns)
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
