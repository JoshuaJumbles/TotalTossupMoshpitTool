import SwiftData
import SwiftUI

@main
struct TotalTossupMoshpitToolApp: App {
    /// The iCloud container that carries the library between devices.
    static let cloudContainer = "iCloud.com.joshuajumbles.TotalTossupMoshpitTool"

    let container: ModelContainer = {
        let schema = Schema([Entity.self, Sheet.self])
        SyncMonitor.shared.start()

        var syncs = true
        #if DEBUG
        // Sample data is for development and screenshots; keep it off iCloud.
        if UserDefaults.standard.bool(forKey: "seedSampleEntities") {
            syncs = false
            SyncMonitor.shared.localOnlyReason = "Sample data is not synced."
        }
        #endif

        // Sync through the user's private iCloud database. If that can't be
        // set up (for example a build without the iCloud entitlement), keep
        // working from the same store on this device only.
        if syncs {
            let synced = ModelConfiguration(schema: schema, cloudKitDatabase: .private(cloudContainer))
            do {
                return try ModelContainer(for: schema, configurations: synced)
            } catch {
                SyncMonitor.shared.localOnlyReason = SyncMonitor.describe(error)
            }
        }
        let local = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        do {
            let container = try ModelContainer(for: schema, configurations: local)
            #if DEBUG
            SampleEntities.seedIfAsked(container.mainContext)
            #endif
            return container
        } catch {
            fatalError("Could not open the library: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContextHost(container: container)
        }
        .modelContainer(container)
    }
}
