import Foundation

struct DayActivity: Codable, Equatable, Identifiable {
    var id: String
    var hours: [Int] = Array(repeating: 0, count: 24)
    var activeMinutes: Set<Int> = []
    var unallocated: Int = 0
    var mouseButtons: [Int] = Array(repeating: 0, count: 4)
    var mouseHours: [Int] = Array(repeating: 0, count: 24)

    var total: Int { hours.reduce(0, +) + unallocated }
    var mouseTotal: Int { mouseButtons.reduce(0, +) }
    var peakHour: Int? { total == 0 ? nil : hours.indices.max(by: { hours[$0] < hours[$1] }) }
    func total(for metric: ActivityMetric) -> Int { metric == .keyboard ? total : mouseTotal }
    func hourly(for metric: ActivityMetric) -> [Int] { metric == .keyboard ? hours : mouseHours }

    init(id: String, hours: [Int] = Array(repeating: 0, count: 24), activeMinutes: Set<Int> = [],
         unallocated: Int = 0, mouseButtons: [Int] = Array(repeating: 0, count: 4), mouseHours: [Int] = Array(repeating: 0, count: 24)) {
        self.id = id; self.hours = hours; self.activeMinutes = activeMinutes
        self.unallocated = unallocated; self.mouseButtons = mouseButtons; self.mouseHours = mouseHours
    }

    private enum CodingKeys: String, CodingKey { case id, hours, activeMinutes, unallocated, mouseButtons, mouseHours }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        hours = try values.decode([Int].self, forKey: .hours)
        activeMinutes = try values.decodeIfPresent(Set<Int>.self, forKey: .activeMinutes) ?? []
        unallocated = try values.decodeIfPresent(Int.self, forKey: .unallocated) ?? 0
        mouseButtons = try values.decodeIfPresent([Int].self, forKey: .mouseButtons) ?? Array(repeating: 0, count: 4)
        mouseHours = try values.decodeIfPresent([Int].self, forKey: .mouseHours) ?? Array(repeating: 0, count: 24)
    }

    mutating func record(at date: Date, calendar: Calendar) {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        let hour = components.hour ?? 0
        hours[hour] += 1
        activeMinutes.insert(hour * 60 + (components.minute ?? 0))
    }
}

struct ActivityLedger: Codable, Equatable {
    var version = 1
    var days: [String: DayActivity] = [:]
    var allTimeTotal: Int { days.values.reduce(0) { $0 + $1.total } }

