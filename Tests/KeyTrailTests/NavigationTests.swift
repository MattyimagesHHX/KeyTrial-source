import Combine
import Testing
@testable import KeyTrail

@MainActor
struct NavigationTests {
    @Test func soundOpenedFromSettingsReturnsToSettingsThenHome() {
        let navigation = NavigationState()
        navigation.go(to: .settings)
        navigation.go(to: .sound)
        #expect(navigation.previousPage == .settings)
        navigation.back()
        #expect(navigation.page == .settings)
        #expect(navigation.direction == .backward)
        navigation.back()
        #expect(navigation.page == .today)
        #expect(navigation.previousPage == nil)
    }

    @Test func jumpingToAnExistingPageRetainsHistoryFiltersAndDropsStaleDescendants() {
        let navigation = NavigationState()
        navigation.range = .lastYear
        navigation.metric = .mouse
        navigation.go(to: .history)
        navigation.go(to: .settings)
        navigation.go(to: .about)
        navigation.go(to: .history)
        #expect(navigation.previousPage == .today)
        #expect(navigation.range == .lastYear)
        #expect(navigation.metric == .mouse)
        navigation.back()
        #expect(navigation.page == .today)
        navigation.go(to: .sound)
        #expect(navigation.previousPage == .today)
    }

    @Test func repeatedTapsDoNotDuplicateRoutesOrPublishUnchangedPages() {
        let navigation = NavigationState()
        var pages: [Page] = []
        let observation = navigation.$page.dropFirst().sink { pages.append($0) }
        defer { observation.cancel() }
        for _ in 0..<10 { navigation.go(to: .settings) }
        for _ in 0..<10 { navigation.go(to: .sound) }
        navigation.back()
        navigation.back()
        navigation.back()
        #expect(pages == [.settings, .sound, .settings, .today])
    }
}
