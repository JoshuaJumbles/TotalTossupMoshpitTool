import Foundation

/// The files this app exports. They are plain JSON meant to be read by
/// other tools, so the shapes here are a contract: add fields freely, but
/// raise `version` before changing or removing one.
enum ExportFormat {
    static let sheet = "total-tossup-moshpit.sheet"
    static let library = "total-tossup-moshpit.library"
    static let version = 1

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// A name safe to use as a file name on any system.
    static func fileName(_ name: String, fallback: String) -> String {
        let illegal = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters).union(.newlines)
        let cleaned = name.components(separatedBy: illegal).joined(separator: " ")
            .split(separator: " ").joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return cleaned.isEmpty ? fallback : String(cleaned.prefix(80))
    }
}

/// An entity as written to an export.
struct EntityRecord: Codable, Equatable {
    var id: UUID
    var name: String
    var team: Team
    var strength: Int
    /// The cells covered, as offsets up and to the right of the anchor cell.
    var footprint: Footprint

    /// Paths inside a library bundle. Left out of sheet exports, which
    /// carry no art.
    var art: ArtPaths?
    var damage: String?

    struct ArtPaths: Codable, Equatable {
        var left: String?
        var right: String?
    }

    init(_ entity: Entity) {
        id = entity.uuid
        name = entity.displayName
        team = entity.team
        strength = entity.strength
        footprint = entity.footprint
    }
}

/// One sheet: where everything is, which room each cell is in, and enough
/// about each entity used to play the sheet without the library.
struct SheetDocument: Codable, Equatable {
    var format = ExportFormat.sheet
    var version = ExportFormat.version
    var id: UUID
    var name: String
    var grid = Grid()
    var roomCount: Int
    /// The room, 0 or 1, of every cell, keyed by its four coin flips.
    var rooms: [String: Int]
    var placements: [PlacementRecord]
    /// The entities placed on this sheet, each listed once.
    var entities: [EntityRecord]
    var totals: Totals

    struct Grid: Codable, Equatable {
        var rows = GridCell.gridSize
        var columns = GridCell.gridSize
        /// Row 0 is the bottom row and column 0 the left column. A cell's
        /// flips are two bits for its row followed by two for its column.
        var origin = "bottom-left"
    }

    struct CellRecord: Codable, Equatable {
        var row: Int
        var column: Int
        var flips: String

        init(_ cell: GridCell) {
            row = cell.row
            column = cell.column
            flips = cell.flipLabel
        }
    }

    struct PlacementRecord: Codable, Equatable {
        var id: UUID
        var entity: UUID
        /// The bottom-left corner of the entity's footprint.
        var anchor: CellRecord
        var facing: Facing
        /// Every cell covered, by coin flips.
        var cells: [String]
    }

    struct Totals: Codable, Equatable {
        var human: Int
        var demon: Int
        /// Total strength in room 0 and room 1; one entry for a one-room sheet.
        var rooms: [Int]
    }

    @MainActor
    init(sheet: Sheet, library: [Entity]) {
        let layout = sheet.layout
        let byID = Dictionary(library.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        let traits = byID.mapValues(\.traits)
        let analysis = SheetAnalysis(layout, entities: traits)

        id = sheet.uuid
        name = sheet.displayName
        roomCount = layout.rooms.roomCount
        rooms = Dictionary(uniqueKeysWithValues: GridCell.all.map { ($0.flipLabel, layout.rooms[$0]) })
        placements = layout.placements.map { placement in
            PlacementRecord(
                id: placement.id,
                entity: placement.entityID,
                anchor: CellRecord(placement.anchor),
                facing: placement.facing,
                cells: layout.cells(of: placement, entities: traits).filter(\.isOnGrid).sorted().map(\.flipLabel)
            )
        }
        var seen: Set<UUID> = []
        entities = layout.placements
            .compactMap { byID[$0.entityID] }
            .filter { seen.insert($0.uuid).inserted }
            .map(EntityRecord.init)
        totals = Totals(
            human: analysis.strength(of: .human),
            demon: analysis.strength(of: .demon),
            rooms: (0..<layout.rooms.roomCount).map { analysis.strength(inRoom: $0) }
        )
    }
}

/// The manifest of a library bundle. Art and damage markings sit beside it
/// as files, at the paths each entity gives.
struct LibraryDocument: Codable, Equatable {
    var format = ExportFormat.library
    var version = ExportFormat.version
    var exportedAt: Date
    var entities: [EntityRecord]
}
