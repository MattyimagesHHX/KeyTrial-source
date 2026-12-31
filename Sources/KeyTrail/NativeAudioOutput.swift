import AVFoundation
import Foundation

// The same voice graph is used for device playback and the offline rendering test.
final class SoundVoiceGraph {
    let engine = AVAudioEngine()
    let players: [AVAudioPlayerNode]
    private var voice = 0

    init() {
        players = (0..<24).map { _ in AVAudioPlayerNode() }
        for player in players {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: SoundPackLoader.format)
        }
    }

    func schedule(_ buffer: AVAudioPCMBuffer, volume: Float) {
        engine.mainMixerNode.outputVolume = volume
        guard volume > 0 else { return }
        let player = players[voice % players.count]
        voice = (voice + 1) % players.count
        // Each stroke gets a separate voice, so rapid typing retains the sample tails.
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }
    }

    func stop() {
        players.forEach { $0.stop() }
        engine.stop()
        engine.reset()
    }
}

// All AVAudioEngine mutations run on this serial queue, outside the event tap and UI.
final class NativeAudioOutput: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.mattyimages.keytrial.audio", qos: .userInteractive)
    private var graph: SoundVoiceGraph?
    private var keepRunning = false
    private var volume: Float = 0.25
    private var previewGeneration = 0
    private var observer: NSObjectProtocol?
    private let reportError: @Sendable (String) -> Void

    init(reportError: @escaping @Sendable (String) -> Void) {
        self.reportError = reportError
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange,
                                                        object: nil, queue: nil) { [weak self] notification in
            let identity = notification.object.map { ObjectIdentifier($0 as AnyObject) }
            self?.queue.async { [weak self] in
                guard let self, identity == self.graph.map({ ObjectIdentifier($0.engine) }) else { return }
                self.graph?.stop()
                self.graph = nil
                if self.keepRunning { self.startIfNeeded() }
            }
        }
    }

    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    func activate(volume: Double) {
        queue.async { [self] in
            keepRunning = true
            self.volume = Float(volume)
            previewGeneration += 1
            startIfNeeded()
        }
    }

    func setVolume(_ value: Double) {
        queue.async { [self] in volume = Float(value); graph?.engine.mainMixerNode.outputVolume = volume }
    }

    func play(_ buffer: AVAudioPCMBuffer, volume: Double) {
        // Prepared buffers are immutable after loading and only read by the render thread.
        let immutable = SendableAudioBuffer(buffer)
        queue.async { [self] in
            self.volume = Float(volume)
            guard startIfNeeded() else { return }
            graph?.schedule(immutable.value, volume: self.volume)
            if !keepRunning {
                previewGeneration += 1
                let generation = previewGeneration
                queue.asyncAfter(deadline: .now() + 1) { [self] in
                    if !keepRunning && previewGeneration == generation { graph?.stop() }
                }
            }
        }
    }

    @discardableResult private func startIfNeeded() -> Bool {
        if graph == nil { graph = SoundVoiceGraph() }
        guard let graph else { return false }
        guard !graph.engine.isRunning else { return true }
        do {
            graph.engine.mainMixerNode.outputVolume = volume
            graph.engine.prepare()
            try graph.engine.start()
            return true
        } catch {
            reportError("音频输出无法启动：\(error.localizedDescription)")
            return false
        }
    }

    func stop() {
        queue.async { [self] in
            keepRunning = false
            previewGeneration += 1
            graph?.stop()
        }
    }
}

private struct SendableAudioBuffer: @unchecked Sendable {
    let value: AVAudioPCMBuffer
    init(_ value: AVAudioPCMBuffer) { self.value = value }
}
