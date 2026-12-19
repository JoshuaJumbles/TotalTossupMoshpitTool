import Foundation
import SwiftData

/// A saved 4×4 layout. The arrangement is stored whole as JSON: it is small,
/// always read and written together, and syncs as one value.
@Model
final class Sheet {
    var uuid: UUID = UUID()
    var name: String = ""
    /// The layout as JSON; use `layout`.
    var layoutData: Data = Data()
    var createdAt: Date = Date.now
    var modifiedAt: Date = Date.now

    init(name: String = "", layout: SheetLayout = SheetLayout()) {
        self.name = name
        self.layoutData = (try? JSONEncoder().encode(layout)) ?? Data()
    }

    var layout: SheetLayout {
        get { (try? JSONDecoder().decode(SheetLayout.self, from: layoutData)) ?? SheetLayout() }
        set {
            layoutData = (try? JSONEncoder().encode(newValue)) ?? Data()
            modifiedAt = .now
        }
    }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "Untitled Sheet" : trimmed
    }

    /// A new sheet with the same layout, named as a copy of this one.
    func copy() -> Sheet {
        Sheet(name: displayName + " copy", layout: layout)
    }
}

/// How the sheet browser orders sheets.
enum SheetSort: String, CaseIterable, Identifiable {
    case recent, name, oldest

    var id: Self { self }

    var title: String {
        switch self {
        case .recent: "Recently Changed"
        case .name: "Name"
        case .oldest: "Oldest First"
        }
    }

    func sorted(_ sheets: [Sheet]) -> [Sheet] {
        switch self {
        case .recent:
            sheets.sorted { $0.modifiedAt > $1.modifiedAt }
        case .oldest:
            sheets.sorted { $0.createdAt < $1.createdAt }
        case .name:
            // Numbers inside names sort by value, so "Sheet 2" comes before "Sheet 10".
            sheets.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
        }
    }
}
