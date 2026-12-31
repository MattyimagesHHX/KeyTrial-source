import AppKit
import Charts
import ServiceManagement
import SwiftUI

struct CompactView: View {
    @ObservedObject var store: ActivityStore
    @ObservedObject var monitor: KeyboardMonitor
    @ObservedObject var sound: KeySoundEngine
    @ObservedObject var navigation: NavigationState
    let quit: () -> Void
    @State private var showInfo = false
    @State private var testFocused = false
    @State private var testHovered = false
    @State private var previewAcknowledged = false
    @State private var previewGeneration = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 10) {
            header
            if let error = store.storageError {
                Text(error).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            ZStack(alignment: .top) {
                ScrollView(.vertical) {
                    pageContent.frame(maxWidth: .infinity, alignment: .topLeading).padding(.bottom, 3)
                }
                .scrollIndicators(.automatic)
                .id(navigation.page)
                .transition(pageTransition)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .animation(reduceMotion ? nil : .smooth(duration: 0.20, extraBounce: 0), value: navigation.page)
            footer
        }
        .padding(16)
        .frame(width: CompactLayout.width, height: CompactLayout.height)
        .background(Color(nsColor: .windowBackgroundColor))
        .foregroundStyle(.primary)
        .font(.system(size: 12))
        .tint(AppPalette.accent)
        .symbolEffectsRemoved(reduceMotion)
        .environment(\.locale, Locale(identifier: "zh_CN"))
        .onChange(of: navigation.page) { _, _ in
            testFocused = false; showInfo = false; previewAcknowledged = false; previewGeneration += 1
        }
        .alert("KeyTrial", isPresented: Binding(get: { store.message != nil }, set: { if !$0 { store.message = nil } })) {
            Button("好", role: .cancel) { store.message = nil }
        } message: { Text(store.message ?? "") }
        .alert("按键音", isPresented: Binding(get: { sound.error != nil }, set: { if !$0 { sound.error = nil } })) {
            Button("好", role: .cancel) { sound.error = nil }
        } message: { Text(sound.error ?? "") }
    }

    private var pageTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let forward = navigation.direction == .forward
        return .asymmetric(insertion: .opacity.combined(with: .offset(x: forward ? 12 : -12)),
                           removal: .opacity.combined(with: .offset(x: forward ? -8 : 8)))
    }

    @ViewBuilder private var pageContent: some View {
        switch navigation.page {
        case .today: today
        case .history: history
        case .sound: soundSettings
        case .settings: settings
        case .about: about
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Group {
                if navigation.previousPage != nil {
                    Button { navigation.back() } label: {
                        Label("返回", systemImage: "chevron.left").font(.system(size: 11)).fixedSize()
                    }
                    .buttonStyle(PressFeedbackStyle(compact: true))
                    .accessibilityLabel("返回\(navigation.previousPage?.title ?? "主页")")
                } else {
                    Image(systemName: "keyboard").font(.system(size: 17)).foregroundStyle(.secondary)
                }
            }.frame(width: 72, alignment: .leading)
            Text(navigation.page.title).font(.system(size: 13, weight: .semibold)).frame(maxWidth: .infinity)
            Group {
                if navigation.page == .today || navigation.page == .history {
                    Button { navigation.go(to: .settings) } label: {
                        Label("设置", systemImage: "gearshape").font(.system(size: 11)).fixedSize()
                    }.buttonStyle(PressFeedbackStyle(compact: true)).accessibilityLabel("设置")
                } else {
                    Button { navigation.go(to: .today) } label: {
                        Label("首页", systemImage: "house").font(.system(size: 11)).fixedSize()
                    }.buttonStyle(PressFeedbackStyle(compact: true)).accessibilityLabel("返回主页")
                }
            }.frame(width: 72, alignment: .trailing)
        }.frame(height: 36)
    }

    private var today: some View {
        VStack(spacing: 10) {
            VStack(spacing: 8) {
                HStack {
                    ChoiceStrip(options: CountScope.allCases, selection: $store.countScope, title: { $0.rawValue })
                        .frame(width: 144)
                    Spacer()
                    Text("键盘敲击").font(.system(size: 10)).foregroundStyle(.secondary)
                }
                Button {
                    navigation.metric = .keyboard
                    navigation.range = store.countScope == .today ? .today : .all
                    navigation.go(to: .history)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Text(store.displayCount.formatted()).font(.system(size: 46, weight: .medium, design: .rounded))
                                .monospacedDigit().minimumScaleFactor(0.5).lineLimit(1).accessibilityIdentifier("today-count")
                            Text("次").foregroundStyle(.secondary)
                            Spacer(minLength: 0)
                        }
                        HStack {
                            Label("查看\(store.countScope == .today ? "今天" : "全部")记录", systemImage: "chart.bar.xaxis")
                            Spacer()
                            Image(systemName: "chevron.right")
                        }.font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 106, alignment: .leading)
                }
                .buttonStyle(PressFeedbackStyle())
                .accessibilityLabel("\(store.countScope.rawValue) \(store.displayCount.formatted()) 次，查看历史记录")
            }
            captureControl
            soundEntry
            Button { navigation.metric = .keyboard; navigation.go(to: .history) } label: {
                ActionRowLabel(title: "历史记录", symbol: "chart.bar.xaxis")
            }.buttonStyle(PressFeedbackStyle())
            if store.trackMouse {
                Button {
                    navigation.metric = .mouse; navigation.range = .today; navigation.go(to: .history)
                } label: {
                    ActionRowLabel(title: "鼠标点击", symbol: "computermouse", detail: "\(store.displayMouseCount.formatted()) 次")
                }.buttonStyle(PressFeedbackStyle())
            }
        }
    }

    @ViewBuilder private var captureControl: some View {
        if monitor.status != .listening {
            Button { monitor.requestAccess() } label: {
                ActionRowLabel(title: "连接键盘", symbol: "keyboard.badge.eye", detail: "允许输入监控，开始统计与播放")
            }.buttonStyle(PressFeedbackStyle())
        } else {
            Toggle(isOn: Binding(get: { !store.isPaused }, set: { store.isPaused = !$0; store.flush() })) {
                HStack(spacing: 9) {
                    Circle().fill(store.isPaused ? Color.orange : store.isSecureInput ? Color.secondary : Color.green).frame(width: 6, height: 6)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("后台统计").font(.system(size: 12, weight: .medium))
                        Text(store.isPaused ? "已暂停，声音同步暂停" : store.isSecureInput ? "安全输入期间暂时不可用" : "已连接 · 关闭窗口仍会记录")
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                }
            }
            .toggleStyle(.switch).controlSize(.small).frame(maxWidth: .infinity).padding(.horizontal, 12).padding(.vertical, 8)
            .background(ControlFace())
            .accessibilityLabel("后台统计")
        }
    }

    private var soundEntry: some View {
        HStack(spacing: 8) {
            Button { navigation.go(to: .sound) } label: {
                ActionRowLabel(title: "按键音", symbol: "speaker.wave.2", detail: sound.loading ? "正在准备…" : "\(sound.name) · \(sound.enabled ? soundState : "选择音色与试敲")")
            }.buttonStyle(PressFeedbackStyle()).accessibilityLabel("按键音设置")
            Toggle("按键音", isOn: soundBinding).labelsHidden().toggleStyle(.switch).controlSize(.small)
                .padding(.horizontal, 8).frame(height: 50).background(ControlFace())
        }
    }

    private var history: some View {
        let summary = store.ledger.history(navigation.range, metric: navigation.metric, ending: store.now)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Menu {
                    ForEach(HistoryRange.allCases) { range in
                        Toggle(range.rawValue, isOn: Binding(get: { navigation.range == range }, set: { if $0 { navigation.range = range } }))
                    }
                } label: { Text(navigation.range.rawValue) }
                    .menuStyle(.borderedButton).controlSize(.regular).fixedSize()
                    .accessibilityLabel("历史时间范围")
                    .accessibilityValue(navigation.range.rawValue)
                Spacer()
                Button { store.exportCSV() } label: { Label("导出", systemImage: "square.and.arrow.up").font(.system(size: 11)) }
                    .buttonStyle(PressFeedbackStyle(compact: true)).help("导出全部历史 CSV")
            }
            if store.trackMouse || store.allMouseCount > 0 {
                ChoiceStrip(options: ActivityMetric.allCases, selection: $navigation.metric, title: { $0.rawValue })
            }
            VStack(alignment: .leading, spacing: 11) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(summary.total.formatted()).font(.system(size: 34, weight: .medium, design: .rounded)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                    Text("次").font(.system(size: 11)).foregroundStyle(.secondary)
                    Spacer()
                    Text(navigation.metric.rawValue).font(.system(size: 10)).foregroundStyle(.secondary)
                }
                historyChart(summary)
                Text("\(summary.startID) — \(summary.endID)").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            .padding(12).background(Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.09), lineWidth: 1))
            if navigation.metric == .mouse && navigation.range == .today {
                HStack {
                    ForEach(0..<4) { index in
                        VStack(spacing: 4) {
                            Text(["左键", "右键", "中键", "其他"][index]).font(.system(size: 10)).foregroundStyle(.secondary)
                            Text(store.today.mouseButtons[index].formatted()).monospacedDigit()
                        }.frame(maxWidth: .infinity)
                    }
                }
            }
            if navigation.range != .all {
                Button { navigation.range = .all } label: {
                    HStack {
                        Text("查看全部累计")
                        Spacer()
                        Text("\((navigation.metric == .keyboard ? store.ledger.allTimeTotal : store.allMouseCount).formatted()) 次").monospacedDigit()
                        Image(systemName: "chevron.right").font(.system(size: 9))
                    }.font(.system(size: 11)).frame(maxWidth: .infinity)
                }.buttonStyle(PressFeedbackStyle(compact: true))
            }
            if summary.unallocated > 0 {
                Text("含 \(summary.unallocated.formatted()) 次未分时导入记录。").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Text("只累计开始使用后及已导入的记录。").font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }

    private func historyChart(_ summary: HistorySummary) -> some View {
        Chart(Array(summary.buckets.enumerated()), id: \.element.id) { entry in
            BarMark(x: .value("日期", Double(entry.offset)), y: .value("次数", entry.element.total),
                    width: .fixed(max(2, min(18, 260 / CGFloat(max(summary.buckets.count, 1)) * 0.55))))
                .foregroundStyle(AppPalette.accent).cornerRadius(2)
                .accessibilityLabel(entry.element.id).accessibilityValue("\(entry.element.total) 次")
        }
        .chartYScale(domain: 0...Double(max(summary.buckets.map(\.total).max() ?? 0, 10)) * 1.12)
        .chartXScale(domain: -0.5...(Double(max(summary.buckets.count - 1, 0)) + 0.5))
        .chartXAxis {
            AxisMarks(values: axisIndices(summary.buckets.count)) { value in
                AxisValueLabel {
                    if let index = value.as(Int.self), summary.buckets.indices.contains(index) {
                        Text(summary.buckets[index].label).font(.system(size: 9))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(Color.primary.opacity(0.08))
                AxisValueLabel().font(.system(size: 9)).foregroundStyle(.secondary)
            }
        }
        .frame(height: 132)
        .overlay { if summary.total == 0 { Text("这段时间暂无记录").font(.system(size: 11)).foregroundStyle(.secondary).padding(8).background(.regularMaterial) } }
    }

    private func axisIndices(_ count: Int) -> [Int] {
        guard count > 0 else { return [] }
        let step = max(1, Int(ceil(Double(count) / 4)))
        return (0..<count).filter { $0 % step == 0 || $0 == count - 1 }
    }

    private var soundBinding: Binding<Bool> {
        Binding(get: { sound.enabled }, set: { sound.enabled = $0; if $0 { playPreview() } })
    }

    private var soundState: String {
        if !sound.enabled { return "已关闭" }
        if sound.loading { return "准备中" }
        if store.isPaused { return "随统计暂停" }
        if monitor.status != .listening { return "等待键盘授权" }
        if store.isSecureInput { return "安全输入中" }
        if sound.volume == 0 { return "已静音" }
        return "随键播放"
    }

    private var soundSettings: some View {
        VStack(spacing: 10) {
            Toggle(isOn: soundBinding) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("随键播放").font(.system(size: 12, weight: .medium))
                    Text(soundState).font(.system(size: 10)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.toggleStyle(.switch).controlSize(.small).frame(maxWidth: .infinity).padding(.horizontal, 12).padding(.vertical, 8).background(ControlFace())
                .accessibilityLabel("按键音")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                ForEach(BundledSound.all) { preset in
                    Button { sound.select(preset) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(preset.name).font(.system(size: 12, weight: .medium))
                                Text(preset.detail).font(.system(size: 10)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: sound.selectedID == preset.id ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(sound.selectedID == preset.id ? AppPalette.accent : Color.secondary.opacity(0.5))
                        }.frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(PressFeedbackStyle(compact: true, selected: sound.selectedID == preset.id))
                    .accessibilityLabel("\(preset.name)，\(preset.detail)")
                    .accessibilityValue(sound.selectedID == preset.id ? "已选择" : "未选择")
                }
            }.animation(reduceMotion ? nil : .smooth(duration: 0.18, extraBounce: 0), value: sound.selectedID)
            volumeControls
            keyboardTest
            if monitor.status != .listening {
                captureControl
                Button { NotificationCenter.default.post(name: .keyTrialRestart, object: nil) } label: {
                    Label("授权后重新启动", systemImage: "arrow.clockwise").font(.system(size: 11)).frame(maxWidth: .infinity)
                }.buttonStyle(PressFeedbackStyle(compact: true))
            }
        }
    }

    private var volumeControls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 7) {
                Button { sound.setVolume(sound.volume - 0.05); playPreview() } label: { Image(systemName: "minus").font(.system(size: 11)) }
                    .buttonStyle(PressFeedbackStyle(compact: true)).accessibilityLabel("减小音量")
                Slider(value: Binding(get: { sound.volume }, set: { sound.setVolume($0) }), in: 0...1) { editing in
                    if !editing { playPreview() }
                }.controlSize(.small).accessibilityLabel("音量")
                Button { sound.setVolume(sound.volume + 0.05); playPreview() } label: { Image(systemName: "plus").font(.system(size: 11)) }
                    .buttonStyle(PressFeedbackStyle(compact: true)).accessibilityLabel("增大音量")
                Menu {
                    ForEach([0, 25, 50, 75, 100], id: \.self) { percent in
                        Button(percent == 0 ? "静音" : "\(percent)%") { sound.setVolume(Double(percent) / 100); playPreview() }
                    }
                } label: { Text(sound.volume == 0 ? "静音" : "\(Int(sound.volume * 100))%") }
                    .menuStyle(.borderedButton).controlSize(.regular).fixedSize()
                    .accessibilityLabel("选择音量").accessibilityValue("\(Int(sound.volume * 100))%")
            }
            HStack {
                Button { playPreview() } label: {
                    Label(previewAcknowledged ? "已试听" : "试听", systemImage: "play.fill").font(.system(size: 11)).frame(width: 57)
                }.buttonStyle(PressFeedbackStyle(compact: true)).accessibilityLabel("试听按键音").disabled(sound.loading)
                Spacer()
                if sound.loading { ProgressView().controlSize(.mini) }
                Menu {
                    Button("轻触 · 合成音") { sound.useBuiltin() }
                    Button("导入音效包…") { sound.importFolder() }
                } label: { Text("更多音效") }
                    .menuStyle(.borderedButton).controlSize(.regular).fixedSize()
            }
        }.padding(.vertical, 2)
    }

    private var keyboardTest: some View {
        ZStack {
            ControlFace(pressed: testFocused, hovered: testHovered, selected: testFocused)
            VStack(spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: "keyboard").symbolEffect(.pulse, value: monitor.testEventCount)
                    Text(testFocused ? "已接收 \(monitor.testEventCount) 次敲击" : "点此试敲键盘")
                }.font(.system(size: 11, weight: .medium))
                Text(testFocused ? "Esc 结束 · 不保留文字" : "点击后敲几下，听听当前声音")
                    .font(.system(size: 10)).foregroundStyle(.secondary)
            }.allowsHitTesting(false).accessibilityHidden(true)
            KeyboardTestSurface(monitor: monitor, focused: { testFocused = $0 })
        }
        .frame(height: 58).onHover { testHovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: testFocused)
    }

    private func playPreview() {
        sound.preview(); previewAcknowledged = true; previewGeneration += 1
        let generation = previewGeneration
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            if generation == previewGeneration { previewAcknowledged = false }
        }
    }

    private var settings: some View {
        VStack(spacing: 10) {
            Button { navigation.go(to: .sound) } label: {
                ActionRowLabel(title: "按键音设置", symbol: "speaker.wave.2", detail: "\(sound.name) · \(soundState)")
            }.buttonStyle(PressFeedbackStyle())
            VStack(spacing: 0) {
                preference("菜单栏显示次数", binding: $store.showMenuCount)
                Divider().padding(.horizontal, 10)
                preference("统计鼠标点击", binding: $store.trackMouse)
                Divider().padding(.horizontal, 10)
                preference("长按连发计入次数", binding: $store.includeRepeats)
                Divider().padding(.horizontal, 10)
                preference("登录时启动", binding: Binding(get: { store.launchAtLogin || store.needsLoginApproval }, set: { store.setLaunchAtLogin($0) }))
            }.background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.10), lineWidth: 1))
            if store.needsLoginApproval {
                Button("在系统设置中允许登录启动") { SMAppService.openSystemSettingsLoginItems() }.buttonStyle(PressFeedbackStyle(compact: true))
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                settingsAction("键盘权限", symbol: "keyboard.badge.eye") {
                    if monitor.status == .listening { monitor.openPrivacySettings() } else { monitor.requestAccess() }
                }
                settingsAction("本地数据", symbol: "folder") { store.flush(); NSWorkspace.shared.open(store.fileURL.deletingLastPathComponent()) }
                settingsAction("导入历史", symbol: "square.and.arrow.down") { store.chooseHistoryFile() }
                settingsAction("导出记录", symbol: "square.and.arrow.up") { store.exportCSV() }
            }
            Button { navigation.go(to: .about) } label: {
                ActionRowLabel(title: "关于与致谢", symbol: "info.circle", detail: "KeyTrial \(appVersion)")
            }.buttonStyle(PressFeedbackStyle(compact: true))
            Button(action: quit) { Label("退出 KeyTrial…", systemImage: "power").font(.system(size: 11)).frame(maxWidth: .infinity) }
                .buttonStyle(PressFeedbackStyle(compact: true)).foregroundStyle(.secondary)
        }
    }

    private func preference(_ title: String, binding: Binding<Bool>) -> some View {
        Toggle(isOn: binding) { HStack { Text(title); Spacer(minLength: 8) } }
            .toggleStyle(.switch).controlSize(.small).font(.system(size: 11)).frame(maxWidth: .infinity)
            .padding(.horizontal, 12).frame(height: 35)
            .accessibilityLabel(title)
    }

    private func settingsAction(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.system(size: 11)).frame(maxWidth: .infinity, alignment: .leading)
        }.buttonStyle(PressFeedbackStyle(compact: true))
    }

    private var footer: some View {
        Button { showInfo.toggle(); store.hasSeenBackgroundNote = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "lock.shield")
                Text("本机保存 · 关闭窗口后继续运行")
                Spacer()
                Image(systemName: "info.circle")
            }.font(.system(size: 10)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
        }
        .buttonStyle(PressFeedbackStyle(compact: true)).accessibilityLabel("后台运行与隐私说明")
        .popover(isPresented: $showInfo) {
            VStack(alignment: .leading, spacing: 10) {
                Text("后台与隐私").font(.system(size: 13, weight: .semibold))
                Text("关闭窗口后，统计与按键音会继续运行。点击 Dock 或菜单栏图标即可返回；退出应用后停止。")
                Text("仅保存本机次数与时间分布，不记录输入文字，不上传。关闭按键音时音频引擎停止；开启时保持就绪。")
                Text("密码框等安全输入可能暂时无法监听；修饰键单独按下不计入次数。")
            }.font(.system(size: 11)).lineSpacing(3).padding(16).frame(width: 280)
        }
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(nsImage: appIcon).resizable().scaledToFit().frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text("KeyTrial").font(.system(size: 17, weight: .semibold))
                    Text("版本 \(appVersion) · 键盘次数与按键音").font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }.padding(.bottom, 2)
            resource("KeyStats · pipizhu", detail: "事件去重、数字格式 · MIT", url: "https://github.com/debugtheworldbot/keyStats")
            resource("TypingCounter · Joe NG", detail: "计数交互与历史格式参考", url: "https://github.com/Joe4NYC/TypingCounter")
            resource("Mechvibes · Hải Nguyễn", detail: "四套 Cherry MX 录音与音效格式 · MIT", url: "https://github.com/hainguyents13/mechvibes")
            resource("FFmpeg 项目贡献者", detail: "自定义 OGG 解码 · 本机可选工具", url: "https://ffmpeg.org/")
            HStack(spacing: 8) {
                documentButton("完整许可", resource: "THIRD_PARTY_NOTICES")
                documentButton("致谢名单", resource: "ACKNOWLEDGEMENTS")
            }
            HStack(spacing: 9) {
                if let url = Bundle.main.url(forResource: "TSSWatermark", withExtension: "png"), let image = NSImage(contentsOf: url) {
                    Image(nsImage: image).resizable().scaledToFit().frame(width: 30, height: 30)
                        .background(.white, in: RoundedRectangle(cornerRadius: 4)).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("TSS Mattyimages").font(.system(size: 11, weight: .medium))
                    Text("原始品牌素材 · Apple 系统框架与 SF Symbols").font(.system(size: 9)).foregroundStyle(.secondary)
                }
            }.padding(.top, 4)
        }
    }

    private var appIcon: NSImage {
        Bundle.main.url(forResource: "KeyTrial", withExtension: "png").flatMap(NSImage.init(contentsOf:)) ?? NSApp.applicationIconImage
    }
    private var appVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.5.0" }

    private func resource(_ title: String, detail: String, url: String) -> some View {
        Button { NSWorkspace.shared.open(URL(string: url)!) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 11, weight: .medium))
                    Text(detail).font(.system(size: 10)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 5)
                Image(systemName: "arrow.up.right").font(.system(size: 10)).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.buttonStyle(PressFeedbackStyle(compact: true)).help("查看 \(title) 项目")
    }

    private func documentButton(_ title: String, resource: String) -> some View {
        Button {
            if let url = Bundle.main.url(forResource: resource, withExtension: "md") { NSWorkspace.shared.open(url) }
        } label: { Label(title, systemImage: "doc.text").font(.system(size: 10)).frame(maxWidth: .infinity) }
            .buttonStyle(PressFeedbackStyle(compact: true))
    }
}
