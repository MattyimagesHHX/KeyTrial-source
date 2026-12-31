import AppKit
import Carbon
import CoreGraphics
import Combine

@MainActor
final class KeyboardMonitor: ObservableObject {
    enum Status: Equatable { case permissionNeeded, listening, failed }
    @Published private(set) var status: Status = .permissionNeeded
    @Published private(set) var testEventCount = 0
    private var testing = false
    private var modifierKeys: Set<UInt16> = []
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var watchdog: Timer?
    private let store: ActivityStore
    private let sound: KeySoundEngine
    private var mousePreference: AnyCancellable?
    private var eventDeduplicator = InputEventDeduplicator()

    init(store: ActivityStore, sound: KeySoundEngine) {
        self.store = store
        self.sound = sound
        refresh()
        watchdog = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        watchdog?.tolerance = 3
        mousePreference = store.$trackMouse.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            self?.stop()
            self?.refresh()
        }
    }

    func requestAccess() {
        if !CGPreflightListenEventAccess() { _ = CGRequestListenEventAccess() }
        refresh()
        if status == .permissionNeeded { openPrivacySettings() }
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    func refresh() {
        store.setSecureInput(IsSecureEventInputEnabled())
        guard CGPreflightListenEventAccess() else {
            if tap != nil { stop() }
            setStatus(.permissionNeeded)
            return
        }
        if let tap {
            if !CGEvent.tapIsEnabled(tap: tap) { CGEvent.tapEnable(tap: tap, enable: true) }
            setStatus(.listening)
            return
        }
        start()
    }

    private func start() {
        var mask = (CGEventMask(1) << CGEventType.keyDown.rawValue) | (CGEventMask(1) << CGEventType.keyUp.rawValue) | (CGEventMask(1) << CGEventType.flagsChanged.rawValue)
        if store.trackMouse {
            for type in [CGEventType.leftMouseDown, .rightMouseDown, .otherMouseDown] { mask |= CGEventMask(1) << type.rawValue }
        }
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            // This tap's run-loop source is installed exclusively on the main run loop.
            MainActor.assumeIsolated {
                let monitor = Unmanaged<KeyboardMonitor>.fromOpaque(context).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let tap = monitor.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                } else if type == .flagsChanged {
                    monitor.receiveModifier(UInt16(clamping: event.getIntegerValueField(.keyboardEventKeycode)))
                } else if type == .keyDown || type == .keyUp || type == .leftMouseDown || type == .rightMouseDown || type == .otherMouseDown {
                    let keyboardEvent = type == .keyDown || type == .keyUp
                    let detail = event.getIntegerValueField(keyboardEvent ? .keyboardEventKeycode : .mouseEventButtonNumber)
                    if monitor.eventDeduplicator.shouldDrop(type: type.rawValue, detail: detail,
                        sourcePID: event.getIntegerValueField(.eventSourceUnixProcessID), eventTimestamp: event.timestamp,
                        flags: event.flags.rawValue, time: ProcessInfo.processInfo.systemUptime) { return }
                    if !keyboardEvent {
                        let button: MouseButton = type == .leftMouseDown ? .left : type == .rightMouseDown ? .right : detail == 2 ? .middle : .other
                        monitor.store.recordMouse(button)
                        return
                    }
                    let repeatEvent = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
                    let keyCode = UInt16(clamping: event.getIntegerValueField(.keyboardEventKeycode))
                    monitor.receive(keyCode: keyCode, keyUp: type == .keyUp, isRepeat: repeatEvent)
                }
            }
            return Unmanaged.passUnretained(event)
        }
        guard let created = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: mask, callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { setStatus(.failed); return }
        guard let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, created, 0) else {
            CFMachPortInvalidate(created)
            setStatus(.failed)
            return
        }
        tap = created
        source = runLoopSource
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: created, enable: true)
        setStatus(.listening)
    }

    private func receiveModifier(_ keyCode: UInt16) {
        // Modifier keys make a sound, but are not added to the typing count.
        let released = modifierKeys.remove(keyCode) != nil
        if !released { modifierKeys.insert(keyCode) }
        guard !store.isPaused else { return }
        sound.handle(keyCode: keyCode, keyUp: released, isRepeat: false)
    }

    private func receive(keyCode: UInt16, keyUp: Bool, isRepeat: Bool) {
        if !keyUp {
            store.record(isRepeat: isRepeat)
            if testing && !isRepeat { testEventCount += 1 }
        }
        if !store.isPaused { sound.handle(keyCode: keyCode, keyUp: keyUp, isRepeat: isRepeat) }
    }

    // A focused, text-free test surface works before permission is granted. The global
    // tap is the sole source when authorized, preventing double counts and double sound.
    func receiveLocalTest(_ event: NSEvent, keyUp: Bool) {
        guard status != .listening else { return }
        if !keyUp, !event.isARepeat { testEventCount += 1 }
        if !store.isPaused { sound.handle(keyCode: event.keyCode, keyUp: keyUp, isRepeat: event.isARepeat) }
        // Local audition is deliberately excluded from the activity ledger.
    }

    func receiveLocalModifier(_ keyCode: UInt16) { if status != .listening { receiveModifier(keyCode) } }

    func beginTest() { testEventCount = 0; testing = true; sound.resetPressed() }
    func endTest() { testing = false; sound.resetPressed() }

    private func setStatus(_ newStatus: Status) {
        if status != newStatus { status = newStatus }
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
        eventDeduplicator = InputEventDeduplicator()
        modifierKeys.removeAll()
        sound.resetPressed()
    }

    func shutdown() {
        watchdog?.invalidate()
        stop()
    }
}
