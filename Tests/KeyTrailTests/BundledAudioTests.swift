import AVFoundation
import Foundation
import Testing
@testable import KeyTrail

struct BundledAudioTests {
    private var sounds: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Resources/Sounds")
    }

    @Test func everyBundledPresetHasNativeAudiblePressReleaseAndUnmappedKeyFallback() throws {
        for preset in BundledSound.all {
            let pack = try SoundPackLoader.load(directory: sounds.appendingPathComponent(preset.id))
            let definition = try #require(pack.definition)
            #expect(definition.name == preset.name)
            #expect(definition.files.allSatisfy { $0.hasSuffix(".wav") })
            for keyCode: UInt16 in [0, 36, 49, 51, 123, 10, 255] {
                for keyUp in [false, true] {
                    let clip = try #require(definition.choices(for: keyCode, keyUp: keyUp).first)
                    let buffer = try #require(pack.buffers[clip])
                    #expect(buffer.frameLength > 100)
                    let peak = (0..<Int(buffer.frameLength)).map { abs(buffer.floatChannelData![0][$0]) }.max() ?? 0
                    #expect(peak > 0.01)
                    #expect(peak <= 1)
                }
            }
        }
    }

    private func render(_ graph: SoundVoiceGraph, buffer: AVAudioPCMBuffer, volume: Float) throws -> Double {
        graph.engine.mainMixerNode.outputVolume = volume
        if !graph.engine.isRunning { try graph.engine.start() }
        graph.schedule(buffer, volume: volume)
        let output = AVAudioPCMBuffer(pcmFormat: SoundPackLoader.format, frameCapacity: 1024)!
        var energy = 0.0
        for _ in 0..<20 {
            let status = try graph.engine.renderOffline(1024, to: output)
            guard status == .success else { continue }
            for index in 0..<Int(output.frameLength) {
                let sample = Double(output.floatChannelData![0][index])
                #expect(sample.isFinite)
                energy += sample * sample
            }
        }
        return energy
    }

    @Test func productionVoiceGraphRendersRealAudioAfterStopAndRestartAndHonorsVolume() throws {
        let graph = SoundVoiceGraph()
        try graph.engine.enableManualRenderingMode(.offline, format: SoundPackLoader.format, maximumFrameCount: 1024)
        defer { graph.stop() }
        let pack = try SoundPackLoader.load(directory: sounds.appendingPathComponent("black"))
        let clip = try #require(pack.definition?.choices(for: 0, keyUp: false).first)
        let buffer = try #require(pack.buffers[clip])
        let first = try render(graph, buffer: buffer, volume: 0.4)
        #expect(first > 0.001)
        graph.stop()
        let second = try render(graph, buffer: buffer, volume: 0.4)
        #expect(second > 0.001)
        graph.stop()
        let muted = try render(graph, buffer: buffer, volume: 0)
        #expect(muted < 0.000001)
    }

    @Test @MainActor func cleanInstallAndOldCherrySelectionLoadBundledAudioWithoutExternalApp() async throws {
        let name = "KeyTrialAudioTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let fresh = KeySoundEngine(directory: directory, defaults: defaults, bundledRoot: sounds)
        for _ in 0..<200 where fresh.loading { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!fresh.loading)
        #expect(fresh.error == nil)
        #expect(fresh.selectedID == "black")
        #expect(fresh.name == "黑轴")
        #expect(!fresh.enabled)
        defaults.removeObject(forKey: "bundledSoundPack")
        defaults.set("missing-old-folder", forKey: "soundPackFolder")
        defaults.set("CherryMX Black - ABS keycaps", forKey: "soundPackName")
        let migrated = KeySoundEngine(directory: directory, defaults: defaults, bundledRoot: sounds)
        for _ in 0..<200 where migrated.loading { try await Task.sleep(for: .milliseconds(10)) }
        #expect(migrated.error == nil)
        #expect(migrated.selectedID == "black")
        #expect(migrated.volume == 0.25)
        #expect(defaults.string(forKey: "soundPackFolder") == nil)
    }
}
