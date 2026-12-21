import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Writes exports to temporary files ready to hand to the share sheet.
@MainActor
enum Exporter {
    enum Failure: Error, LocalizedError {
        case couldNotRender
        case couldNotArchive

        var errorDescription: String? {
            switch self {
            case .couldNotRender: "The sheet could not be drawn."
            case .couldNotArchive: "The library could not be packed into a zip file."
            }
        }
    }

    // MARK: Sheets

    /// The sheet drawn as the editor shows it, in light colours on white.
    /// `side` is the width of the 4×4 grid; a board with a buffer makes a
    /// larger image, so the grid is the same size in every export.
    static func image(of layout: SheetLayout, library: [Entity], side: CGFloat = 2048) -> UIImage? {
        let entities = Dictionary(library.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        let size = BoardMetrics(board: layout.board, cell: side / CGFloat(GridCell.gridSize)).size
        let content = SheetCanvas(layout: layout, entities: entities, artPixels: Int(side / 2))
            .frame(width: size.width, height: size.height)
            .background(Color.white)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        renderer.isOpaque = true
        return renderer.uiImage
    }

    static func imageFile(for sheet: Sheet, library: [Entity]) throws -> URL {
        guard let data = image(of: sheet.layout, library: library)?.pngData() else { throw Failure.couldNotRender }
        let url = try folder().appending(path: ExportFormat.fileName(sheet.displayName, fallback: "Sheet") + ".png")
        try data.write(to: url)
        return url
    }

    static func dataFile(for sheet: Sheet, library: [Entity]) throws -> URL {
        let document = SheetDocument(sheet: sheet, library: library)
        let url = try folder().appending(path: ExportFormat.fileName(sheet.displayName, fallback: "Sheet") + ".json")
        try ExportFormat.encoder().encode(document).write(to: url)
        return url
    }

    // MARK: Library

    /// Writes the library as a folder holding `library.json`, an `art`
    /// folder and a `damage` folder, and returns the folder.
    static func libraryFolder(_ library: [Entity], named name: String = "Moshpit Entities", date: Date = .now) throws -> URL {
        let root = try folder().appending(path: name)
        let files = FileManager.default
        try files.createDirectory(at: root.appending(path: "art"), withIntermediateDirectories: true)
        try files.createDirectory(at: root.appending(path: "damage"), withIntermediateDirectories: true)

        let records = try library.map { entity in
            var record = EntityRecord(entity)
            var art = EntityRecord.ArtPaths()
            if let data = entity.leftArt {
                art.left = "art/\(entity.uuid.uuidString)-left.\(fileExtension(for: data))"
                try data.write(to: root.appending(path: art.left!))
            }
            if let data = entity.rightArt {
                art.right = "art/\(entity.uuid.uuidString)-right.\(fileExtension(for: data))"
                try data.write(to: root.appending(path: art.right!))
            }
            record.art = art
            if let data = entity.damageSVG {
                record.damage = "damage/\(entity.uuid.uuidString).svg"
                try data.write(to: root.appending(path: record.damage!))
            }
            return record
        }
        let document = LibraryDocument(exportedAt: date, entities: records)
        try ExportFormat.encoder().encode(document).write(to: root.appending(path: "library.json"))
        return root
    }

    /// The library folder packed into one zip file.
    static func libraryArchive(_ library: [Entity]) throws -> URL {
        let source = try libraryFolder(library)
        let destination = source.deletingLastPathComponent().appending(path: source.lastPathComponent + ".zip")
        // Reading a folder "for uploading" has the system hand back a zip of it.
        var coordinationError: NSError?
        var moveError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: .forUploading, error: &coordinationError) { zipped in
            do {
                try FileManager.default.moveItem(at: zipped, to: destination)
            } catch {
                moveError = error
            }
        }
        guard coordinationError == nil, moveError == nil else { throw Failure.couldNotArchive }
        return destination
    }

    // MARK: Files

    /// A fresh folder for one export, so files keep their plain names.
    private static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "Exports")
            .appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// The extension matching the image data, or `png` if it cannot be told.
    static func fileExtension(for imageData: Data) -> String {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let identifier = CGImageSourceGetType(source) as String?,
              let type = UTType(identifier),
              let ext = type.preferredFilenameExtension
        else { return "png" }
        return ext
    }
}

/// The system share sheet for exported files.
struct ShareSheet: UIViewControllerRepresentable {
    let urls: [URL]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: urls, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Files waiting to be shared; identifiable so a sheet can present them.
struct ExportedFiles: Identifiable {
    let id = UUID()
    let urls: [URL]
}

extension View {
    /// Presents the share sheet for exported files, and an alert if the
    /// export failed.
    func exportSharing(files: Binding<ExportedFiles?>, error: Binding<String?>) -> some View {
        self
            .sheet(item: files) { exported in
                ShareSheet(urls: exported.urls)
                    .presentationDetents([.medium, .large])
            }
            .alert("Export Failed", isPresented: Binding(get: { error.wrappedValue != nil }, set: { if !$0 { error.wrappedValue = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error.wrappedValue ?? "")
            }
    }
}
