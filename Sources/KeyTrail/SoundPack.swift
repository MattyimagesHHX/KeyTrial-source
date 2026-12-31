import Foundation

struct SoundClip: Equatable, Hashable, Sendable {
    let file: String
    let startMS: Double
    let durationMS: Double?
}

struct SoundPackDefinition: Sendable {
    let name: String
    let author: String
    let clips: [String: [SoundClip]]
    let fallback: [SoundClip]
    let releaseFallback: [SoundClip]
    var files: Set<String> {
        Set((clips.values.flatMap { $0 } + fallback + releaseFallback).map(\.file))
    }

    init(data: Data) throws {
        guard data.count < 2_000_000,
              let config = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = config["name"] as? String, !name.isEmpty else { throw SoundPackError.invalidConfig }
        self.name = String(name.prefix(100))
        author = String(((config["author"] ?? config["m_author"]) as? String ?? "自定义音效包").prefix(100))
        let v2 = config["definitions"] as? [String: Any] ?? config["defs"] as? [String: Any]
        let definitions = v2 ?? config["defines"] as? [String: Any] ?? [:]
        guard !definitions.isEmpty, definitions.count < 1000,
              (config["soundpack_type"] as? String)?.lowercased() != "mouse" else { throw SoundPackError.invalidConfig }
        let defaultFile = (config["audio_file"] ?? config["sound"]) as? String
        var parsed: [String: [SoundClip]] = [:]
        for (key, value) in definitions {
            if let file = value as? String {
                parsed[key] = try Self.variants(file).map { SoundClip(file: $0, startMS: 0, durationMS: nil) }
            } else if let times = value as? [Double], times.count == 2, v2 == nil, let defaultFile {
                guard times[0].isFinite, times[1].isFinite, times[0] >= 0, times[1] > 0 else { throw SoundPackError.invalidConfig }
                parsed[key] = [SoundClip(file: defaultFile, startMS: times[0], durationMS: times[1])]
            } else if let definition = value as? [String: Any], let file = definition["audio_file"] as? String ?? defaultFile {
                if let timings = definition["timing"] as? [[Double]], !timings.isEmpty, timings.count <= 2 {
                    for (index, timing) in timings.enumerated() {
                        guard timing.count == 2, timing.allSatisfy(\.isFinite), timing[0] >= 0, timing[1] > timing[0] else { throw SoundPackError.invalidConfig }
                        parsed[key + (index == 1 ? "-up" : "")] = [SoundClip(file: file, startMS: timing[0], durationMS: timing[1] - timing[0])]
                    }
                } else if definition["timing"] == nil {
                    parsed[key] = [SoundClip(file: file, startMS: 0, durationMS: nil)]
                } else { throw SoundPackError.invalidConfig }
            } else { throw SoundPackError.invalidConfig }
        }
        let method = (config["key_define_type"] ?? config["definition_method"]) as? String ?? "single"
        fallback = try method == "multi" ? Self.variants(defaultFile ?? "").map { SoundClip(file: $0, startMS: 0, durationMS: nil) } : []
        releaseFallback = try Self.variants(config["soundup"] as? String ?? "").map { SoundClip(file: $0, startMS: 0, durationMS: nil) }
        clips = parsed
        guard files.count <= 512 else { throw SoundPackError.invalidConfig }
        for file in files { try Self.validatePath(file) }
    }

    private static func variants(_ pattern: String) throws -> [String] {
        guard !pattern.isEmpty else { return [] }
        if let range = pattern.range(of: #"\{([0-9]+)-([0-9]+)\}"#, options: .regularExpression) {
            let parts = pattern[range].dropFirst().dropLast().split(separator: "-").compactMap { Int($0) }
            guard parts.count == 2, parts[0] <= parts[1], parts[1] - parts[0] <= 20 else { throw SoundPackError.invalidConfig }
            return (parts[0]...parts[1]).map { pattern.replacingCharacters(in: range, with: String($0)) }
        }
        return [pattern]
    }

