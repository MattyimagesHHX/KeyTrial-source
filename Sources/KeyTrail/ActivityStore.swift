import AppKit
import Combine
import ServiceManagement
import UniformTypeIdentifiers

@MainActor
final class ActivityStore: ObservableObject {
    @Published private(set) var ledger = ActivityLedger()
    @Published private(set) var now = Date()
    @Published var isPaused: Bool {
        didSet { defaults.set(isPaused, forKey: "paused") }
    }
    @Published var includeRepeats: Bool {
        didSet { defaults.set(includeRepeats, forKey: "includeRepeats") }
    }
    @Published var showMenuCount: Bool {
        didSet { defaults.set(showMenuCount, forKey: "showMenuCount") }
    }
    @Published var countScope: CountScope {
        didSet { defaults.set(countScope.rawValue, forKey: "countScope") }
    }
    @Published var trackMouse: Bool {
        didSet { defaults.set(trackMouse, forKey: "trackMouse") }
    }
    @Published private(set) var launchAtLogin = false
    @Published private(set) var needsLoginApproval = false
    @Published var message: String?
    @Published private(set) var storageError: String?
    @Published private(set) var isSecureInput = false
    @Published private(set) var lastStroke: Date?
    @Published var hasSeenBackgroundNote: Bool {
        didSet { defaults.set(hasSeenBackgroundNote, forKey: "backgroundNoteV2") }
    }
    private let defaults: UserDefaults
    let fileURL: URL
    private var dirty = false
    private var canWrite = true
    private var clock: Timer?
    private var publisher: Timer?
    private var saver: Timer?
    private var pending: [(Date, Int)] = []
    private var pendingStroke: Date?
    private var pendingMouse: [(Date, MouseButton)] = []

    init(directory: URL? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isPaused = defaults.bool(forKey: "paused")
        includeRepeats = defaults.bool(forKey: "includeRepeats")
        showMenuCount = defaults.object(forKey: "showMenuCount") as? Bool ?? true
        countScope = CountScope(rawValue: defaults.string(forKey: "countScope") ?? "") ?? .today
        trackMouse = defaults.bool(forKey: "trackMouse")
        hasSeenBackgroundNote = defaults.bool(forKey: "backgroundNoteV2")
        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KeyTrail", isDirectory: true)
        fileURL = base.appendingPathComponent("activity.json")
        do {
            try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                do {
                    ledger = try JSONDecoder().decode(ActivityLedger.self, from: Data(contentsOf: fileURL)).validated()
                } catch {
                    let backup = base.appendingPathComponent("activity-unreadable-\(Int(Date().timeIntervalSince1970)).json")
                    try FileManager.default.copyItem(at: fileURL, to: backup)
                    storageError = "旧数据无法读取，已保留原始备份。新的统计将另行保存。"
                }
            }
        } catch {
            canWrite = false
            storageError = "无法访问本地数据文件。当前统计仅保留在内存，请检查文件夹权限。"
        }
        refreshLoginStatus()
        clock = Timer(fire: Calendar.current.dateInterval(of: .minute, for: Date())!.end,
                      interval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        clock?.tolerance = 1
        RunLoop.main.add(clock!, forMode: .common)
    }

    var today: DayActivity { ledger.day(at: now) }
    var displayCount: Int { countScope == .today ? today.total : ledger.allTimeTotal }
    var displayMouseCount: Int { countScope == .today ? today.mouseTotal : allMouseCount }
    var allMouseCount: Int { ledger.days.values.reduce(0) { $0 + $1.mouseTotal } }
    var week: [DayActivity] { ledger.recentDays(7, ending: now) }
    var yesterday: DayActivity {
        ledger.day(at: Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now)
    }

    func record(at date: Date = Date(), isRepeat: Bool = false) {
        guard CountingPolicy.accepts(isRepeat: isRepeat, includeRepeats: includeRepeats, isPaused: isPaused) else { return }
        // Only a time bucket and count enter the store. No key codes, characters, or application names.
        if let last = pending.last, Int(last.0.timeIntervalSince1970 / 60) == Int(date.timeIntervalSince1970 / 60) {
            pending[pending.count - 1].1 += 1
        } else { pending.append((date, 1)) }
        pendingStroke = date
        schedulePublish()
    }

    func recordMouse(_ button: MouseButton, at date: Date = Date()) {
        guard trackMouse, !isPaused else { return }
        pendingMouse.append((date, button))
        schedulePublish()
    }

