import SwiftData
import SwiftUI

/// The saved sheets as a grid of thumbnails.
struct SheetListView: View {
    @Query private var sheets: [Sheet]
    @Query private var library: [Entity]
    @Environment(\.modelContext) private var context
    @AppStorage("sheetSort") private var sort: SheetSort = .recent
    @State private var path: [Sheet] = []
    @State private var renaming: Sheet?
    @State private var newName = ""
    @State private var deleting: Sheet?
    @State private var exported: ExportedFiles?
    @State private var exportError: String?

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 240), spacing: 14)]

    var body: some View {
        let entities = Dictionary(library.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        let traits = entities.mapValues(\.traits)
        NavigationStack(path: $path) {
            Group {
                if sheets.isEmpty {
                    ContentUnavailableView {
                        Label("No Sheets Yet", systemImage: AppTab.sheets.systemImage)
                    } description: {
                        Text("Sheets are 4×4 layouts of humans and demons.")
                    } actions: {
                        Button("New Sheet") { add() }
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(sort.sorted(sheets)) { sheet in
                                NavigationLink(value: sheet) {
                                    SheetCard(sheet: sheet, entities: entities, traits: traits)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Rename", systemImage: "pencil") {
                                        newName = sheet.displayName
                                        renaming = sheet
                                    }
                                    Button("Duplicate", systemImage: "plus.square.on.square") {
                                        context.insert(sheet.copy())
                                    }
                                    Button("Share Image and Data", systemImage: "square.and.arrow.up") {
                                        do {
                                            exported = ExportedFiles(urls: [
                                                try Exporter.imageFile(for: sheet, library: library),
                                                try Exporter.dataFile(for: sheet, library: library),
                                            ])
                                        } catch {
                                            exportError = error.localizedDescription
                                        }
                                    }
                                    Button("Delete", systemImage: "trash", role: .destructive) {
                                        deleting = sheet
                                    }
                                }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.bottom)
                    }
                }
            }
            .navigationTitle("Sheets")
            .navigationDestination(for: Sheet.self) { sheet in
                SheetEditorView(sheet: sheet)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    SyncStatusButton()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Sort", systemImage: "arrow.up.arrow.down") {
                        Picker("Sort", selection: $sort) {
                            ForEach(SheetSort.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    .disabled(sheets.count < 2)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New Sheet", systemImage: "plus") { add() }
                }
            }
            .exportSharing(files: $exported, error: $exportError)
            .alert("Rename Sheet", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $newName)
                Button("Cancel", role: .cancel) {}
                Button("Rename") { renaming?.name = newName }
            }
            .confirmationDialog(
                "Delete \(deleting?.displayName ?? "sheet")?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let deleting { context.delete(deleting) }
                    deleting = nil
                }
            } message: {
                Text("This cannot be undone.")
            }
        }
    }

    private func add() {
        let sheet = Sheet(name: "Sheet \(sheets.count + 1)")
        context.insert(sheet)
        path = [sheet]
    }
}

private struct SheetCard: View {
    let sheet: Sheet
    let entities: [UUID: Entity]
    let traits: [UUID: EntityTraits]

    var body: some View {
        let layout = sheet.layout
        let analysis = SheetAnalysis(layout, entities: traits)
        VStack(alignment: .leading, spacing: 6) {
            // Every card gets a square, whatever the board's shape.
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { SheetCanvas(layout: layout, entities: entities, showsLabels: false, artPixels: 160) }
            Text(sheet.displayName)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            HStack(spacing: 4) {
                if analysis.isValid {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .accessibilityLabel("Follows every rule")
                } else {
                    Label("\(analysis.issues.count)", systemImage: "exclamationmark.triangle.fill")
                        .symbolRenderingMode(.multicolor)
                        .accessibilityLabel("\(analysis.issues.count) warnings")
                }
                Text("· \(analysis.strength(of: .human)) v \(analysis.strength(of: .demon))")
                if layout.rooms.roomCount == 2 {
                    Text("· 2 rooms")
                }
                if layout.board != .compact {
                    Text("· \(layout.board.rawValue)")
                }
                Spacer(minLength: 0)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .padding(10)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
        .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}
