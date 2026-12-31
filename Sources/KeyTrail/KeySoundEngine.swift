import AppKit
import AVFoundation

// Buffers are prepared off the main thread and remain immutable after publication.
final class PreparedSoundPack: @unchecked Sendable {
    let definition: SoundPackDefinition?
    let buffers: [SoundClip: AVAudioPCMBuffer]
    let builtin: AVAudioPCMBuffer?
    init(definition: SoundPackDefinition, buffers: [SoundClip: AVAudioPCMBuffer]) {
        self.definition = definition; self.buffers = buffers; builtin = nil
    }
    init(builtin: AVAudioPCMBuffer) { self.builtin = builtin; definition = nil; buffers = [:] }
}

private final class ConverterInput: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
    private let lock = NSLock()
    private var provided = false
    init(_ buffer: AVAudioPCMBuffer) { self.buffer = buffer }
    func next(_ status: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioPCMBuffer? {
        lock.lock()
        defer { lock.unlock() }
        if provided { status.pointee = .endOfStream; return nil }
        provided = true
        status.pointee = .haveData
        return buffer
    }
}

enum SoundPackLoader {
    static let sampleRate = 48_000.0
    static var format: AVAudioFormat { AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)! }

    static func load(directory: URL) throws -> PreparedSoundPack {
        let definition = try SoundPackDefinition(data: Data(contentsOf: directory.appendingPathComponent("config.json")))
        var files: [String: AVAudioPCMBuffer] = [:]
        var decodedFrames: UInt64 = 0
        for path in definition.files {
            let url = directory.appendingPathComponent(path).resolvingSymlinksInPath().standardizedFileURL
            guard url.path.hasPrefix(directory.resolvingSymlinksInPath().standardizedFileURL.path + "/") else { throw SoundPackError.unsafePath }
            let buffer = try decode(url)
            decodedFrames += UInt64(buffer.frameLength)
            guard decodedFrames <= 30_000_000 else { throw SoundPackError.tooLarge }
            files[path] = buffer
        }
        var buffers: [SoundClip: AVAudioPCMBuffer] = [:]
        var frames = 0
        let allClips = Set(definition.clips.values.flatMap { $0 } + definition.fallback + definition.releaseFallback)
        for clip in allClips {
            guard let source = files[clip.file] else { throw SoundPackError.missingAudio }
            let startDouble = clip.startMS * sampleRate / 1000
            guard startDouble.isFinite, startDouble >= 0, startDouble < Double(source.frameLength) else { throw SoundPackError.invalidConfig }
            let start = Int(startDouble)
            let requested = min((clip.durationMS ?? 2000) * sampleRate / 1000, sampleRate * 2)
            guard requested.isFinite, requested > 0 else { throw SoundPackError.invalidConfig }
            let length = min(Int(requested), Int(source.frameLength) - start)
            frames += length
            guard frames <= 15_000_000 else { throw SoundPackError.tooLarge }
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length))!
            buffer.frameLength = AVAudioFrameCount(length)
            for channel in 0..<2 {
                buffer.floatChannelData![channel].update(from: source.floatChannelData![channel].advanced(by: start), count: length)
            }
            // A tiny edge fade avoids cutting a sample at a nonzero crossing.
            for index in 0..<min(96, length / 2) {
                let gain = Float(index) / 96
                for channel in 0..<2 {
                    buffer.floatChannelData![channel][index] *= gain
                    buffer.floatChannelData![channel][length - 1 - index] *= gain
                }
            }
            buffers[clip] = buffer
        }
        guard !buffers.isEmpty else { throw SoundPackError.missingAudio }
        return PreparedSoundPack(definition: definition, buffers: buffers)
    }

    private static func decode(_ url: URL) throws -> AVAudioPCMBuffer {
        guard FileManager.default.fileExists(atPath: url.path) else { throw SoundPackError.missingAudio }
        var source = url
        var temporary: URL?
        defer { if let temporary { try? FileManager.default.removeItem(at: temporary) } }
        if url.pathExtension.lowercased() == "ogg" {
            guard let binary = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"].first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { throw SoundPackError.unsupportedAudio }
            let target = FileManager.default.temporaryDirectory.appendingPathComponent("KeyTrail-\(UUID().uuidString).wav")
            temporary = target
            let process = Process()
            process.executableURL = URL(fileURLWithPath: binary)
            process.arguments = ["-nostdin", "-v", "error", "-y", "-i", url.path, "-t", "300", "-ac", "2", "-ar", "48000", target.path]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { throw SoundPackError.unsupportedAudio }
            source = target
        }
        let file: AVAudioFile
        do { file = try AVAudioFile(forReading: source, commonFormat: .pcmFormatFloat32, interleaved: false) }
        catch { throw SoundPackError.unsupportedAudio }
        guard file.length > 0, Double(file.length) / file.processingFormat.sampleRate <= 301 else { throw SoundPackError.tooLarge }
        let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: input)
        if file.processingFormat == format { return input }
        guard let converter = AVAudioConverter(from: file.processingFormat, to: format) else { throw SoundPackError.unsupportedAudio }
        let capacity = AVAudioFrameCount(Double(input.frameLength) * sampleRate / file.processingFormat.sampleRate) + 512
        let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity)!
        let inputProvider = ConverterInput(input)
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, state in
            inputProvider.next(state)
        }
        guard status != .error, output.frameLength > 0, error == nil else { throw SoundPackError.unsupportedAudio }
        return output
    }

    static func builtin() -> PreparedSoundPack {
        let frames = 1920
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))!
        buffer.frameLength = AVAudioFrameCount(frames)
        var random: UInt32 = 12345
        var smoothed: Float = 0
        for frame in 0..<frames {
            random = 1664525 &* random &+ 1013904223
            let noise = Float(random & 65535) / 32768 - 1
            smoothed = smoothed * 0.4 + noise * 0.6
            let time = Float(frame) / Float(sampleRate)
            let envelope = exp(-time * 170) * min(Float(frame) / 32, 1)
            let sample = (smoothed * 0.32 + sin(time * 2 * .pi * 240) * 0.25) * envelope
            for channel in 0..<2 { buffer.floatChannelData![channel][frame] = sample }
        }
        return PreparedSoundPack(builtin: buffer)
    }

    static func copyPack(from source: URL, to target: URL) throws {
        let definition = try SoundPackDefinition(data: Data(contentsOf: source.appendingPathComponent("config.json")))
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        var bytes = 0
        for path in definition.files {
            let original = source.appendingPathComponent(path).resolvingSymlinksInPath().standardizedFileURL
            guard original.path.hasPrefix(source.resolvingSymlinksInPath().standardizedFileURL.path + "/") else { throw SoundPackError.unsafePath }
            let attrs = try original.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard attrs.isRegularFile == true else { throw SoundPackError.unsafePath }
            bytes += attrs.fileSize ?? 0
            guard bytes <= 200_000_000 else { throw SoundPackError.tooLarge }
            let destination = target.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: original, to: destination)
        }
        try FileManager.default.copyItem(at: source.appendingPathComponent("config.json"), to: target.appendingPathComponent("config.json"))
    }
}