    static func validatePath(_ path: String) throws {
        guard !path.isEmpty, path.utf8.count < 1024, !path.hasPrefix("/"), !path.contains("\\"), !path.contains(":"),
              !path.split(separator: "/").contains(".."), !path.contains("\0") else { throw SoundPackError.unsafePath }
    }

    func choices(for keyCode: UInt16, keyUp: Bool) -> [SoundClip] {
        let suffix = keyUp ? "-up" : ""
        let key = PhysicalKey.map[keyCode]
        return key.flatMap { clips[$0.web + suffix] ?? clips[$0.legacy + suffix] }
            ?? clips["Default" + suffix] ?? (keyUp ? releaseFallback : fallback)
    }
}

enum SoundPackError: LocalizedError {
    case invalidConfig, unsafePath, tooLarge, missingAudio, unsupportedAudio, invalidArchive
    var errorDescription: String? {
        switch self {
        case .invalidConfig: "无法识别音效包，请选择包含 config.json 的键盘音效文件夹。"
        case .unsafePath: "音效包包含指向文件夹外部的路径，未导入。"
        case .tooLarge: "音效包超过本工具的容量限制（200 MB）。"
        case .missingAudio: "音效包缺少配置中引用的音频文件。"
        case .unsupportedAudio: "此音频无法解码。OGG 包需要本机安装 FFmpeg，或先转换为 WAV。"
        case .invalidArchive: "无法读取本机 Mechvibes 音效资源。"
        }
    }
}

enum PhysicalKey {
    // Transient physical positions only: these values never enter the activity ledger or logs.
    static let map: [UInt16: (web: String, legacy: String)] = [
        0:("KeyA","30"),1:("KeyS","31"),2:("KeyD","32"),3:("KeyF","33"),4:("KeyH","35"),5:("KeyG","34"),
        6:("KeyZ","44"),7:("KeyX","45"),8:("KeyC","46"),9:("KeyV","47"),11:("KeyB","48"),
        12:("KeyQ","16"),13:("KeyW","17"),14:("KeyE","18"),15:("KeyR","19"),16:("KeyY","21"),17:("KeyT","20"),
        18:("Digit1","2"),19:("Digit2","3"),20:("Digit3","4"),21:("Digit4","5"),22:("Digit6","7"),23:("Digit5","6"),
        24:("Equal","13"),25:("Digit9","10"),26:("Digit7","8"),27:("Minus","12"),28:("Digit8","9"),29:("Digit0","11"),
        30:("BracketRight","27"),31:("KeyO","24"),32:("KeyU","22"),33:("BracketLeft","26"),34:("KeyI","23"),35:("KeyP","25"),
        36:("Enter","28"),37:("KeyL","38"),38:("KeyJ","36"),39:("Quote","40"),40:("KeyK","37"),41:("Semicolon","39"),
        42:("Backslash","43"),43:("Comma","51"),44:("Slash","53"),45:("KeyN","49"),46:("KeyM","50"),47:("Period","52"),
        54:("MetaRight","3676"),55:("MetaLeft","3675"),56:("ShiftLeft","42"),60:("ShiftRight","54"),57:("CapsLock","58"),
        58:("AltLeft","56"),61:("AltRight","3640"),59:("ControlLeft","29"),62:("ControlRight","3613"),63:("Fn","0"),
        48:("Tab","15"),49:("Space","57"),50:("Backquote","41"),51:("Backspace","14"),53:("Escape","1"),
        65:("NumpadDecimal","83"),67:("NumpadMultiply","55"),69:("NumpadAdd","78"),75:("NumpadDivide","3637"),
        76:("NumpadEnter","3612"),78:("NumpadSubtract","74"),82:("Numpad0","82"),83:("Numpad1","79"),84:("Numpad2","80"),
        85:("Numpad3","81"),86:("Numpad4","75"),87:("Numpad5","76"),88:("Numpad6","77"),89:("Numpad7","71"),91:("Numpad8","72"),92:("Numpad9","73"),
        96:("F5","63"),97:("F6","64"),98:("F7","65"),99:("F3","61"),100:("F8","66"),101:("F9","67"),
        103:("F11","87"),109:("F10","68"),111:("F12","88"),118:("F4","62"),120:("F2","60"),122:("F1","59"),
        115:("Home","57415"),116:("PageUp","57417"),117:("Delete","57427"),119:("End","57423"),121:("PageDown","57425"),
        123:("ArrowLeft","57419"),124:("ArrowRight","57421"),125:("ArrowDown","57424"),126:("ArrowUp","57416")
    ]
}

