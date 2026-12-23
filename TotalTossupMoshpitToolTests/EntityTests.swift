import Foundation
import SwiftData
import Testing
import UIKit
@testable import TotalTossupMoshpitTool

@MainActor
struct EntityTests {
    private func png() -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).pngData { _ in }
    }

    @Test func aNewEntityCoversOneCell() {
        let entity = Entity(team: .demon, strength: 4)
        #expect(entity.footprint == .single)
        #expect(entity.displayName == "Demon 4")
        #expect(entity.art(facing: .left) == nil)
    }

    @Test func aNameReplacesTheDescription() {
        let entity = Entity(name: "  ", team: .human, strength: 3)
        #expect(entity.displayName == "Human 3")
        entity.name = "Hammerer"
        #expect(entity.displayName == "Hammerer")
    }

    @Test func traitsCarryWhatTheRulesNeed() {
        let entity = Entity(team: .human, strength: 7, footprint: .largeSquare)
        #expect(entity.traits == EntityTraits(id: entity.uuid, team: .human, strength: 7, footprint: .largeSquare))
    }

    @Test func aMissingFacingMirrorsTheOther() {
        let entity = Entity(team: .human)
        let right = Data([1]), left = Data([2])
        entity.setArt(right, facing: .right)
        #expect(entity.art(facing: .right) == .init(data: right, isMirrored: false))
        #expect(entity.art(facing: .left) == .init(data: right, isMirrored: true))
        entity.setArt(left, facing: .left)
        #expect(entity.art(facing: .left) == .init(data: left, isMirrored: false))
    }

    @Test func changingArtMovesItsTimestamp() {
        let entity = Entity(team: .human)
        let before = entity.artChangedAt
        entity.setArt(png(), facing: .left)
        #expect(entity.artChangedAt > before)
    }

    @Test func entitiesSurviveASaveAndFetch() throws {
        let container = try ModelContainer(for: Entity.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let entity = Entity(name: "Behemoth", team: .demon, strength: 6, footprint: .largeSquare)
        entity.setArt(png(), facing: .right)
        entity.damageSVG = Data("<svg/>".utf8)
        container.mainContext.insert(entity)
        try container.mainContext.save()

        let fetched = try #require(try ModelContext(container).fetch(FetchDescriptor<Entity>()).first)
        #expect(fetched.uuid == entity.uuid)
        #expect(fetched.team == .demon)
        #expect(fetched.footprint == .largeSquare)
        #expect(fetched.rightArt == entity.rightArt)
        #expect(fetched.damageSVG == Data("<svg/>".utf8))
    }

    @Test func artMustDecodeAsAnImage() throws {
        #expect(try EntityImport.art(from: png()) == png())
        #expect(throws: EntityImport.Failure.notAnImage) { try EntityImport.art(from: Data("hello".utf8)) }
        #expect(throws: EntityImport.Failure.notAnImage) { try EntityImport.art(from: Data()) }
    }

    @Test func damageMustBeAnSVG() throws {
        let svg = Data("<?xml version=\"1.0\"?><SVG viewBox=\"0 0 1 1\"></SVG>".utf8)
        #expect(try EntityImport.damageSVG(from: svg) == svg)
        #expect(throws: EntityImport.Failure.notAnSVG) { try EntityImport.damageSVG(from: png()) }
        #expect(throws: EntityImport.Failure.notAnSVG) { try EntityImport.damageSVG(from: Data("<html></html>".utf8)) }
    }

    @Test func footprintSummaries() {
        #expect(Footprint.single.summary == "1×1")
        #expect(Footprint.largeSquare.summary == "2×2")
        #expect(Footprint.rectangle(rows: 1, columns: 2).summary == "2×1")
        #expect(Footprint([.init(rows: 0, columns: 0), .init(rows: 1, columns: 0), .init(rows: 1, columns: 1)]).summary == "3 cells")
    }

    @Test func sampleArtIsUsable() throws {
        let entities = SampleEntities.make()
        #expect(entities.count == 7)
        for entity in entities {
            _ = try EntityImport.art(from: try #require(entity.rightArt))
        }
        _ = try EntityImport.damageSVG(from: Data(SampleEntities.damageSVG.utf8))
    }

    @Test func artIsDownsized() throws {
        let image = try #require(ArtCache.downsample(SampleEntities.art(team: .human, facing: .left), maxPixels: 100))
        #expect(max(image.size.width, image.size.height) == 100)
    }
}

struct PlaceholderShapeTests {
    let rect = CGRect(x: 0, y: 0, width: 200, height: 200)
    /// Two cells along the bottom and one above the right-hand one.
    let bend = Footprint([.init(rows: 0, columns: 0), .init(rows: 0, columns: 1), .init(rows: 1, columns: 1)])

    @Test func theOutlineFollowsTheCellsCovered() {
        let outline = bend.outline(in: rect)
        #expect(outline.boundingRect == rect)
        #expect(outline.contains(CGPoint(x: 50, y: 150)))
        #expect(outline.contains(CGPoint(x: 150, y: 150)))
        #expect(outline.contains(CGPoint(x: 150, y: 50)))
        // The top-left cell is not part of the shape.
        #expect(!outline.contains(CGPoint(x: 50, y: 50)))
        // Neighbouring cells are joined, not drawn as separate boxes.
        #expect(outline.cgPath.componentsSeparated().count == 1)
        #expect(Footprint.single.outline(in: rect).boundingRect == rect)
    }

    @Test func theBadgeSitsOnTheAnchorCell() {
        #expect(bend.badgeOffset == .init(rows: 0, columns: 0))
        #expect(bend.frame(of: bend.badgeOffset, in: rect) == CGRect(x: 0, y: 100, width: 100, height: 100))
        #expect(Footprint.largeSquare.badgeOffset == .init(rows: 0, columns: 0))

        // A shape missing its anchor corner uses its lowest, leftmost cell.
        let hook = Footprint([.init(rows: 0, columns: 1), .init(rows: 1, columns: 0), .init(rows: 1, columns: 1)])
        #expect(hook.badgeOffset == .init(rows: 0, columns: 1))
        #expect(hook.frame(of: hook.badgeOffset, in: rect) == CGRect(x: 100, y: 100, width: 100, height: 100))
    }

    @Test func aShapeIsCentredInAWiderSpace() {
        let tall = Footprint.rectangle(rows: 2, columns: 1)
        #expect(tall.frame(of: .init(rows: 0, columns: 0), in: rect) == CGRect(x: 50, y: 100, width: 100, height: 100))
        // Joining the cells can leave the bounds a hair off whole numbers.
        let bounds = tall.outline(in: rect).boundingRect
        let expected = CGRect(x: 50, y: 0, width: 100, height: 200)
        #expect(abs(bounds.minX - expected.minX) < 0.01 && abs(bounds.minY - expected.minY) < 0.01, "\(bounds)")
        #expect(abs(bounds.maxX - expected.maxX) < 0.01 && abs(bounds.maxY - expected.maxY) < 0.01, "\(bounds)")
    }
}

@MainActor
struct NumberMarkerTests {
    @Test func anEntityHasNoNumberUntilOneIsPlaced() {
        let entity = Entity(team: .human, strength: 3)
        #expect(entity.numberMarker == nil)
        #expect(entity.numberPoint(facing: .right) == nil)
        entity.numberMarker = NumberMarker()
        #expect(entity.numberPoint(facing: .right) == .init(x: 0.5, y: 0.5))
        entity.numberMarker = nil
        #expect(entity.numberMarkerData.isEmpty)
    }

    @Test func theNumberMirrorsWithMirroredArt() {
        let entity = Entity(team: .human)
        entity.setArt(Data([1]), facing: .right)
        entity.numberMarker = NumberMarker(point: .init(x: 0.3, y: 0.6))
        #expect(entity.numberPoint(facing: .right) == .init(x: 0.3, y: 0.6))
        #expect(entity.numberPoint(facing: .left) == .init(x: 0.7, y: 0.6))
    }

    @Test func movingItInOneFacingMovesTheOtherWhenMirrored() {
        let entity = Entity(team: .demon)
        entity.setArt(Data([1]), facing: .left)
        entity.numberMarker = NumberMarker()
        // Quarters, which mirror without rounding.
        entity.moveNumber(to: .init(x: 0.25, y: 0.4), facing: .left)
        #expect(entity.numberPoint(facing: .left) == .init(x: 0.25, y: 0.4))
        #expect(entity.numberPoint(facing: .right) == .init(x: 0.75, y: 0.4))
    }

    @Test func separateDrawingsKeepASpotEach() {
        let entity = Entity(team: .demon)
        entity.setArt(Data([1]), facing: .left)
        entity.setArt(Data([2]), facing: .right)
        entity.numberMarker = NumberMarker(point: .init(x: 0.3, y: 0.5))
        // Until the left one is placed, it starts from the mirrored spot.
        #expect(entity.numberPoint(facing: .left) == .init(x: 0.7, y: 0.5))
        entity.moveNumber(to: .init(x: 0.6, y: 0.2), facing: .left)
        #expect(entity.numberPoint(facing: .left) == .init(x: 0.6, y: 0.2))
        #expect(entity.numberPoint(facing: .right) == .init(x: 0.3, y: 0.5))
        // Dropping one drawing goes back to mirroring the right-facing spot.
        entity.setArt(nil, facing: .left)
        #expect(entity.numberPoint(facing: .left) == .init(x: 0.7, y: 0.5))
    }

    @Test func aSpotStaysOnTheArt() {
        #expect(NumberMarker.Point(x: 1.4, y: -0.2) == .init(x: 1, y: 0))
    }

    @Test func sizeIsAShareOfOneCell() {
        #expect(NumberMarker(scale: 2).size == NumberMarker.standardSize * 2)
    }

    @Test func theExportCarriesTheNumber() throws {
        let entity = Entity(team: .human, strength: 5, footprint: .largeSquare)
        #expect(EntityRecord(entity).number == nil)
        entity.setArt(Data([1]), facing: .right)
        entity.numberMarker = NumberMarker(point: .init(x: 0.25, y: 0.5), leftPoint: .init(x: 0.1, y: 0.1), scale: 1.5)
        // A left spot only counts when the left facing has its own drawing.
        var number = try #require(EntityRecord(entity).number)
        #expect(number == .init(x: 0.25, y: 0.5, left: nil, size: NumberMarker.standardSize * 1.5))
        entity.setArt(Data([2]), facing: .left)
        number = try #require(EntityRecord(entity).number)
        #expect(number.left == .init(x: 0.1, y: 0.1))
    }

    @Test func sampleEntitiesCarryTheirNumbers() {
        #expect(SampleEntities.make().allSatisfy { $0.numberMarker != nil })
    }
}
