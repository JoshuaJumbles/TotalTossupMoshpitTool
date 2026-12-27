import Foundation
import Testing
import UIKit
@testable import TotalTossupMoshpitTool

@MainActor
struct ExportTests {
    let library = SampleEntities.make()

    var sheet: Sheet {
        var layout = SampleEntities.layout(using: library)
        layout.rooms = RoomMap(secondRoom: GridCell.all.filter { $0.row >= 2 })
        return Sheet(name: "Kings / Behemoths", layout: layout)
    }

    @Test func aSheetDocumentDescribesTheWholeSheet() throws {
        let sheet = sheet
        let document = SheetDocument(sheet: sheet, library: library)
        #expect(document.format == "total-tossup-moshpit.sheet")
        #expect(document.version == 2)
        #expect(document.layout == .compact)
        #expect(document.grid.bufferRows == 0)
        #expect(document.id == sheet.uuid)
        #expect(document.roomCount == 2)
        #expect(document.rooms.count == 16)
        #expect(document.rooms["0000"] == 0)
        #expect(document.rooms["1111"] == 1)
        #expect(document.placements.count == 10)
        #expect(document.totals.strength == .init(human: 38, demon: 38, rooms: [42, 34]))
        #expect(document.totals.health == .init(human: 24, demon: 24))

        // Seven different entities are used; each is listed once, without art.
        #expect(document.entities.count == 7)
        #expect(document.entities.allSatisfy { $0.art == nil && $0.damage == nil })

        let king = try #require(document.entities.first { $0.strength == 7 })
        let placed = try #require(document.placements.first { $0.entity == king.id })
        #expect(placed.anchor.flips == "0001")
        #expect(placed.anchor.row == 0 && placed.anchor.column == 1)
        #expect(placed.cells == ["0001", "0010", "0101", "0110"])
    }