struct InstalledMechvibesPack: Identifiable, Sendable {
    let id: String
    let name: String
}

struct MechvibesArchive {
    private let data: Data
    private let base: Int
    private let entries: [String: Entry]
    private struct Entry { let offset: Int; let size: Int }

    init(url: URL = URL(fileURLWithPath: "/Applications/Mechvibes.app/Contents/Resources/app.asar")) throws {
        let archiveData = try Data(contentsOf: url, options: .mappedIfSafe)
        data = archiveData
        guard archiveData.count > 16 else { throw SoundPackError.invalidArchive }
        func word(_ offset: Int) -> Int { archiveData[offset..<offset+4].enumerated().reduce(0) { $0 | (Int($1.element) << ($1.offset * 8)) } }
        base = 8 + word(4)
        let size = word(12)
        guard size > 0, size <= 8_000_000, 16 + size <= data.count, base <= data.count,
              let root = try JSONSerialization.jsonObject(with: data[16..<16+size]) as? [String: Any] else { throw SoundPackError.invalidArchive }
        var entries: [String: Entry] = [:]
        func walk(_ node: [String: Any], prefix: String, depth: Int) {
            guard depth < 30, let files = node["files"] as? [String: [String: Any]] else { return }
            for (name, item) in files {
                let path = prefix + name
                if item["files"] != nil { walk(item, prefix: path + "/", depth: depth + 1) }
                else if let offsetString = item["offset"] as? String, let offset = Int(offsetString), let size = item["size"] as? Int {
                    entries[path] = Entry(offset: offset, size: size)
                }
            }
        }
        walk(root, prefix: "", depth: 0)
        self.entries = entries
    }

    private func read(_ path: String) throws -> Data {
        guard let entry = entries[path], entry.offset >= 0, entry.size >= 0, entry.size <= 200_000_000,
              entry.offset <= data.count - base, entry.size <= data.count - base - entry.offset else { throw SoundPackError.invalidArchive }
        return data.subdata(in: base+entry.offset..<base+entry.offset+entry.size)
    }

    var packs: [InstalledMechvibesPack] {
        entries.keys.filter { $0.hasPrefix("src/audio/") && $0.hasSuffix("/config.json") }.compactMap { path in
            guard let raw = try? read(path), let definition = try? SoundPackDefinition(data: raw) else { return nil }
            return InstalledMechvibesPack(id: String(path.dropLast("/config.json".count)), name: definition.name)
        }.sorted { $0.name < $1.name }
    }

    func extract(_ pack: InstalledMechvibesPack, to directory: URL) throws {
        let config = try read(pack.id + "/config.json")
        let definition = try SoundPackDefinition(data: config)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var size = 0
        for file in definition.files {
            try SoundPackDefinition.validatePath(file)
            let path = pack.id + "/" + file.replacingOccurrences(of: "./", with: "")
            let content = try read(path)
            size += content.count
            guard size <= 200_000_000 else { throw SoundPackError.tooLarge }
            let target = directory.appendingPathComponent(file)
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try content.write(to: target)
        }
        try config.write(to: directory.appendingPathComponent("config.json"))
    }
}
