import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Checks files chosen for an entity before they are stored.
enum EntityImport {
    enum Failure: Error, Equatable, LocalizedError {
        case unreadable
        case notAnImage
        case notAnSVG

        var errorDescription: String? {
            switch self {
            case .unreadable: "The file could not be read."
            case .notAnImage: "That file is not an image this app can show."
            case .notAnSVG: "That file is not an SVG."
            }
        }
    }

    /// Reads a file picked from Files, which may live in another app's
    /// storage such as Dropbox.
    static func contents(of url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { throw Failure.unreadable }
        return data
    }

    /// Returns the data unchanged if it decodes as an image.
    static func art(from data: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              CGImageSourceCreateImageAtIndex(source, 0, nil) != nil
        else { throw Failure.notAnImage }
        return data
    }

    /// Returns the data unchanged if it is text with an `<svg` element.
    static func damageSVG(from data: Data) throws -> Data {
        guard let text = String(data: data, encoding: .utf8),
              text.range(of: "<svg", options: .caseInsensitive) != nil
        else { throw Failure.notAnSVG }
        return data
    }
}