    private func schedulePublish() {
        if publisher == nil {
            publisher = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.drain() }
            }
            RunLoop.main.add(publisher!, forMode: .common)
        }
    }

    func drain() {
        publisher?.invalidate()
        publisher = nil
        guard !pending.isEmpty || !pendingMouse.isEmpty else { return }
        var updated = ledger
        for (date, count) in pending {
            let key = ActivityLedger.dayID(date)
            var day = updated.days[key] ?? DayActivity(id: key)
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            let hour = parts.hour ?? 0
            day.hours[hour] += count
            day.activeMinutes.insert(hour * 60 + (parts.minute ?? 0))
            updated.days[key] = day
        }
        for (date, button) in pendingMouse {
            let id = ActivityLedger.dayID(date)
            var day = updated.days[id] ?? DayActivity(id: id)
            day.mouseButtons[button.rawValue] += 1
            day.mouseHours[Calendar.current.component(.hour, from: date)] += 1
            updated.days[id] = day
        }
        pendingMouse.removeAll(keepingCapacity: true)
        pending.removeAll(keepingCapacity: true)
        now = Date()
        ledger = updated
        lastStroke = pendingStroke
        pendingStroke = nil
        dirty = true
        if saver == nil {
            saver = Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.flush() }
            }
            RunLoop.main.add(saver!, forMode: .common)
        }
    }

    func tick() {
        let current = Date()
        if Int(now.timeIntervalSince1970 / 60) != Int(current.timeIntervalSince1970 / 60) { now = current }
        flush()
    }

    func setSecureInput(_ enabled: Bool) {
        if isSecureInput != enabled { isSecureInput = enabled }
    }

    func flush() {
        drain()
        saver?.invalidate()
        saver = nil
        guard dirty, canWrite else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(ledger).write(to: fileURL, options: .atomic)
            dirty = false
            if storageError?.hasPrefix("保存失败") == true { storageError = nil }
        } catch { storageError = "保存失败：\(error.localizedDescription)" }
    }

    func refreshLoginStatus() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
        needsLoginApproval = SMAppService.mainApp.status == .requiresApproval
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            refreshLoginStatus()
            if needsLoginApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            refreshLoginStatus()
            message = "开机启动设置未完成：\(error.localizedDescription)"
        }
    }

    func exportCSV() {
        flush()
        let panel = NSSavePanel()
        panel.title = "导出键盘统计"
        panel.nameFieldStringValue = "KeyTrial-\(ActivityLedger.dayID(Date())).csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try ledger.csv.write(to: url, atomically: true, encoding: .utf8); message = "统计数据已导出。" }
        catch { message = "导出失败：\(error.localizedDescription)" }
    }

    @discardableResult
    func importHistory(_ imported: ImportedHistory) throws -> HistoryImportReport {
        flush()
        guard canWrite else { throw HistoryImportError.storageUnavailable }
        var updated = ledger
        var inserted = 0
        for (id, day) in imported.days where updated.days[id] == nil {
            updated.days[id] = day
            inserted += 1
        }
        let report = HistoryImportReport(inserted: inserted, skipped: imported.days.count - inserted)
        guard inserted > 0 else { return report }
        _ = try updated.validated()
        if FileManager.default.fileExists(atPath: fileURL.path) {
            let backup = fileURL.deletingLastPathComponent().appendingPathComponent("activity-before-import-\(UUID().uuidString).json")
            try FileManager.default.copyItem(at: fileURL, to: backup)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(updated).write(to: fileURL, options: .atomic)
        ledger = updated
        dirty = false
        return report
    }

    func chooseHistoryFile() {
        let panel = NSOpenPanel()
        panel.title = "导入 KeyStats / TypingCounter 历史"
        panel.message = "选择 KeyStats 导出的 JSON 或 TypingCounter 的 history.json。相同日期保留现有数据。"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= 20_000_000 else { throw HistoryImportError.invalidFile }
            let imported = try ImportedHistory.parse(Data(contentsOf: url))
            let overlap = imported.days.keys.filter { ledger.days[$0] != nil }.count
            let prompt = NSAlert()
            prompt.messageText = "导入 \(imported.source) 历史？"
            prompt.informativeText = "文件包含 \(imported.days.count) 天、\(imported.total.formatted()) 次键盘敲击。\n\n\(overlap) 天与本机记录重合，将保留本机数据，只导入新日期。缺少小时信息的次数仅计入每日总数。导入前自动备份。"
            prompt.addButton(withTitle: "导入新日期")
            prompt.addButton(withTitle: "取消")
            guard prompt.runModal() == .alertFirstButtonReturn else { return }
            let result = try importHistory(imported)
            let success = NSAlert()
            success.messageText = "已导入 \(result.inserted) 天"
            success.informativeText = "保留了 \(result.skipped) 天现有记录。数据仅保存在本机。"
            success.runModal()
        } catch {
            let alert = NSAlert()
            alert.messageText = "未导入历史"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }
}
