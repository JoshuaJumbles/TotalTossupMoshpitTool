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