    static func dayID(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    mutating func record(at date: Date, calendar: Calendar = .current) {
        let key = Self.dayID(date, calendar: calendar)
        var day = days[key] ?? DayActivity(id: key)
        day.record(at: date, calendar: calendar)
        days[key] = day
    }

    func day(at date: Date, calendar: Calendar = .current) -> DayActivity {
        let key = Self.dayID(date, calendar: calendar)
        return days[key] ?? DayActivity(id: key)
    }

    func recentDays(_ count: Int, ending date: Date, calendar: Calendar = .current) -> [DayActivity] {
        (0..<count).reversed().compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: date).map { day(at: $0, calendar: calendar) }
        }
    }

    func history(_ range: HistoryRange, metric: ActivityMetric = .keyboard, ending date: Date, calendar: Calendar = .current) -> HistorySummary {
        let endID = Self.dayID(date, calendar: calendar)
        if range == .today {
            let today = day(at: date, calendar: calendar)
            let buckets = today.hourly(for: metric).enumerated().map {
                HistoryBucket(id: String(format: "%02d", $0.offset), label: "\($0.offset)时", total: $0.element)
            }
            return HistorySummary(total: today.total(for: metric), buckets: buckets, startID: endID, endID: endID,
                                  unallocated: today.total(for: metric) - buckets.reduce(0) { $0 + $1.total })
        }
        let start: Date
        let end: Date
        switch range {
        case .today: preconditionFailure("Handled above")
        case .week, .month:
            start = calendar.date(byAdding: .day, value: range == .week ? -6 : -29, to: calendar.startOfDay(for: date))!
            end = date
        case .year:
            start = calendar.date(byAdding: .year, value: -1, to: calendar.startOfDay(for: date))!
            end = date
        case .lastYear:
            end = calendar.dateInterval(of: .year, for: date)!.start.addingTimeInterval(-1)
            start = calendar.dateInterval(of: .year, for: end)!.start
        case .all:
            let oldest = days.keys.filter { $0 <= endID }.min() ?? endID
            start = Self.date(for: oldest, calendar: calendar) ?? calendar.startOfDay(for: date)
            end = date
        }
        let startID = Self.dayID(start, calendar: calendar)
        let finalID = Self.dayID(end, calendar: calendar)
        let included = days.values.filter { $0.id >= startID && $0.id <= finalID }
        let monthCount = calendar.dateComponents([.month], from: start, to: end).month ?? 0
        let byYear = monthCount > 36
        let dayCount = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        let daily = range == .week || range == .month || (range == .all && dayCount < 62)
        let unit: Calendar.Component = daily ? .day : byYear ? .year : .month
        func bucketID(_ id: String) -> String { daily ? id : String(id.prefix(byYear ? 4 : 7)) }
        var totals: [String: Int] = [:]
        for day in included { totals[bucketID(day.id), default: 0] += day.total(for: metric) }
        var cursor = calendar.dateInterval(of: unit, for: start)!.start
        var buckets: [HistoryBucket] = []
        while cursor <= end && buckets.count < 2000 {
            let id = bucketID(Self.dayID(cursor, calendar: calendar))
            let label = daily ? String(id.suffix(5)) : byYear ? id : String(id.suffix(2)) + "月"
            buckets.append(HistoryBucket(id: id, label: label, total: totals[id, default: 0]))
            guard let next = calendar.date(byAdding: unit, value: 1, to: cursor) else { break }
            cursor = next
        }
        return HistorySummary(total: included.reduce(0) { $0 + $1.total(for: metric) }, buckets: buckets, startID: startID, endID: finalID)
    }

    static func date(for id: String, calendar: Calendar = .current) -> Date? {
        let parts = id.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        guard let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)),
              dayID(date, calendar: calendar) == id else { return nil }
        return date
    }

    func validated() throws -> ActivityLedger {
        guard version == 1, days.count <= 50_000, days.allSatisfy({ key, day in
            key == day.id && key.count == 10 && Self.date(for: key) != nil
            && day.hours.count == 24 && day.hours.allSatisfy { $0 >= 0 && $0 <= 1_000_000_000_000 }
            && day.unallocated >= 0 && day.unallocated <= 1_000_000_000_000
            && day.mouseButtons.count == 4 && day.mouseHours.count == 24
            && day.mouseButtons.allSatisfy { $0 >= 0 && $0 <= 1_000_000_000_000 }
            && day.mouseHours.allSatisfy { $0 >= 0 && $0 <= 1_000_000_000_000 }
            && day.mouseHours.reduce(0, +) <= day.mouseTotal
            && day.activeMinutes.allSatisfy { (0..<1440).contains($0) }
        }) else { throw CocoaError(.fileReadCorruptFile) }
        return self
    }

    var csv: String {
        var rows = ["date,total,active_minutes," + (0..<24).map { String(format: "hour_%02d", $0) }.joined(separator: ",")
                    + ",unallocated_keys,mouse_total,mouse_left,mouse_right,mouse_middle,mouse_other"]
        for day in days.values.sorted(by: { $0.id < $1.id }) {
            rows.append(([day.id, String(day.total), String(day.activeMinutes.count)] + day.hours.map(String.init)
                         + [String(day.unallocated), String(day.mouseTotal)] + day.mouseButtons.map(String.init)).joined(separator: ","))
        }
        return "\u{FEFF}" + rows.joined(separator: "\r\n") + "\r\n"
    }
}

enum HistoryRange: String, CaseIterable, Identifiable {
    case today = "今日分时", week = "近 7 天", month = "近 30 天", year = "近一年", lastYear = "去年", all = "全部历史"
    var id: String { rawValue }
}

struct HistoryBucket: Identifiable, Equatable {
    let id: String
    let label: String
    let total: Int
}

struct HistorySummary {
    let total: Int
    let buckets: [HistoryBucket]
    let startID: String
    let endID: String
    var unallocated: Int = 0
}

enum CountScope: String, CaseIterable, Identifiable {
    case today = "今天", all = "累计"
    var id: String { rawValue }
}

enum ActivityMetric: String, CaseIterable, Identifiable {
    case keyboard = "键盘", mouse = "鼠标"
    var id: String { rawValue }
}

enum MouseButton: Int { case left, right, middle, other }

struct CountingPolicy {
    static func accepts(isRepeat: Bool, includeRepeats: Bool, isPaused: Bool) -> Bool {
        !isPaused && (!isRepeat || includeRepeats)
    }
}