    @Test func aSheetDocumentRoundTripsThroughItsFile() throws {
        let sheet = sheet
        let url = try Exporter.dataFile(for: sheet, library: library)
        #expect(url.lastPathComponent == "Kings Behemoths.json")
        let decoded = try ExportFormat.decoder().decode(SheetDocument.self, from: Data(contentsOf: url))
        #expect(decoded == SheetDocument(sheet: sheet, library: library))

        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("\"facing\" : \"right\""))
        #expect(text.contains("\"team\" : \"demon\""))
        #expect(!text.contains("\"art\""))
    }

    @Test func aOneRoomSheetHasOneRoomTotal() {
        let document = SheetDocument(sheet: Sheet(name: "", layout: SampleEntities.layout(using: library)), library: library)
        #expect(document.name == "Untitled Sheet")
        #expect(document.roomCount == 1)
        #expect(document.totals.strength.rooms == [76])
        #expect(Set(document.rooms.values) == [0])
    }

    @Test func theSheetImageIsAWhiteSquareWithInk() throws {
        let image = try #require(Exporter.image(of: sheet.layout, library: library, side: 400))
        #expect(image.size == CGSize(width: 400, height: 400))
        #expect(image.scale == 1)

        let cgImage = try #require(image.cgImage)
        var pixels = [UInt8](repeating: 0, count: 400 * 400 * 4)
        let context = try #require(CGContext(
            data: &pixels, width: 400, height: 400, bitsPerComponent: 8, bytesPerRow: 1600,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 400, height: 400))
        let luminance = stride(from: 0, to: pixels.count, by: 4).map { Int(pixels[$0]) + Int(pixels[$0 + 1]) + Int(pixels[$0 + 2]) }
        #expect(luminance.filter { $0 > 720 }.count > 20_000, "an unshaded cell should be white, not a dark-mode colour")
        #expect(luminance.filter { $0 < 60 }.count > 1_000, "outlines and labels should be drawn in black")
    }

    @Test func theImageFileIsAPNG() throws {
        let url = try Exporter.imageFile(for: sheet, library: library)
        #expect(url.lastPathComponent == "Kings Behemoths.png")
        let image = try #require(UIImage(data: Data(contentsOf: url)))
        #expect(image.size == CGSize(width: 2048, height: 2048))
    }

    @Test func theLibraryFolderHoldsAManifestAndEveryFile() throws {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let root = try Exporter.libraryFolder(library, date: date)
        let document = try ExportFormat.decoder().decode(
            LibraryDocument.self,
            from: Data(contentsOf: root.appending(path: "library.json"))
        )
        #expect(document.format == "total-tossup-moshpit.library")
        #expect(document.exportedAt == date)
        #expect(document.entities.count == library.count)

        for (record, entity) in zip(document.entities, library) {
            #expect(record.id == entity.uuid)
            #expect(record.footprint == entity.footprint)
            let right = try #require(record.art?.right)
            #expect(right == "art/\(entity.uuid.uuidString)-right.png")
            #expect(try Data(contentsOf: root.appending(path: right)) == entity.rightArt)
            #expect((record.art?.left == nil) == (entity.leftArt == nil))
            #expect((record.damage == nil) == (entity.damageSVG == nil))
            if let damage = record.damage {
                #expect(try Data(contentsOf: root.appending(path: damage)) == entity.damageSVG)
            }
        }
    }

    @Test func theLibraryArchiveIsAZip() throws {
        let url = try Exporter.libraryArchive(library)
        #expect(url.lastPathComponent == "Moshpit Entities.zip")
        let data = try Data(contentsOf: url)
        #expect(data.prefix(2) == Data("PK".utf8))
        #expect(data.count > 10_000)
    }

    @Test func fileNamesAreMadeSafe() {
        #expect(ExportFormat.fileName("Sheet 3", fallback: "Sheet") == "Sheet 3")
        #expect(ExportFormat.fileName("a/b\\c: d?", fallback: "Sheet") == "a b c d")
        #expect(ExportFormat.fileName("  ..  ", fallback: "Sheet") == "Sheet")
        #expect(ExportFormat.fileName(String(repeating: "x", count: 200), fallback: "Sheet").count == 80)
    }

    @Test func artKeepsItsOwnFileType() throws {
        let png = try #require(library.first?.rightArt)
        #expect(Exporter.fileExtension(for: png) == "png")
        let jpeg = try #require(UIImage(data: png)?.jpegData(compressionQuality: 0.8))
        #expect(Exporter.fileExtension(for: jpeg) == "jpeg")
        #expect(Exporter.fileExtension(for: Data("junk".utf8)) == "png")
    }
}

@MainActor
struct NumberExportTests {
    /// How many pixels of a 100 pixel square around a point are near black.
    private func darkPixels(in image: UIImage, around centre: CGPoint) throws -> Int {
        let cg = try #require(image.cgImage)
        let scale = CGFloat(cg.width) / image.size.width
        let side = Int(100 * scale)
        let rect = CGRect(x: Int(centre.x * scale) - side / 2, y: Int(centre.y * scale) - side / 2, width: side, height: side)
        let crop = try #require(cg.cropping(to: rect))
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let context = try #require(CGContext(
            data: &bytes, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(crop, in: CGRect(x: 0, y: 0, width: side, height: side))
        return stride(from: 0, to: bytes.count, by: 4).count { bytes[$0] < 60 && bytes[$0 + 1] < 60 && bytes[$0 + 2] < 60 }
    }

    @Test func theSheetImageHasTheNumberDrawnIn() throws {
        let clear = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).pngData { _ in }
        let entity = Entity(team: .human, strength: 8)
        entity.setArt(clear, facing: .right)
        var layout = SheetLayout()
        layout.place(entity.traits, near: GridCell(row: 3, column: 0), entities: [entity.uuid: entity.traits])
        // The top-left cell of a 800 point sheet is 200 points across.
        let centre = CGPoint(x: 100, y: 100)

