import Combine
import Foundation
import Testing
@testable import KeyTrail

@MainActor
struct VolumeControlTests {
    @Test func continuousSliderUpdatesPublishOncePersistAndSurviveRelaunch() throws {
        let suite = "KeyTrialVolumeTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "soundPackBuiltin")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let sound = KeySoundEngine(directory: directory, defaults: defaults)
        var published: [Double] = []
        let observation = sound.$volume.dropFirst().sink { published.append($0) }
        defer { observation.cancel() }
        // Repeated sweeps exercise the same setter as pointer dragging and keyboard input.
        let sweep = [0.1, 0.9, 0, 1, 0.25]
        let values = Array(repeating: sweep, count: 200).flatMap { $0 }
        for value in values { sound.setVolume(value) }
        #expect(published == values)
        #expect(sound.volume == 0.25)
        #expect(defaults.double(forKey: "soundVolume") == 0.25)
        sound.setVolume(0.25)
        #expect(published.count == values.count)
        let restored = KeySoundEngine(directory: directory, defaults: defaults)
        #expect(restored.volume == 0.25)
        #expect(restored.selectedID == "soft")
        #expect(!restored.enabled)
    }

    @Test func invalidValuesNeverReachTheDisplayPersistenceOrAudioOutput() throws {
        let suite = "KeyTrialVolumeBounds-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "soundPackBuiltin")
        defaults.set(2.0, forKey: "soundVolume")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let sound = KeySoundEngine(directory: directory, defaults: defaults)
        #expect(sound.volume == 1)
        for (input, expected) in [(-2.0, 0.0), (2, 1), (.nan, 0), (.infinity, 0), (-.infinity, 0)] {
            sound.setVolume(input)
            #expect(sound.volume == expected)
            #expect(defaults.double(forKey: "soundVolume") == expected)
        }
    }
}
