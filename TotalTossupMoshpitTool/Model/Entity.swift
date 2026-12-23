import Foundation
import SwiftData

/// A human or demon in the library. Every attribute has a default and the
/// large blobs are stored outside the database, so the model can sync
/// through CloudKit later without a migration.
@Model
final class Entity {
    /// Identifies the entity in placements and exports. Unlike the
    /// persistent model id, it is the same on every device.
    var uuid: UUID = UUID()
    var name: String = ""
    var team: Team = Team.human
    var strength: Int = 1
    /// The footprint when facing right, as JSON; use `footprint`.
    var footprintData: Data = Data()
    /// One drawing is enough: the other facing shows it mirrored. Art with
    /// the strength number drawn into it needs a drawing for each facing.
    @Attribute(.externalStorage) var leftArt: Data?
    @Attribute(.externalStorage) var rightArt: Data?
    /// An SVG drawn over the right-facing art to mark damage, mirrored with
    /// the shape when the entity faces left.
    @Attribute(.externalStorage) var damageSVG: Data?
    /// Where the strength number is drawn on the art, as JSON; use
    /// `numberMarker`. Empty when the number is not drawn.
    var numberMarkerData: Data = Data()
    var createdAt: Date = Date.now
    /// Changes whenever the art or damage markings do, so cached images can
    /// be told apart and synced changes noticed without reading the files.
    var artChangedAt: Date = Date.now

    static let strengthRange = 1...9

    init(name: String = "", team: Team, strength: Int = 1, footprint: Footprint = .single) {
        self.name = name
        self.team = team
        self.strength = strength
        self.footprint = footprint
    }

    var footprint: Footprint {
        get { (try? JSONDecoder().decode(Footprint.self, from: footprintData)) ?? .single }
        set { footprintData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    /// Where the strength number is drawn on the art, or nil to leave the
    /// art as it is.
    var numberMarker: NumberMarker? {
        get { try? JSONDecoder().decode(NumberMarker.self, from: numberMarkerData) }
        set { numberMarkerData = newValue.flatMap { try? JSONEncoder().encode($0) } ?? Data() }
    }

    /// Whether each facing has its own drawing, so neither is a mirror image.
    var hasSeparateDrawings: Bool { leftArt != nil && rightArt != nil }

    /// Where the number sits on the art for a facing.
    func numberPoint(facing: Facing) -> NumberMarker.Point? {
        numberMarker?.point(facing: facing, separateDrawings: hasSeparateDrawings)
    }

    /// Moves the number as it appears in one facing.
    func moveNumber(to point: NumberMarker.Point, facing: Facing) {
        guard var marker = numberMarker else { return }
        marker.move(to: point, facing: facing, separateDrawings: hasSeparateDrawings)
        numberMarker = marker
    }

    /// The name, or a description such as "Demon 4" when it has none.
    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "\(team.title) \(strength)" : trimmed
    }

    var traits: EntityTraits {
        EntityTraits(id: uuid, team: team, strength: strength, footprint: footprint)
    }

    // MARK: Art

    struct Art: Equatable {
        var data: Data
        /// True when this is the other facing's drawing and should be flipped.
        var isMirrored: Bool
    }

    /// The drawing for a facing. If only the other facing has one, that is
    /// returned to be shown mirrored.
    func art(facing: Facing) -> Art? {
        let own = facing == .left ? leftArt : rightArt
        let other = facing == .left ? rightArt : leftArt
        if let own { return Art(data: own, isMirrored: false) }
        if let other { return Art(data: other, isMirrored: true) }
        return nil
    }

    func setDamageSVG(_ data: Data?) {
        damageSVG = data
        artChangedAt = .now
    }

    func setArt(_ data: Data?, facing: Facing) {
        switch facing {
        case .left: leftArt = data
        case .right: rightArt = data
        }
        artChangedAt = .now
    }
}

extension Team {
    var title: String {
        switch self {
        case .human: "Human"
        case .demon: "Demon"
        }
    }

    var pluralTitle: String { title + "s" }
}

extension Footprint {
    /// "1×1", "2×2", or the cell count for shapes that are not rectangles.
    var summary: String {
        cellCount == rows * columns ? "\(columns)×\(rows)" : "\(cellCount) cells"
    }
}
