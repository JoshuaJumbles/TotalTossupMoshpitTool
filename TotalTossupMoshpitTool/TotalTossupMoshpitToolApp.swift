import SwiftData
import SwiftUI

@main
struct TotalTossupMoshpitToolApp: App {
    private let container: ModelContainer = {
        do {
            let container = try ModelContainer(for: Entity.self, Sheet.self)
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
            RootView()
        }
        .modelContainer(container)
    }
}
