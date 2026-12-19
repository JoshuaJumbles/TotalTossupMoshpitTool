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

    var emptyMessage: String {
        switch self {
        case .sheets: "Sheets are 4×4 layouts of humans and demons. The editor arrives in a later change."
        case .entities: "Entities are the humans and demons placed on a sheet. The library arrives in a later change."
        }
    }
}

struct RootView: View {
    @State private var selection: AppTab = .sheets

    var body: some View {
        TabView(selection: $selection) {
            ForEach(AppTab.allCases) { tab in
                Tab(tab.title, systemImage: tab.systemImage, value: tab) {
                    NavigationStack {
                        ContentUnavailableView(
                            "No \(tab.title) Yet",
                            systemImage: tab.systemImage,
                            description: Text(tab.emptyMessage)
                        )
                        .navigationTitle(tab.title)
                    }
                }
            }
        }
    }
}

#Preview {
    RootView()
}