        let plain = try #require(Exporter.image(of: layout, library: [entity], side: 800))
        #expect(try darkPixels(in: plain, around: centre) == 0)

        entity.numberMarker = NumberMarker()
        let numbered = try #require(Exporter.image(of: layout, library: [entity], side: 800))
        #expect(try darkPixels(in: numbered, around: centre) > 100)
    }
}

@MainActor
struct EntityLiftTests {
    /// The brightness, 0 to 255, of the pixel at a point of an image.
    private func brightness(of image: UIImage, at point: CGPoint) throws -> Int {
        let cg = try #require(image.cgImage)
        let scale = CGFloat(cg.width) / image.size.width
        let crop = try #require(cg.cropping(to: CGRect(x: Int(point.x * scale), y: Int(point.y * scale), width: 1, height: 1)))
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(
            data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (Int(bytes[0]) + Int(bytes[1]) + Int(bytes[2])) / 3
    }

    /// A black square of art in the bottom left cell, which is not shaded:
    /// the exported image has its shadow to the right and below, and
    /// nothing but white on the other two sides.
    @Test func theSheetImageHasTheShadowDrawnIn() throws {
        let black = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).pngData { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        let entity = Entity(team: .human, strength: 1)
        entity.setArt(black, facing: .right)
        var layout = SheetLayout()
        layout.place(entity.traits, near: GridCell(row: 0, column: 0), entities: [entity.uuid: entity.traits])
        let image = try #require(Exporter.image(of: layout, library: [entity], side: 800))

        // The cell is 200 points across and the art is inset by 12, so it
        // runs from 12 to 188 across and 612 to 788 down. The shadow falls
        // 6 points to the right and below.
        #expect(try brightness(of: image, at: CGPoint(x: 100, y: 700)) < 30)
        // Sampled above the pair's label, which sits on this edge halfway down.
        let right = try brightness(of: image, at: CGPoint(x: 191, y: 650))
        #expect(right > 40 && right < 200)
        let below = try brightness(of: image, at: CGPoint(x: 100, y: 791))
        #expect(below > 40 && below < 200)
        #expect(try brightness(of: image, at: CGPoint(x: 8, y: 650)) > 240)
        #expect(try brightness(of: image, at: CGPoint(x: 100, y: 608)) > 240)
    }

    /// The brightness and opacity, 0 to 255, of a pixel of lifted art.
    private func pixel(of lifted: LiftedArt, x: CGFloat, y: CGFloat) throws -> (brightness: Int, alpha: Int) {
        let cg = try #require(lifted.image.cgImage)
        let crop = try #require(cg.cropping(to: CGRect(x: Int(x), y: Int(y), width: 1, height: 1)))
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(
            data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let alpha = Int(bytes[3])
        guard alpha > 0 else { return (0, 0) }
        // The colour as it is, not dimmed by how see-through the pixel is.
        return ((Int(bytes[0]) + Int(bytes[1]) + Int(bytes[2])) * 255 / (3 * alpha), alpha)
    }

    /// Art that is black in its left half and clear in its right, 400
    /// pixels square, so a cell is 400 pixels: the shadow falls 12 pixels
    /// and the halo is 11 wide.
    private var halfBlack: UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 400, height: 400), format: format).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 400))
        }
    }

    @Test func theShadowFallsRightAndDownInsideAHalo() throws {
        let lifted = LiftedArt(halfBlack, mirrored: false, columns: 1, rows: 1)
        let margin = lifted.margin
        #expect(lifted.artSize == CGSize(width: 400, height: 400))
        #expect(margin >= 36 && margin <= 46)
        #expect(lifted.image.size == CGSize(width: 400 + margin * 2, height: 400 + margin * 2))
        // The art itself.
        #expect(try pixel(of: lifted, x: margin + 100, y: margin + 200) == (0, 255))
        // The shadow, just right of the black half and just below it.
        let right = try pixel(of: lifted, x: margin + 204, y: margin + 200)
        #expect(right.alpha > 240 && right.brightness > 60 && right.brightness < 170)
        let below = try pixel(of: lifted, x: margin + 100, y: margin + 404)
        #expect(below.alpha > 240 && below.brightness > 60 && below.brightness < 170)
        // The halo: past the shadow, and on the sides with no shadow.
        let past = try pixel(of: lifted, x: margin + 220, y: margin + 200)
        #expect(past.alpha > 120 && past.brightness > 215)
        let left = try pixel(of: lifted, x: margin - 5, y: margin + 200)
        #expect(left.alpha > 150 && left.brightness > 250)
        let above = try pixel(of: lifted, x: margin + 100, y: margin - 5)
        #expect(above.alpha > 150 && above.brightness > 250)
        // Clear beyond the halo.
        #expect(try pixel(of: lifted, x: margin + 300, y: margin + 200).alpha == 0)
    }

    /// The shadow's edge fades a little; the halo's fades over more.
    @Test func theHaloIsSofterThanTheShadow() throws {
        let lifted = LiftedArt(halfBlack, mirrored: false, columns: 1, rows: 1)
        let margin = lifted.margin
        // Leftwards from the art, where there is only halo: how many
        // pixels are neither solid nor clear.
        let fade = try (1...Int(margin)).count { step in
            let alpha = try pixel(of: lifted, x: margin - CGFloat(step), y: margin + 200).alpha
            return alpha > 12 && alpha < 243
        }
        #expect(fade >= 8)
        #expect(EntityLift.haloSoftness > EntityLift.shadowSoftness)
        #expect(EntityLift.shadowSoftness > 0)
    }

    @Test func mirroredArtKeepsItsShadowOnTheRight() throws {
        let lifted = LiftedArt(halfBlack, mirrored: true, columns: 1, rows: 1)
        let margin = lifted.margin
        // The black half is now on the right.
        #expect(try pixel(of: lifted, x: margin + 300, y: margin + 200) == (0, 255))
        #expect(try pixel(of: lifted, x: margin + 100, y: margin + 200).alpha == 0)
        let right = try pixel(of: lifted, x: margin + 404, y: margin + 200)
        #expect(right.alpha > 240 && right.brightness > 60 && right.brightness < 170)
        let left = try pixel(of: lifted, x: margin + 195, y: margin + 200)
        #expect(left.alpha > 150 && left.brightness > 250)
    }

    /// On a dark board the colours swap: a light shadow in a black halo.
    @Test func invertedArtHasAWhiteShadowInABlackHalo() throws {
        let lifted = LiftedArt(halfBlack, mirrored: false, columns: 1, rows: 1, inverted: true)
        let margin = lifted.margin
        #expect(try pixel(of: lifted, x: margin + 100, y: margin + 200) == (0, 255))
        let shadow = try pixel(of: lifted, x: margin + 204, y: margin + 200)
        #expect(shadow.alpha > 240 && shadow.brightness > 90 && shadow.brightness < 200)
        let halo = try pixel(of: lifted, x: margin - 5, y: margin + 200)
        #expect(halo.alpha > 150 && halo.brightness < 5)
        // The same shape as the light version.
        let light = LiftedArt(halfBlack, mirrored: false, columns: 1, rows: 1)
        #expect(lifted.margin == light.margin)
        #expect(try pixel(of: light, x: margin - 5, y: margin + 200).alpha == halo.alpha)
    }

    /// A cell is as wide as the art is when the art fills a wide frame's
    /// width, so the shadow is half the size on a two-cell-wide entity.
    @Test func theLiftIsSizedByTheCellNotTheArt() {
        let single = LiftedArt(halfBlack, mirrored: false, columns: 1, rows: 1)
        let double = LiftedArt(halfBlack, mirrored: false, columns: 2, rows: 2)
        #expect(double.margin < single.margin)
        #expect(double.margin >= 18 && double.margin <= 24)
    }
}
