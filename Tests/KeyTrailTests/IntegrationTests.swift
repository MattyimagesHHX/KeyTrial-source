import Foundation
import Testing
@testable import KeyTrail

struct IntegrationTests {
    @Test func originalLedgerLoadsWithZeroMouseCounts() throws {
        let day: [String: Any] = ["id":"2026-11-12", "hours":[3] + Array(repeating: 0, count: 23), "activeMinutes":[1]]
        let data = try JSONSerialization.data(withJSONObject: ["version":1, "days":["2026-11-12":day]])
        let ledger = try JSONDecoder().decode(ActivityLedger.self, from: data).validated()
        #expect(ledger.allTimeTotal == 3)
        #expect(ledger.days["2026-11-12"]?.mouseTotal == 0)
        #expect(ledger.days["2026-11-12"]?.unallocated == 0)
    }

    @Test func keyStatsCopiedEventsAreFilteredWithoutDroppingNewPresses() {
        var filter = InputEventDeduplicator()
        let decisions = [
            filter.shouldDrop(type: 10, detail: 0, sourcePID: 0, eventTimestamp: 100, flags: 0, time: 1),
            filter.shouldDrop(type: 10, detail: 0, sourcePID: 10, eventTimestamp: 100, flags: 0, time: 1.01),
            filter.shouldDrop(type: 10, detail: 0, sourcePID: 10, eventTimestamp: 101, flags: 0, time: 1.02),
            filter.shouldDrop(type: 10, detail: 0, sourcePID: 10, eventTimestamp: 100, flags: 0, time: 1.2),
            filter.shouldDrop(type: 10, detail: 0, sourcePID: 10, eventTimestamp: 0, flags: 0, time: 1.21)
        ]
        #expect(decisions == [false, true, false, false, false])
        #expect(formatMenuBarCompactNumber(999) == "999")
        #expect(formatMenuBarCompactNumber(1_234_567) == "1.23M")
    }

    @MainActor @Test func optionalMouseCounterHonorsPauseAndPersists() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "KeyTrailTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        let store = ActivityStore(directory: directory, defaults: defaults)
        store.recordMouse(.left) // Disabled by default.
        store.trackMouse = true
        store.recordMouse(.left); store.recordMouse(.left)
        store.recordMouse(.right); store.recordMouse(.middle); store.recordMouse(.other)
        store.isPaused = true
        store.recordMouse(.left)
        store.flush()
        #expect(store.today.mouseButtons == [2, 1, 1, 1])
        #expect(store.today.mouseTotal == 5)
        #expect(store.today.total == 0)
        let restored = ActivityStore(directory: directory, defaults: defaults)
        #expect(restored.trackMouse)
        #expect(restored.today.mouseTotal == 5)
        #expect(restored.ledger.history(.today, metric: .mouse, ending: Date()).buckets.reduce(0) { $0 + $1.total } == 5)
    }

    @Test func typingCounterImportPreservesDailyTotalWithoutInventingHours() throws {
        let data = Data(#"[{"id":"2026-11-12","date":"2026-11-11T16:00:00Z","count":120}]"#.utf8)
        let imported = try ImportedHistory.parse(data)
        let day = try #require(imported.days["2026-11-12"])
        #expect(imported.source == "TypingCounter")
        #expect(day.total == 120)
        #expect(day.hours.allSatisfy { $0 == 0 })
        var ledger = ActivityLedger()
        ledger.days = imported.days
        let summary = ledger.history(.today, ending: ActivityLedger.date(for: day.id)!)
        #expect(summary.total == 120)
        #expect(summary.unallocated == 120)
    }

    @Test func keyStatsImportIncludesCurrentDayOnceAndRestoresKnownHours() throws {
        let timestamp = Int(ActivityLedger.date(for: "2026-11-12")!.timeIntervalSince1970)
        let fixture: [String: Any] = [
            "version":1,
            "history":["2026-11-12":["date":"2026-11-12T00:00:00Z", "keyPresses":10, "leftClicks":2, "rightClicks":1]],
            "currentStats":["date":"2026-11-12T00:00:00Z", "keyPresses":12, "leftClicks":3, "rightClicks":1],
            "hourlyStats":["timeZoneIdentifier":TimeZone.current.identifier, "buckets":[String(timestamp):["keys":8,"clicks":2]]]
        ]
        let imported = try ImportedHistory.parse(JSONSerialization.data(withJSONObject: fixture))
        #expect(imported.days.count == 1)
        let day = try #require(imported.days["2026-11-12"])
        #expect(day.total == 12)
        #expect(day.unallocated == 4)
        #expect(day.hours.reduce(0, +) == 8)
        #expect(day.mouseTotal == 4)
        #expect(day.mouseHours.reduce(0, +) == 2)
    }

    @MainActor @Test func importingBothSourcesSkipsOverlappingDatesAndMakesBackup() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "KeyTrailTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        let store = ActivityStore(directory: directory, defaults: defaults)
        let first = try ImportedHistory.parse(Data(#"[{"id":"2025-01-02","count":10},{"id":"2025-01-03","count":20}]"#.utf8))
        #expect(try store.importHistory(first).inserted == 2)
        let second = try ImportedHistory.parse(Data(#"{"version":1,"history":{"2025-01-03":{"keyPresses":99},"2025-01-04":{"keyPresses":30,"leftClicks":3}}}"#.utf8))
        let report = try store.importHistory(second)
        #expect(report.inserted == 1)
        #expect(report.skipped == 1)
        #expect(store.ledger.allTimeTotal == 60)
        #expect(store.ledger.days["2025-01-03"]?.total == 20)
        #expect(try store.importHistory(second).inserted == 0)
        #expect(store.ledger.allTimeTotal == 60)
        let restored = ActivityStore(directory: directory, defaults: defaults)
        #expect(restored.ledger.allTimeTotal == 60)
        #expect(restored.allMouseCount == 3)
        let backups = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).filter { $0.lastPathComponent.hasPrefix("activity-before-import-") }
        #expect(backups.count == 1)
        let old = try JSONDecoder().decode(ActivityLedger.self, from: Data(contentsOf: backups[0]))
        #expect(old.allTimeTotal == 30)
    }

    @Test func invalidImportsDoNotSilentlyNormalizeBadCountsOrDates() {
        for json in [
            #"[{"id":"2026-02-31","count":1}]"#,
            #"[{"id":"2026-11-12","count":-1}]"#,
            #"[{"id":"2026-11-12","count":true}]"#,
            #"[{"id":"2026-11-12","count":1.2}]"#,
            #"[{"id":"2026-11-12","count":1},{"id":"2026-11-12","count":1}]"#,
            #"{"version":1,"history":{"2026-11-12":{"keyPresses":1}},"hourlyStats":{"timeZoneIdentifier":"UTC","buckets":{"1794484800":{"keys":100}}}}"#
        ] {
            #expect(throws: (any Error).self) { try ImportedHistory.parse(Data(json.utf8)) }
        }
    }
}
