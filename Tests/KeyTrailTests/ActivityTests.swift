import Foundation
import Testing
@testable import KeyTrail

struct ActivityTests {
    private func calendar(_ zone: String = "Asia/Shanghai") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    @Test func testMidnightSeparatesDaysAndKeepsHourlyTotals() throws {
        let cal = calendar()
        var ledger = ActivityLedger()
        let before = date("2026-11-12T15:59:59Z")
        let after = date("2026-11-12T16:00:01Z")
        for _ in 0..<3 { ledger.record(at: before, calendar: cal) }
        ledger.record(at: after, calendar: cal)
        #expect(ledger.day(at: before, calendar: cal).total == 3)
        #expect(ledger.day(at: before, calendar: cal).hours[23] == 3)
        #expect(ledger.day(at: after, calendar: cal).hours[0] == 1)
        #expect(ledger.day(at: after, calendar: cal).activeMinutes.count == 1)
        let restored = try JSONDecoder().decode(ActivityLedger.self, from: JSONEncoder().encode(ledger)).validated()
        #expect(restored == ledger)
    }

    @Test func testDaylightSavingFallbackMergesSameLocalHourAndDoesNotLoseCounts() {
        let cal = calendar("America/New_York")
        var ledger = ActivityLedger()
        ledger.record(at: date("2026-11-01T05:30:00Z"), calendar: cal)
        ledger.record(at: date("2026-11-01T06:30:00Z"), calendar: cal)
        let day = ledger.days["2026-11-01"]!
        #expect(day.total == 2)
        #expect(day.hours[1] == 2)
        #expect(day.activeMinutes.count == 1)
    }

    @Test func testHistoryIsCalendarBasedAcrossMonthAndYearBoundary() {
        let cal = calendar()
        let end = date("2027-01-02T04:00:00Z")
        var ledger = ActivityLedger()
        ledger.record(at: date("2026-12-31T04:00:00Z"), calendar: cal)
        let history = ledger.recentDays(7, ending: end, calendar: cal)
        #expect(history.map(\.id) == ["2026-12-27", "2026-12-28", "2026-12-29", "2026-12-30", "2026-12-31", "2027-01-01", "2027-01-02"])
        #expect(history.map(\.total) == [0, 0, 0, 0, 1, 0, 0])
    }

    @Test func testCorruptBucketsAreRejectedBeforeUIReadsThem() {
        var ledger = ActivityLedger()
        ledger.days["2026-11-12"] = DayActivity(id: "2026-11-12", hours: [1], activeMinutes: [])
        #expect(throws: (any Error).self) { try ledger.validated() }
        ledger.days["2026-11-12"] = DayActivity(id: "2026-11-12", hours: Array(repeating: 0, count: 24), activeMinutes: [1440])
        #expect(throws: (any Error).self) { try ledger.validated() }
    }

    @Test func testCSVHasConsistentColumnsAndChronologicalRows() {
        var ledger = ActivityLedger()
        ledger.record(at: date("2026-11-12T04:00:00Z"), calendar: calendar())
        ledger.record(at: date("2026-11-11T04:00:00Z"), calendar: calendar())
        let rows = ledger.csv.replacingOccurrences(of: "\u{FEFF}", with: "").components(separatedBy: "\r\n").filter { !$0.isEmpty }
        #expect(rows.count == 3)
        #expect(rows.allSatisfy { $0.split(separator: ",").count == 33 })
        #expect(rows[1].hasPrefix("2026-11-11,1,1,"))
        #expect(rows[2].hasPrefix("2026-11-12,1,1,"))
    }

    @MainActor
    @Test func testPauseRepeatsAndRestartKeepAccurateCount() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "KeyTrailTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        let store = ActivityStore(directory: directory, defaults: defaults)
        let instant = Date()
        store.record(at: instant)
        store.record(at: instant, isRepeat: true) // ignored by default
        store.isPaused = true
        store.record(at: instant)
        store.includeRepeats = true
        store.record(at: instant, isRepeat: true) // still ignored while paused
        store.isPaused = false
        store.record(at: instant, isRepeat: true)
        store.flush()
        #expect(store.today.total == 2)
        #expect(store.today.activeMinutes.count == 1)
        let restarted = ActivityStore(directory: directory, defaults: defaults)
        #expect(restarted.today.total == 2)
        #expect(restarted.includeRepeats)
        restarted.record(at: instant)
        restarted.flush()
        let again = ActivityStore(directory: directory, defaults: defaults)
        #expect(again.today.total == 3)
    }

    @MainActor
    @Test func testUnreadableDataIsBackedUpBeforeNewCountsAreSaved() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "KeyTrailTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let original = Data("not json".utf8)
        try original.write(to: directory.appendingPathComponent("activity.json"))
        let store = ActivityStore(directory: directory, defaults: defaults)
        #expect(store.storageError != nil)
        store.record()
        store.flush()
        let backups = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).filter { $0.lastPathComponent.hasPrefix("activity-unreadable-") }
        #expect(backups.count == 1)
        #expect(try Data(contentsOf: backups[0]) == original)
        let newLedger = try JSONDecoder().decode(ActivityLedger.self, from: Data(contentsOf: store.fileURL)).validated()
        #expect(newLedger.day(at: Date()).total == 1)
    }
}
