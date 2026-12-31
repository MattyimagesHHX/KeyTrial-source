import AppKit
import SwiftUI

enum AppPalette {
    static let accent = Color(red: 0.43, green: 0.53, blue: 0.67)
}

struct ControlFace: View {
    var pressed = false
    var hovered = false
    var selected = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        let top = pressed ? (dark ? 0.13 : 0.90) : (dark ? (hovered ? 0.26 : 0.22) : (hovered ? 1.0 : 0.99))
        let bottom = pressed ? (dark ? 0.16 : 0.94) : (dark ? 0.17 : 0.95)
        RoundedRectangle(cornerRadius: 8)
            .fill(LinearGradient(colors: [Color(white: top), Color(white: bottom)], startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? AppPalette.accent.opacity(0.8) : Color.primary.opacity(hovered ? 0.22 : 0.13), lineWidth: 1))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(dark ? 0.07 : 0.65), lineWidth: 0.5).padding(1))
            .shadow(color: .black.opacity(pressed ? 0.02 : dark ? 0.24 : 0.09), radius: pressed ? 0 : 1.3, x: 0, y: pressed ? 0 : 1)
    }
}

struct PressFeedbackStyle: ButtonStyle {
    var compact = false
    var selected = false
    func makeBody(configuration: Configuration) -> some View {
        PressFeedbackBody(configuration: configuration, compact: compact, selected: selected)
    }
}

private struct PressFeedbackBody: View {
    let configuration: ButtonStyleConfiguration
    let compact: Bool
    let selected: Bool
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        configuration.label
            .padding(.horizontal, compact ? 8 : 12).padding(.vertical, compact ? 6 : 10)
            .frame(minHeight: compact ? 28 : 34)
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .background(ControlFace(pressed: configuration.isPressed, hovered: hovered && enabled, selected: selected))
            .opacity(enabled ? 1 : 0.45)
            .scaleEffect(reduceMotion ? 1 : configuration.isPressed ? 0.985 : 1)
            .offset(y: reduceMotion ? 0 : configuration.isPressed ? 0.7 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: hovered)
            .onHover { hovered = $0 }
    }
}

struct ChoiceStrip<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    @Namespace private var plate
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        HStack(spacing: 3) {
            ForEach(options, id: \.self) { option in
                Button { selection = option } label: {
                    Text(title(option)).font(.system(size: 11, weight: selection == option ? .semibold : .regular))
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .background {
                            if selection == option { ControlFace(selected: true).matchedGeometryEffect(id: "plate", in: plate) }
                        }
                }
                .buttonStyle(SegmentPressStyle())
                .accessibilityLabel(title(option))
                .accessibilityValue(selection == option ? "已选择" : "未选择")
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.09), lineWidth: 1))
        .animation(reduceMotion ? nil : .smooth(duration: 0.20, extraBounce: 0), value: selection)
    }
}

private struct SegmentPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.65 : 1)
            .offset(y: reduceMotion ? 0 : configuration.isPressed ? 0.5 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

struct ActionRowLabel: View {
    let title: String
    let symbol: String
    var detail: String? = nil
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 13)).frame(width: 19)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 12, weight: .medium))
                if let detail { Text(detail).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

// A focusable key surface rather than a text field: no entered text is ever retained.
struct KeyboardTestSurface: NSViewRepresentable {
    let monitor: KeyboardMonitor
    let focused: (Bool) -> Void

    func makeNSView(context: Context) -> TestKeyView {
        let view = TestKeyView()
        view.monitor = monitor; view.focused = focused
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.button)
        view.setAccessibilityLabel("键盘试敲区，点击后敲击键盘，Escape 退出")
        return view
    }
    func updateNSView(_ view: TestKeyView, context: Context) { view.monitor = monitor; view.focused = focused }
    static func dismantleNSView(_ view: TestKeyView, coordinator: ()) { view.monitor?.endTest() }

    final class TestKeyView: NSView {
        weak var monitor: KeyboardMonitor?
        var focused: ((Bool) -> Void)?
        override var acceptsFirstResponder: Bool { true }
        override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(self) }
        override func accessibilityPerformPress() -> Bool { window?.makeFirstResponder(self) ?? false }
        override func becomeFirstResponder() -> Bool { monitor?.beginTest(); focused?(true); return true }
        override func resignFirstResponder() -> Bool { monitor?.endTest(); focused?(false); return true }
        override func keyDown(with event: NSEvent) {
            if event.keyCode == 53 { window?.makeFirstResponder(nil); return }
            monitor?.receiveLocalTest(event, keyUp: false)
        }
        override func flagsChanged(with event: NSEvent) { monitor?.receiveLocalModifier(event.keyCode) }
        override func keyUp(with event: NSEvent) { monitor?.receiveLocalTest(event, keyUp: true) }
        // Leave system shortcuts (close, quit, settings) available while testing.
        override func performKeyEquivalent(with event: NSEvent) -> Bool { false }
    }
}
