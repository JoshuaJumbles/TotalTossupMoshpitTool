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
