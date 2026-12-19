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
}
