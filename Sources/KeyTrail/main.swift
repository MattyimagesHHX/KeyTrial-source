import AppKit
import Combine
import SwiftUI

extension Notification.Name { static let keyTrialRestart = Notification.Name("KeyTrialRestart") }

@MainActor
final class KeyTrialDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var store: ActivityStore!
    private var monitor: KeyboardMonitor!
    private var sound: KeySoundEngine!
    private let navigation = NavigationState()
    private var item: NSStatusItem!
    private var window: NSWindow!
    private var subscriptions: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let url = Bundle.main.url(forResource: "KeyTrial", withExtension: "png"), let image = NSImage(contentsOf: url) {
            NSApp.applicationIconImage = image
        }
        store = ActivityStore()
        sound = KeySoundEngine(directory: store.fileURL.deletingLastPathComponent())
        monitor = KeyboardMonitor(store: store, sound: sound)
        let content = CompactView(store: store, monitor: monitor, sound: sound, navigation: navigation,
                                  quit: { [weak self] in self?.requestQuit() })
        let host = NSHostingController(rootView: content)
        host.sizingOptions = []
        window = NSWindow(contentRect: NSRect(origin: .zero, size: CompactLayout.contentSize),
                          styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "KeyTrial"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        window.contentViewController = host
        window.delegate = self
        window.setFrameAutosaveName("KeyTrialMainWindow")
        window.setContentSize(CompactLayout.contentSize)
        window.contentMinSize = CompactLayout.contentSize
        window.contentMaxSize = CompactLayout.contentSize
        window.center()
        NotificationCenter.default.addObserver(self, selector: #selector(restartApplication), name: .keyTrialRestart, object: nil)
        createMenu()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "KeyTrial，键盘敲击次数")
        item.button?.image?.isTemplate = true
        item.button?.imagePosition = .imageLeading
        item.button?.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        item.button?.target = self
        item.button?.action = #selector(toggleWindow)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        store.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.updateMenu() }.store(in: &subscriptions)
        monitor.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.updateMenu() }.store(in: &subscriptions)
        store.$isPaused.dropFirst().sink { [weak self] paused in if paused { self?.sound.sleep() } else { self?.sound.resume() } }.store(in: &subscriptions)
        NotificationCenter.default.addObserver(self, selector: #selector(becameActive), name: NSApplication.didBecomeActiveNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        updateMenu()
        let event = NSAppleEventManager.shared().currentAppleEvent
        let loginLaunch = event?.eventID == kAEOpenApplication && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !loginLaunch { showWindow() }
    }

    private func createMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let menu = NSMenu(title: "KeyTrial")
        func entry(_ title: String, _ action: Selector, key: String = "") {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            menu.addItem(item)
        }
        entry("关于 KeyTrial…", #selector(showAbout))
        entry("设置…", #selector(showSettings), key: ",")
        menu.addItem(.separator())
        entry("关闭窗口，继续后台统计", #selector(closeWindow), key: "w")
        menu.addItem(withTitle: "隐藏 KeyTrial", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        menu.addItem(.separator())
        entry("退出 KeyTrial…", #selector(requestQuit), key: "q")
        appItem.submenu = menu
        main.addItem(appItem)
        let windowsItem = NSMenuItem(title: "窗口", action: nil, keyEquivalent: "")
        let windows = NSMenu(title: "窗口")
        windows.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        let show = NSMenuItem(title: "显示 KeyTrial", action: #selector(showWindow), keyEquivalent: "0")
        show.target = self
        windows.addItem(show)
        windowsItem.submenu = windows
        main.addItem(windowsItem)
        NSApp.mainMenu = main
        NSApp.windowsMenu = windows
    }

    private func updateMenu() {
        guard store != nil, item != nil else { return }
        item.button?.title = store.showMenuCount ? " \(formatMenuBarCompactNumber(store.displayCount))" : ""
        let state = monitor.status != .listening ? "等待输入监控授权" : store.isPaused ? "已暂停" : "后台统计中"
        item.button?.toolTip = "KeyTrial · 今日 \(store.today.total.formatted()) 次 · 累计 \(store.ledger.allTimeTotal.formatted()) 次 · \(state)"
        item.button?.appearsDisabled = store.isPaused || monitor.status != .listening
        item.button?.setAccessibilityLabel("KeyTrial，\(store.countScope.rawValue) \(store.displayCount.formatted()) 次，\(state)")
    }

    @objc private func toggleWindow() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            func add(_ title: String, _ action: Selector) {
                let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
                entry.target = self; menu.addItem(entry)
            }
            add("打开 KeyTrial", #selector(showWindow))
            add(store.isPaused ? "继续统计" : "暂停统计", #selector(togglePause))
            add("设置…", #selector(showSettings))
            add("关于与致谢…", #selector(showAbout))
            menu.addItem(.separator())
            add("退出 KeyTrial…", #selector(requestQuit))
            if let button = item.button { menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY), in: button) }
        } else if window.isVisible { window.orderOut(nil); store.flush() }
        else { showWindow() }
    }

    @objc private func showWindow() {
        store.tick(); monitor.refresh()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    @objc private func closeWindow() { window.performClose(nil) }
    @objc private func showSettings() { navigation.go(to: .settings); showWindow() }
    @objc private func showAbout() { navigation.go(to: .about); showWindow() }
    @objc private func togglePause() { store.isPaused.toggle(); store.flush() }
    @objc private func requestQuit() {
        let alert = NSAlert()
        alert.messageText = "退出后将停止计数"
        alert.informativeText = "如果只是想收起界面，请选择「留在后台」。关闭窗口后仍会计数，点击 Dock 或菜单栏图标即可返回。"
        alert.addButton(withTitle: "留在后台")
        alert.addButton(withTitle: "退出 KeyTrial")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertSecondButtonReturn { NSApp.terminate(nil) }
    }
    @objc private func restartApplication() {
        store.flush(); monitor.stop(); sound.sleep()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { [weak self] app, error in
            Task { @MainActor [weak self] in
                if app != nil { NSApp.terminate(nil) }
                else {
                    self?.monitor.refresh(); self?.sound.resume()
                    self?.store.message = "重启未完成，请退出后重新打开 KeyTrial。"
                }
            }
        }
    }
    @objc private func becameActive() { monitor.refresh(); store.refreshLoginStatus() }
    @objc private func willSleep() { store.flush(); sound.sleep() }
    @objc private func didWake() { monitor.refresh(); store.tick(); if !store.isPaused { sound.resume() } }
    func windowWillClose(_ notification: Notification) { store.flush() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showWindow(); return true }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ notification: Notification) { monitor.shutdown(); sound.sleep(); store.flush() }
}

let application = NSApplication.shared
let delegate = KeyTrialDelegate()
application.delegate = delegate
application.setActivationPolicy(.regular)
application.run()
