import SwiftData
import SwiftUI

/// Owns the model context the screens read from, and replaces it when iCloud
/// brings in changes the current one has not picked up.
///
/// SwiftData saves imported changes to the store, but a context that already
/// holds those objects can keep showing their old values until relaunch. So
/// after each import the store is read through a fresh context and compared;
/// if anything differs, the screens are rebuilt on the fresh one.
struct ContextHost: View {
    let container: ModelContainer

    @State private var context: ModelContext
    @State private var generation = 0
    @Environment(\.scenePhase) private var scenePhase

    init(container: ModelContainer) {
        self.container = container
        _context = State(initialValue: container.mainContext)
    }

    var body: some View {
        RootView()
            .id(generation)
            .modelContext(context)
            .onChange(of: SyncMonitor.shared.importCount) {
                adoptImportedChanges()
            }
            .onChange(of: scenePhase) {
                if scenePhase != .active { try? context.save() }
                // Signing in or out of iCloud happens outside the app.
                if scenePhase == .active { Task { await SyncMonitor.shared.refreshAccount() } }
            }
            .task { await SyncMonitor.shared.refreshAccount() }
            .task { await simulateImportIfAsked() }
    }

    /// Development aid: `-debugSimulateImport YES` renames a sheet from
    /// another context a few seconds after launch and rebuilds the screens.
    private func simulateImportIfAsked() async {
        #if DEBUG
        guard UserDefaults.standard.bool(forKey: "debugSimulateImport") else { return }
        try? await Task.sleep(for: .seconds(5))
        let other = ModelContext(container)
        guard let first = try? other.fetch(FetchDescriptor<Sheet>(sortBy: [SortDescriptor(\.createdAt)])).first else { return }
        first.name = "Renamed \(Int.random(in: 100...999))"
        try? other.save()
        print("[sync] simulated import renamed a sheet to \(first.name)")
        // A save made inside the app reaches the current context by itself,
        // unlike a real import, so the rebuild has to be forced to test it.
        adoptImportedChanges(force: true)
        #endif
    }

    private func adoptImportedChanges(force: Bool = false) {
        try? context.save()
        let fresh = ModelContext(container)
        fresh.autosaveEnabled = true
        guard force || LibrarySnapshot.take(from: fresh) != LibrarySnapshot.take(from: context) else { return }
        context = fresh
        generation += 1
        SyncMonitor.shared.lastScreenRefresh = .now
        print("[sync] import changed the library; screens refreshed")
    }
}

/// Everything a screen shows about the library, cheap enough to compare
/// after every import. Art and damage files themselves are not read; their
/// change date stands in for them.
enum LibrarySnapshot {
    static func take(from context: ModelContext) -> [UUID: String] {
        var result: [UUID: String] = [:]
        for entity in (try? context.fetch(FetchDescriptor<Entity>())) ?? [] {
            result[entity.uuid] = [
                entity.name,
                entity.team.rawValue,
                "\(entity.strength)",
                entity.footprintData.base64EncodedString(),
                entity.numberMarkerData.base64EncodedString(),
                "\(entity.artChangedAt.timeIntervalSinceReferenceDate)",
            ].joined(separator: "|")
        }
        for sheet in (try? context.fetch(FetchDescriptor<Sheet>())) ?? [] {
            result[sheet.uuid] = sheet.name + "|" + sheet.layoutData.base64EncodedString()
        }
        return result
    }
}
