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
        let image = try #require(ArtCache.downsample(SampleEntities.art(team: .human, strength: 1, facing: .left), maxPixels: 100))
        #expect(max(image.size.width, image.size.height) == 100)
    }
}
