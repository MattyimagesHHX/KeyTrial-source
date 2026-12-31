import AVFoundation
import Foundation
import Testing
@testable import KeyTrail

struct HistoryAndSoundTests {
    private var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return result
    }
    private func date(_ id: String) -> Date { ActivityLedger.date(for: id, calendar: calendar)! }

    @Test func yearLastYearAndAllUseAllRetainedRecords() {
        var ledger = ActivityLedger()
        for id in ["2023-06-01", "2025-01-01", "2025-12-01", "2026-11-14"] {
            ledger.record(at: date(id), calendar: calendar)
        }
        let today = date("2026-11-14")
        #expect(ledger.history(.week, ending: today, calendar: calendar).total == 1)
        #expect(ledger.history(.year, ending: today, calendar: calendar).total == 2)
        #expect(ledger.history(.lastYear, ending: today, calendar: calendar).total == 2)
        let all = ledger.history(.all, ending: today, calendar: calendar)
        #expect(all.total == 4)
        #expect(all.total == ledger.allTimeTotal)
        #expect(all.startID == "2023-06-01")
        #expect(all.buckets.reduce(0) { $0 + $1.total } == 4)
        #expect(ledger.history(.lastYear, ending: today, calendar: calendar).endID == "2025-12-31")
    }

    @Test func emptyLongHistoryKeepsZeroCountsWithoutInventedData() {
        let ledger = ActivityLedger()
        for range in HistoryRange.allCases {
            let summary = ledger.history(range, ending: date("2026-11-14"), calendar: calendar)
            #expect(summary.total == 0)
            #expect(summary.buckets.allSatisfy { $0.total == 0 })
            #expect(!summary.buckets.isEmpty)
        }
    }

    @Test func legacyDurationAndModernEndTimeHaveSameSampleLength() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800)!
        buffer.frameLength = 4800
        for channel in 0..<2 {
            for frame in 0..<4800 { buffer.floatChannelData![channel][frame] = sin(Float(frame) * 0.04) * 0.2 }
        }
        var file: AVAudioFile? = try AVAudioFile(forWriting: folder.appendingPathComponent("sound.wav"), settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsNonInterleaved: false
        ])
        try file!.write(from: buffer)
        file = nil // Finalize the WAV header before the reader opens it.
        let v1 = #"{"name":"V1","key_define_type":"single","sound":"sound.wav","defines":{"30":[10,20]}}"#
        try Data(v1.utf8).write(to: folder.appendingPathComponent("config.json"))
        let legacy = try SoundPackLoader.load(directory: folder)
        let v1Clip = try #require(legacy.definition?.choices(for: 0, keyUp: false).first)
        #expect(legacy.buffers[v1Clip]?.frameLength == 960)
        let v2 = #"{"name":"V2","author":"Tester","audio_file":"sound.wav","definitions":{"KeyA":{"timing":[[10,30],[30,40]]}}}"#
        try Data(v2.utf8).write(to: folder.appendingPathComponent("config.json"))
        let modern = try SoundPackLoader.load(directory: folder)
        let v2Clip = try #require(modern.definition?.choices(for: 0, keyUp: false).first)
        let release = try #require(modern.definition?.choices(for: 0, keyUp: true).first)
        #expect(modern.buffers[v2Clip]?.frameLength == legacy.buffers[v1Clip]?.frameLength)
        #expect(modern.buffers[release]?.frameLength == 480)
    }

    @Test func legacyMultiPackRandomVariantsAndKeyReleaseResolve() throws {
        let data = Data(#"{"name":"Travel","key_define_type":"multi","sound":"press/GENERIC_R{0-4}.mp3","soundup":"release/GENERIC.mp3","defines":{"28":"press/ENTER.mp3","28-up":"release/ENTER.mp3"}}"#.utf8)
        let pack = try SoundPackDefinition(data: data)
        #expect(pack.choices(for: 0, keyUp: false).count == 5)
        #expect(pack.choices(for: 36, keyUp: false).first?.file == "press/ENTER.mp3")
        #expect(pack.choices(for: 36, keyUp: true).first?.file == "release/ENTER.mp3")
        #expect(pack.choices(for: 0, keyUp: true).first?.file == "release/GENERIC.mp3")
    }

    @Test func soundpackCannotReferenceFilesOutsideSelectedFolder() throws {
        for path in ["../private.wav", "/tmp/private.wav", "nested/../../private.wav", "C:\\private.wav"] {
            #expect(throws: (any Error).self) { try SoundPackDefinition.validatePath(path) }
        }
        let malformed = Data(#"{"name":"Bad","sound":"sound.wav","defines":{"30":[0,-10]}}"#.utf8)
        #expect(throws: (any Error).self) { try SoundPackDefinition(data: malformed) }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"name":"Outside","sound":"sound.wav","defines":{"30":[0,10]}}"#.utf8).write(to: folder.appendingPathComponent("config.json"))
        try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("sound.wav"), withDestinationURL: URL(fileURLWithPath: "/tmp/outside.wav"))
        #expect(throws: (any Error).self) { try SoundPackLoader.load(directory: folder) }
    }

    @Test(.enabled(if: FileManager.default.fileExists(atPath: "/Applications/Mechvibes.app/Contents/Resources/app.asar")))
    func installedMechvibesMP3PackCanBeImportedWithoutChangingOriginal() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let archive = try MechvibesArchive()
        let pack = try #require(archive.packs.first { $0.id.hasSuffix("/turquoise") })
        try archive.extract(pack, to: folder)
        let loaded = try SoundPackLoader.load(directory: folder)
        #expect(loaded.definition?.name == pack.name)
        #expect(loaded.buffers.count > 5)
        #expect(loaded.buffers.values.allSatisfy { $0.frameLength > 0 })
    }

    @Test(.enabled(if: FileManager.default.fileExists(atPath: "/Applications/Mechvibes.app/Contents/Resources/app.asar")
                   && FileManager.default.isExecutableFile(atPath: "/opt/homebrew/bin/ffmpeg")))
    func installedMechvibesOGGPackIsDecodedBeforeTyping() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let archive = try MechvibesArchive()
        let pack = try #require(archive.packs.first { $0.id.hasSuffix("/topre-purple-hybrid-pbt") })
        try archive.extract(pack, to: folder)
        let loaded = try SoundPackLoader.load(directory: folder)
        #expect(loaded.buffers.count > 50)
        let a = try #require(loaded.definition?.choices(for: 0, keyUp: false).first)
        #expect(loaded.buffers[a]!.frameLength > 0)
    }
}
