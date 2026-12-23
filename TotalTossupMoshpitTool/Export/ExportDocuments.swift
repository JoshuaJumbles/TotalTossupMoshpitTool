import Foundation

/// The files this app exports. They are plain JSON meant to be read by
/// other tools, so the shapes here are a contract: add fields freely, but
/// raise `version` before changing or removing one.
enum ExportFormat {
    static let sheet = "total-tossup-moshpit.sheet"
    static let library = "total-tossup-moshpit.library"
    static let sheetVersion = 2
    static let libraryVersion = 1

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
    /// The cells covered when facing right, as offsets up and to the right
    /// of the anchor cell. Facing left, the shape is mirrored inside its
    /// bounding box, so the anchor stays where it is.
    var footprint: Footprint

    /// Where the strength number is drawn on the art. Left out when the
    /// number is not drawn, as with art that has it drawn in already.
    var number: NumberRecord?

    /// Paths inside a library bundle. Left out of sheet exports, which
    /// carry no art.
    var art: ArtPaths?
    var damage: String?

    struct ArtPaths: Codable, Equatable {
        var left: String?
        var right: String?
    }

    struct NumberRecord: Codable, Equatable {
        /// The centre of the number when the entity faces right, as
        /// fractions of the footprint's bounding box: `x` from its left
        /// edge, `y` from its top.
        var x: Double
        var y: Double
        /// The centre when it faces left. Left out when that is the same
        /// spot mirrored, `1 - x`.
        var left: Spot?
        /// The height of the number's type as a fraction of one grid
        /// cell's side.
        var size: Double

        struct Spot: Codable, Equatable {
            var x: Double
            var y: Double
        }
    }

    init(_ entity: Entity) {
        if let marker = entity.numberMarker {
            let left = entity.hasSeparateDrawings ? marker.leftPoint : nil
            number = NumberRecord(
                x: marker.point.x,
                y: marker.point.y,
                left: left.map { .init(x: $0.x, y: $0.y) },
                size: marker.size
            )
        }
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
    var version = ExportFormat.sheetVersion
    var id: UUID
    var name: String
    /// `compact`, `tall` or `square`: how much buffer surrounds the grid.
    var layout: BoardShape
    var grid: Grid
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
        /// Rows of buffer above the grid and again below it, and columns of
        /// buffer left of it and again right. Buffer cells have a row or
        /// column of -1 or 4 and no flips.
        var bufferRows: Int
        var bufferColumns: Int
    }

    struct CellRecord: Codable, Equatable {
        var row: Int
        var column: Int
        /// Left out for a cell in the buffer, which no flips land on.
        var flips: String?

        init(_ cell: GridCell) {
            row = cell.row
            column = cell.column
            flips = cell.isOnGrid ? cell.flipLabel : nil
        }
    }

    struct PlacementRecord: Codable, Equatable {
        var id: UUID
        var entity: UUID
        /// The bottom-left corner of the entity's footprint, which may be
        /// in the buffer.
        var anchor: CellRecord
        var facing: Facing
        /// Every grid cell covered, by coin flips.
        var cells: [String]
        /// How many of the entity's squares hang off the grid.
        var squaresOffGrid: Int
    }

    struct Totals: Codable, Equatable {
        var strength: Strength
        var health: Health

        /// Counted once per grid cell covered.
        struct Strength: Codable, Equatable {
            var human: Int
            var demon: Int
            /// Room 0 then room 1; one entry for a one-room sheet.
            var rooms: [Int]
        }

        /// Counted for every square of an entity, on the grid or off it.
        struct Health: Codable, Equatable {
            var perSquare = SheetAnalysis.healthPerSquare
            var human: Int
            var demon: Int
        }
    }

    @MainActor
    init(sheet: Sheet, library: [Entity]) {
        let layout = sheet.layout
        let byID = Dictionary(library.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        let traits = byID.mapValues(\.traits)
        let analysis = SheetAnalysis(layout, entities: traits)

        id = sheet.uuid
        name = sheet.displayName
        self.layout = layout.board
        grid = Grid(bufferRows: layout.board.bufferRows, bufferColumns: layout.board.bufferColumns)
        roomCount = layout.rooms.roomCount
        rooms = Dictionary(uniqueKeysWithValues: GridCell.all.map { ($0.flipLabel, layout.rooms[$0]) })
        placements = layout.placements.map { placement in
            let covered = layout.cells(of: placement, entities: traits)
            let onGrid = covered.filter(\.isOnGrid)
            return PlacementRecord(
                id: placement.id,
                entity: placement.entityID,
                anchor: CellRecord(placement.anchor),
                facing: placement.facing,
                cells: onGrid.sorted().map(\.flipLabel),
                squaresOffGrid: covered.count - onGrid.count
            )
        }
        var seen: Set<UUID> = []
        entities = layout.placements
            .compactMap { byID[$0.entityID] }
            .filter { seen.insert($0.uuid).inserted }
            .map(EntityRecord.init)
        totals = Totals(
            strength: .init(
                human: analysis.strength(of: .human),
                demon: analysis.strength(of: .demon),
                rooms: (0..<layout.rooms.roomCount).map { analysis.strength(inRoom: $0) }
            ),
            health: .init(human: analysis.health(of: .human), demon: analysis.health(of: .demon))
        )
    }
}

/// The manifest of a library bundle. Art and damage markings sit beside it
/// as files, at the paths each entity gives.
struct LibraryDocument: Codable, Equatable {
    var format = ExportFormat.library
    var version = ExportFormat.libraryVersion
    var exportedAt: Date
    var entities: [EntityRecord]
}
