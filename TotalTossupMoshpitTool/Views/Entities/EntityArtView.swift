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

    private var placeholder: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                RoundedRectangle(cornerRadius: side * 0.12)
                    .fill(entity.team == .human ? Color(.systemBackground) : Color(.systemGray3))
                RoundedRectangle(cornerRadius: side * 0.12)
                    .strokeBorder(.primary.opacity(0.5), style: StrokeStyle(lineWidth: max(side * 0.02, 1), dash: [side * 0.06]))
                VStack(spacing: 0) {
                    Image(systemName: entity.team == .human ? "figure.arms.open" : "flame.fill")
                        .font(.system(size: side * 0.3))
                    Text("\(entity.strength)")
                        .font(.system(size: side * 0.3, weight: .heavy, design: .rounded))
                }
                .foregroundStyle(.primary)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}
