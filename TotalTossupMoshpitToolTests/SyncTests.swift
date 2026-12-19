import Foundation
import SwiftData
import Testing
@testable import TotalTossupMoshpitTool

@MainActor
struct SyncMonitorTests {
    private func entry(_ kind: SyncMonitor.Kind, id: UUID = UUID(), running: Bool = false, succeeded: Bool = true) -> SyncMonitor.Entry {
        .init(id: id, kind: kind, started: .now, ended: running ? nil : .now, succeeded: succeeded, error: succeeded ? nil : "broke")
    }

    @Test func aFinishedImportIsCountedOnce() {
        let monitor = SyncMonitor()
        let id = UUID()
        monitor.record(entry(.import, id: id, running: true))
        #expect(monitor.importCount == 0)
        #expect(monitor.symbolName == "arrow.triangle.2.circlepath.icloud")
        monitor.record(entry(.import, id: id))
        #expect(monitor.importCount == 1)
        #expect(monitor.entries.count == 1)
        monitor.record(entry(.export))
        monitor.record(entry(.import, succeeded: false))
        #expect(monitor.importCount == 1)
    }

    @Test func theSymbolFollowsTheState() {
        let monitor = SyncMonitor()
        #expect(monitor.symbolName == "icloud")
        monitor.record(entry(.setup))
        #expect(monitor.summary == "Up to date")
        monitor.record(entry(.export, succeeded: false))
        #expect(monitor.summary == "Sync problem")
        monitor.record(entry(.export))
        #expect(monitor.summary == "Up to date")
        monitor.hasAccount = false
        #expect(monitor.summary == "Not signed in to iCloud")
        monitor.localOnlyReason = "No entitlement"
        #expect(monitor.summary == "Not syncing")
    }

    @Test func theReportListsCountsAndEvents() {
        let monitor = SyncMonitor()
        #expect(monitor.report(entityCount: 7, sheetCount: 3).contains("7 entities, 3 sheets"))
        #expect(monitor.report(entityCount: 0, sheetCount: 0).contains("- none yet"))
        monitor.record(entry(.import, succeeded: false))
        #expect(monitor.report(entityCount: 0, sheetCount: 0).contains("Import FAILED: broke"))
    }
}

@MainActor
struct LibrarySnapshotTests {
    @Test func aChangeMadeThroughAnotherContextShowsInTheSnapshot() throws {
        let container = try ModelContainer(
            for: Entity.self, Sheet.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let entity = Entity(name: "Imp", team: .demon, strength: 2)
        let sheet = Sheet(name: "Opening")
        container.mainContext.insert(entity)
        container.mainContext.insert(sheet)
        try container.mainContext.save()

        let before = LibrarySnapshot.take(from: ModelContext(container))
        #expect(before.count == 2)
        #expect(before == LibrarySnapshot.take(from: ModelContext(container)))

        let other = ModelContext(container)
        let fetched = try #require(try other.fetch(FetchDescriptor<Sheet>()).first)
        var layout = fetched.layout
        layout.rooms.toggle(GridCell(row: 0, column: 0))
        fetched.layout = layout
        try other.save()
        let afterSheet = LibrarySnapshot.take(from: ModelContext(container))
        #expect(afterSheet != before)

        let again = ModelContext(container)
        try #require(try again.fetch(FetchDescriptor<Entity>()).first).setDamageSVG(Data("<svg/>".utf8))
        try again.save()
        #expect(LibrarySnapshot.take(from: ModelContext(container)) != afterSheet)
    }
}
