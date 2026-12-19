import Testing
@testable import TotalTossupMoshpitTool

struct AppTabTests {
    @Test func sheetsComeBeforeEntities() {
        #expect(AppTab.allCases == [.sheets, .entities])
    }

    @Test func everyTabHasItsOwnTitle() {
        let titles = AppTab.allCases.map(\.title)
        #expect(Set(titles).count == titles.count)
        #expect(!titles.contains(""))
    }
}
