import AppKit
import Combine

enum Page: Hashable {
    case today, history, sound, settings, about
    var title: String {
        switch self {
        case .today: "KeyTrial"
        case .history: "历史记录"
        case .sound: "按键音"
        case .settings: "设置"
        case .about: "关于与致谢"
        }
    }
}

enum NavigationDirection { case forward, backward }

enum CompactLayout {
    static let width: CGFloat = 360
    static let height: CGFloat = 520
    static var contentSize: NSSize { NSSize(width: width, height: height) }
}

@MainActor
final class NavigationState: ObservableObject {
    @Published private(set) var page: Page = .today
    @Published var range: HistoryRange = .today
    @Published var metric: ActivityMetric = .keyboard
    private(set) var direction: NavigationDirection = .forward
    private var path: [Page] = [.today]
    var previousPage: Page? { path.dropLast().last }

    func go(to next: Page) {
        guard next != page else { return }
        if let index = path.firstIndex(of: next) {
            direction = .backward
            path.removeSubrange((index + 1)..<path.count)
        } else {
            direction = .forward
            path.append(next)
        }
        page = next
    }

    func back() {
        guard path.count > 1 else { return }
        path.removeLast()
        direction = .backward
        page = path.last!
    }
}
