import SwiftUI

/// The two libraries the tool is built around.
enum AppTab: String, CaseIterable, Identifiable {
    case sheets, entities

    var id: Self { self }

    var title: String {
        switch self {
        case .sheets: "Sheets"
        case .entities: "Entities"
        }
    }

    var systemImage: String {
        switch self {
        case .sheets: "square.grid.4x3.fill"
        case .entities: "figure.arms.open"
        }
    }
}

struct RootView: View {
    @State private var selection: AppTab = UserDefaults.standard.string(forKey: "startTab").flatMap(AppTab.init) ?? .sheets

    var body: some View {
        TabView(selection: $selection) {
            Tab(AppTab.sheets.title, systemImage: AppTab.sheets.systemImage, value: AppTab.sheets) {
                NavigationStack {
                    ContentUnavailableView(
                        "No Sheets Yet",
                        systemImage: AppTab.sheets.systemImage,
                        description: Text("Sheets are 4×4 layouts of humans and demons. The editor arrives in a later change.")
                    )
                    .navigationTitle(AppTab.sheets.title)
                }
            }
            Tab(AppTab.entities.title, systemImage: AppTab.entities.systemImage, value: AppTab.entities) {
                EntityLibraryView()
            }
        }
    }
}
