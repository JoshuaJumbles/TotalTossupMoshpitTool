import SwiftData
import SwiftUI

/// The saved sheets, most recently changed first.
struct SheetListView: View {
    @Query(sort: \Sheet.modifiedAt, order: .reverse) private var sheets: [Sheet]
    @Environment(\.modelContext) private var context
    @State private var path: [Sheet] = []

    var body: some View {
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
                    List {
                        ForEach(sheets) { sheet in
                            NavigationLink(value: sheet) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(sheet.displayName)
                                    Text("\(sheet.layout.placements.count) placed · \(sheet.modifiedAt.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { context.delete(sheets[index]) }
                        }
                    }
                }
            }
            .navigationTitle("Sheets")
            .navigationDestination(for: Sheet.self) { sheet in
                SheetEditorView(sheet: sheet)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("New Sheet", systemImage: "plus") { add() }
                }
            }
        }
    }

    private func add() {
        let sheet = Sheet(name: "Sheet \(sheets.count + 1)")
        context.insert(sheet)
        path = [sheet]
    }
}