struct BundledSound: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let detail: String
    static let all: [BundledSound] = [
        .init(id: "black", name: "黑轴", detail: "沉稳扎实"),
        .init(id: "brown", name: "茶轴", detail: "轻巧段落"),
        .init(id: "blue", name: "青轴", detail: "清脆有声"),
        .init(id: "red", name: "红轴", detail: "柔和顺滑")
    ]
    static var root: URL? { Bundle.main.resourceURL?.appendingPathComponent("Sounds", isDirectory: true) }
}

@MainActor
final class KeySoundEngine: ObservableObject {
    @Published var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: "soundEnabled")
            if enabled { resume() } else { sleep() }
        }
    }
    @Published private(set) var volume: Double
    @Published private(set) var name = "黑轴"
    @Published private(set) var author = "Hải Nguyễn"
    @Published private(set) var selectedID: String?
    @Published private(set) var loading = false
    @Published private(set) var feedback = ""
    @Published private(set) var playbackPulse = 0
    @Published var error: String?
    private let defaults: UserDefaults
    private let directory: URL
    private let bundledRoot: URL?
    private var prepared: PreparedSoundPack?
    private var pressed: Set<UInt16> = []
    private var loadGeneration = 0
    private var lastPulse = 0.0
    private var previewAfterLoad = false
    private lazy var output = NativeAudioOutput { [weak self] message in
        Task { @MainActor [weak self] in self?.error = message; self?.enabled = false }
    }

    init(directory: URL, defaults: UserDefaults = .standard, bundledRoot: URL? = BundledSound.root) {
        self.directory = directory.appendingPathComponent("SoundPacks", isDirectory: true)
        self.defaults = defaults
        self.bundledRoot = bundledRoot
        enabled = defaults.bool(forKey: "soundEnabled")
        volume = Self.normalizedVolume(defaults.object(forKey: "soundVolume") as? Double
            ?? (defaults.object(forKey: "soundPackName") == nil ? 0.4 : 0.25))
        loadSaved()
    }

    func setVolume(_ value: Double) {
        let normalized = Self.normalizedVolume(value)
        guard normalized != volume else { return }
        // Assign once: writing back inside a @Published didSet re-enters its setter.
        volume = normalized
        defaults.set(normalized, forKey: "soundVolume")
        output.setVolume(normalized)
    }

    private static func normalizedVolume(_ value: Double) -> Double {
        value.isFinite ? min(max(value, 0), 1) : 0
    }

    func select(_ preset: BundledSound, preview: Bool = true) {
        guard let bundledRoot else { error = "安装包缺少内置音效，请重新安装 KeyTrial。"; return }
        selectedID = preset.id
        name = preset.name
        author = "Hải Nguyễn"
        defaults.set(preset.id, forKey: "bundledSoundPack")
        defaults.removeObject(forKey: "soundPackBuiltin")
        // Keep any old imported files for the user's own use; only change the selection.
        defaults.removeObject(forKey: "soundPackFolder")
        defaults.set(name, forKey: "soundPackName")
        defaults.set(author, forKey: "soundPackAuthor")
        load(bundledRoot.appendingPathComponent(preset.id), preview: preview)
    }

    func useBuiltin() {
        loadGeneration += 1
        loading = false
        sleep()
        prepared = SoundPackLoader.builtin()
        selectedID = "soft"; name = "轻触"; author = "KeyTrial"
        defaults.set(true, forKey: "soundPackBuiltin")
        defaults.removeObject(forKey: "soundPackFolder")
        defaults.removeObject(forKey: "bundledSoundPack")
        resume()
        preview()
    }

    private func loadSaved() {
        if let id = defaults.string(forKey: "bundledSoundPack"), let preset = BundledSound.all.first(where: { $0.id == id }) {
            select(preset, preview: false)
        } else if let folder = defaults.string(forKey: "soundPackFolder") {
            let oldName = defaults.string(forKey: "soundPackName") ?? "自定义音效"
            if let preset = BundledSound.all.first(where: { oldName.localizedCaseInsensitiveContains("CherryMX \($0.id)") && oldName.contains("ABS") }) {
                select(preset, preview: false)
            } else {
                name = oldName
                author = defaults.string(forKey: "soundPackAuthor") ?? "自定义音效"
                load(directory.appendingPathComponent(folder), preview: false)
            }
        } else if defaults.bool(forKey: "soundPackBuiltin") {
            prepared = SoundPackLoader.builtin(); selectedID = "soft"; name = "轻触"; author = "KeyTrial"; resume()
        } else { select(BundledSound.all[0], preview: false) }
    }

    func importFolder() {
        let panel = NSOpenPanel()
        panel.title = "导入键盘音效包"
        panel.message = "选择包含 config.json 与音频的文件夹。推荐 WAV / MP3 格式；ZIP 请先解压。"
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        guard panel.runModal() == .OK, let source = panel.url else { return }
        let target = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        loadGeneration += 1
        let generation = loadGeneration
        loading = true; error = nil
        Task {
            do {
                let loaded = try await Task.detached(priority: .userInitiated) {
                    do {
                        try SoundPackLoader.copyPack(from: source, to: target)
                        return try SoundPackLoader.load(directory: target)
                    } catch { try? FileManager.default.removeItem(at: target); throw error }
                }.value
                guard generation == loadGeneration else { return }
                selectedID = nil
                defaults.removeObject(forKey: "bundledSoundPack")
                defaults.removeObject(forKey: "soundPackBuiltin")
                defaults.set(target.lastPathComponent, forKey: "soundPackFolder")
                apply(loaded, preview: true)
            } catch {
                guard generation == loadGeneration else { return }
                self.error = error.localizedDescription
                loading = false
            }
        }
    }

    private func load(_ url: URL, preview: Bool) {
        loadGeneration += 1
        let generation = loadGeneration
        loading = true; error = nil
        Task {
            do {
                let loaded = try await Task.detached(priority: .userInitiated) { try SoundPackLoader.load(directory: url) }.value
                guard generation == loadGeneration else { return }
                apply(loaded, preview: preview)
            } catch {
                guard generation == loadGeneration else { return }
                self.error = "音效包加载失败：\(error.localizedDescription)"
                loading = false
                enabled = false
            }
        }
    }

    private func apply(_ pack: PreparedSoundPack, preview shouldPreview: Bool) {
        sleep()
        prepared = pack
        name = pack.definition?.name ?? "轻触"
        author = pack.definition?.author ?? "KeyTrial"
        defaults.set(name, forKey: "soundPackName")
        defaults.set(author, forKey: "soundPackAuthor")
        loading = false
        resume()
        feedback = "已切换 · \(name)"
        if shouldPreview || previewAfterLoad { previewAfterLoad = false; preview() }
    }

    func handle(keyCode: UInt16, keyUp: Bool, isRepeat: Bool) {
        guard enabled, !loading, !isRepeat else { return }
        if keyUp { guard pressed.remove(keyCode) != nil else { return } }
        else { pressed.insert(keyCode) }
        play(keyCode: keyCode, keyUp: keyUp)
    }

    private func play(keyCode: UInt16, keyUp: Bool) {
        guard let prepared else { return }
        let buffer = prepared.builtin.flatMap { keyUp ? nil : $0 }
            ?? prepared.definition?.choices(for: keyCode, keyUp: keyUp).randomElement().flatMap { prepared.buffers[$0] }
        if let buffer {
            output.play(buffer, volume: volume)
            let now = ProcessInfo.processInfo.systemUptime
            if !keyUp && now - lastPulse > 0.05 { playbackPulse &+= 1; lastPulse = now }
        }
    }

    func preview() {
        guard !loading else { previewAfterLoad = true; return }
        play(keyCode: 0, keyUp: false)
        let generation = loadGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.075) { [weak self] in
            guard let self, generation == self.loadGeneration else { return }
            self.play(keyCode: 0, keyUp: true)
        }
        feedback = volume == 0 ? "音量为零，调高后试听" : "正在试听 · \(name)"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, generation == self.loadGeneration else { return }
            self.feedback = self.volume == 0 ? "音量为零，调高后试听" : "已选择 · \(self.name)"
        }
    }

    func resume() { if enabled, prepared != nil { output.activate(volume: volume) } }
    func sleep() { output.stop(); pressed.removeAll() }
    func resetPressed() { pressed.removeAll() }
}
