import ImageIO
import UIKit

/// Decoded, downsized art. Source drawings can be thousands of pixels
/// across, far more than a library thumbnail or a grid cell needs.
@MainActor
final class ArtCache {
    static let shared = ArtCache()

    private let cache = NSCache<NSString, UIImage>()

    func image(for entity: Entity, facing: Facing, maxPixels: Int) -> (image: UIImage, isMirrored: Bool)? {
        guard let art = entity.art(facing: facing) else { return nil }
        let source: Facing = art.isMirrored ? facing.flipped : facing
        let key = "\(entity.uuid)|\(source.rawValue)|\(entity.artChangedAt.timeIntervalSinceReferenceDate)|\(maxPixels)" as NSString
        if let cached = cache.object(forKey: key) {
            return (cached, art.isMirrored)
        }
        guard let image = Self.downsample(art.data, maxPixels: maxPixels) else { return nil }
        cache.setObject(image, forKey: key)
        return (image, art.isMirrored)
    }

    /// The art for a facing with its drop shadow and halo drawn in, turned
    /// the way the entity faces. Made once and kept, as it takes dozens of
    /// passes over the drawing.
    func lifted(for entity: Entity, facing: Facing, maxPixels: Int) -> LiftedArt? {
        guard let art = image(for: entity, facing: facing, maxPixels: maxPixels) else { return nil }
        let footprint = entity.footprint
        let key = "\(entity.uuid)|\(facing.rawValue)|\(art.isMirrored)|\(entity.artChangedAt.timeIntervalSinceReferenceDate)|\(maxPixels)|\(footprint.columns)x\(footprint.rows)" as NSString
        if let cached = lifts.object(forKey: key) {
            return cached
        }
        let lifted = LiftedArt(art.image, mirrored: art.isMirrored, columns: footprint.columns, rows: footprint.rows)
        lifts.setObject(lifted, forKey: key)
        return lifted
    }

    private let lifts = NSCache<NSString, LiftedArt>()

    static func downsample(_ data: Data, maxPixels: Int) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return UIImage(cgImage: image)
    }
}

/// How art is lifted off the board: a dark shadow cast down and to the
/// right, and a white halo around the art and its shadow together, so an
/// entity stands clear of a patterned cell. Sizes are shares of a cell's
/// side, so every entity on a sheet is lifted alike.
enum EntityLift {
    /// How far the shadow falls, across and down.
    static let shadowOffset = 0.03
    /// How dark the shadow is.
    static let shadowInk = 0.6
    /// The halo's width.
    static let halo = 0.028
    /// How many copies of the outline, in a ring, make up the halo.
    static let haloSteps = 24
}

/// Art with its shadow and halo drawn in. They are drawn into the picture
/// itself, rather than added as effects when it is shown, so that sheets on
/// screen and exported images come out the same.
final class LiftedArt {
    /// The art, shadow and halo, with a clear margin all round.
    let image: UIImage
    /// The size of the art alone, in the image's pixels.
    let artSize: CGSize
    /// The margin added on every side for the shadow and halo, in pixels.
    let margin: CGFloat

    /// - Parameters:
    ///   - mirrored: Whether to turn the art to face the other way. The
    ///     shadow falls to the right either way.
    ///   - columns: The width, in cells, of the frame the art is fitted into.
    ///   - rows: The height, in cells, of that frame.
    init(_ art: UIImage, mirrored: Bool, columns: Int, rows: Int) {
        let size = CGSize(width: art.size.width * art.scale, height: art.size.height * art.scale)
        // The side of one cell, in the art's pixels, once the art is fitted
        // into its frame.
        let fitsWidth = size.width * CGFloat(rows) >= size.height * CGFloat(columns)
        let cell = fitsWidth ? size.width / CGFloat(columns) : size.height / CGFloat(rows)
        let offset = cell * EntityLift.shadowOffset
        let halo = cell * EntityLift.halo
        let margin = (offset + halo).rounded(.up) + 1
        let frame = CGRect(origin: CGPoint(x: margin, y: margin), size: size)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        // The outline filled with one colour.
        func silhouette(_ color: UIColor) -> UIImage {
            UIGraphicsImageRenderer(size: size, format: format).image { context in
                if mirrored {
                    context.cgContext.translateBy(x: size.width, y: 0)
                    context.cgContext.scaleBy(x: -1, y: 1)
                }
                art.draw(in: CGRect(origin: .zero, size: size))
                color.setFill()
                context.fill(CGRect(origin: .zero, size: size), blendMode: .sourceIn)
            }
        }
        let white = silhouette(.white)
        let dark = silhouette(.black)
        let canvas = CGSize(width: size.width + margin * 2, height: size.height + margin * 2)
        image = UIGraphicsImageRenderer(size: canvas, format: format).image { context in
            // The halo: the outline and the shadow's outline, each spread
            // by copies in a ring.
            for step in 0..<EntityLift.haloSteps {
                let angle = Double(step) / Double(EntityLift.haloSteps) * 2 * .pi
                let ring = frame.offsetBy(dx: cos(angle) * halo, dy: sin(angle) * halo)
                white.draw(in: ring)
                white.draw(in: ring.offsetBy(dx: offset, dy: offset))
            }
            white.draw(in: frame)
            white.draw(in: frame.offsetBy(dx: offset, dy: offset))
            dark.draw(in: frame.offsetBy(dx: offset, dy: offset), blendMode: .normal, alpha: EntityLift.shadowInk)
            if mirrored {
                context.cgContext.translateBy(x: canvas.width, y: 0)
                context.cgContext.scaleBy(x: -1, y: 1)
            }
            art.draw(in: frame)
        }
        artSize = size
        self.margin = margin
    }
}
