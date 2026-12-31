import Foundation
import CoreFoundation

struct ImportedHistory {
    let source: String
    let days: [String: DayActivity]
    var total: Int { days.values.reduce(0) { $0 + $1.total } }

    static func parse(_ data: Data) throws -> ImportedHistory {
        guard !data.isEmpty, data.count <= 20_000_000 else { throw HistoryImportError.invalidFile }
        let object = try JSONSerialization.jsonObject(with: data)
        var result: [String: DayActivity] = [:]
        let source: String
        if let rows = object as? [[String: Any]] {
            source = "TypingCounter"
            guard !rows.isEmpty, rows.count <= 50_000 else { throw HistoryImportError.invalidFile }
            for row in rows {
                guard let id = row["id"] as? String, ActivityLedger.date(for: id) != nil,
                      result[id] == nil else { throw HistoryImportError.invalidFile }
                result[id] = DayActivity(id: id, unallocated: try count(row["count"]))
            }
        } else if let payload = object as? [String: Any], let rows = payload["history"] as? [String: [String: Any]] {
            source = "KeyStats"
            guard (payload["version"] as? Int) == 1, rows.count <= 50_000 else { throw HistoryImportError.invalidFile }
            for (id, row) in rows { result[id] = try keyStatsDay(row, id: id) }
            if let current = payload["currentStats"] as? [String: Any], let string = current["date"] as? String,
               let date = isoDate(string) {
                let id = rows.first(where: { $0.value["date"] as? String == string })?.key ?? ActivityLedger.dayID(date)
                result[id] = try keyStatsDay(current, id: id)
            }
            if let hourly = payload["hourlyStats"] as? [String: Any] {
                try applyKeyStatsHours(hourly, days: &result)
            }
        } else { throw HistoryImportError.invalidFile }
        guard !result.isEmpty else { throw HistoryImportError.invalidFile }
        // Only aggregate fields enter our data model. Per-key and per-application fields are ignored.
        var ledger = ActivityLedger()
        ledger.days = result
        _ = try ledger.validated()
        return ImportedHistory(source: source, days: result)
    }

    private static func keyStatsDay(_ row: [String: Any], id: String) throws -> DayActivity {
        guard ActivityLedger.date(for: id) != nil else { throw HistoryImportError.invalidFile }
        let left = try count(row["leftClicks"], missingIsZero: true)
        let right = try count(row["rightClicks"], missingIsZero: true)
        let middle = try count(row["middleClicks"], missingIsZero: true)
        let back = try count(row["sideBackClicks"] ?? row["otherClicks"], missingIsZero: true)
        let forward = try count(row["sideForwardClicks"], missingIsZero: true)
        return DayActivity(id: id, unallocated: try count(row["keyPresses"]), mouseButtons: [left, right, middle, back + forward])
    }

    private static func applyKeyStatsHours(_ hourly: [String: Any], days: inout [String: DayActivity]) throws {
        guard let zoneID = hourly["timeZoneIdentifier"] as? String, let zone = TimeZone(identifier: zoneID),
              let buckets = hourly["buckets"] as? [String: [String: Any]], buckets.count <= 100_000 else { throw HistoryImportError.invalidFile }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        var keys: [String: [Int]] = [:]
        var clicks: [String: [Int]] = [:]
        for (timestamp, values) in buckets {
            guard let seconds = Double(timestamp), seconds.isFinite, (0...32_503_680_000).contains(seconds) else { throw HistoryImportError.invalidFile }
            let date = Date(timeIntervalSince1970: seconds)
            let id = ActivityLedger.dayID(date, calendar: calendar)
            guard days[id] != nil else { continue }
            let hour = calendar.component(.hour, from: date)
            if keys[id] == nil { keys[id] = Array(repeating: 0, count: 24); clicks[id] = Array(repeating: 0, count: 24) }
            keys[id]![hour] += try count(values["keys"], missingIsZero: true)
            clicks[id]![hour] += try count(values["clicks"], missingIsZero: true)
        }
        for (id, hours) in keys {
            guard var day = days[id], hours.reduce(0, +) <= day.total else { throw HistoryImportError.invalidFile }
            let total = day.total
            day.hours = hours
            day.unallocated = total - hours.reduce(0, +)
            if let mouse = clicks[id] {
                guard mouse.reduce(0, +) <= day.mouseTotal else { throw HistoryImportError.invalidFile }
                day.mouseHours = mouse
            }
            days[id] = day
        }
    }

    private static func count(_ raw: Any?, missingIsZero: Bool = false) throws -> Int {
        if raw == nil && missingIsZero { return 0 }
        guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { throw HistoryImportError.invalidFile }
        let value = number.doubleValue
        guard value.isFinite, value >= 0, value <= 1_000_000_000_000, value.rounded(.towardZero) == value else { throw HistoryImportError.invalidFile }
        return Int(value)
    }

    private static func isoDate(_ string: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let result = formatter.date(from: string) { return result }
        formatter.formatOptions.insert(.withFractionalSeconds)
        return formatter.date(from: string)
    }
}

struct HistoryImportReport {
    let inserted: Int
    let skipped: Int
}

enum HistoryImportError: LocalizedError {
    case invalidFile, storageUnavailable
    var errorDescription: String? {
        switch self {
        case .invalidFile: "无法识别历史文件。请选择 KeyStats 导出的 JSON，或 TypingCounter 的 history.json；文件中的次数和日期需要有效。"
        case .storageUnavailable: "本地数据当前无法保存，未导入。请检查数据文件夹权限后重试。"
        }
    }
}
