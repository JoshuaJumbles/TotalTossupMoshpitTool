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
struct StrengthDigitTests {
    @Test func everyDigitHasADrawing() throws {
        var sizes: Set<CGSize> = []
        for digit in 0...9 {
            let image = try #require(UIImage(named: StrengthDigits.name(for: digit)), "no drawing for \(digit)")
            sizes.insert(image.size)
        }
        // One canvas size, so digits swap without moving or resizing.
        #expect(sizes.count == 1)
        for strength in Entity.strengthRange {
            #expect(StrengthDigits.names(for: strength) == [StrengthDigits.name(for: strength)])
        }
    }

    @Test func aLongerNumberIsSpelledDigitByDigit() {
        #expect(StrengthDigits.names(for: 12) == ["Digits/1", "Digits/2"])
        #expect(StrengthDigits.names(for: -3) == ["Digits/0"])
    }
}
