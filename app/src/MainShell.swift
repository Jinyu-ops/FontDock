import SwiftUI

extension Notification.Name {
    /// 请求主窗口切到「接入 AI」页（菜单栏浮窗、字体库里的入口用）。
    static let fontdockOpenAIPage = Notification.Name("FontDockOpenAIPage")
    /// 请求主窗口切到「设置」页。
    static let fontdockOpenSettingsPage = Notification.Name("FontDockOpenSettingsPage")
}

enum MainPage: Hashable {
    case library
    case ai
    case settings
}

/// 主窗口外壳：字体库 / 接入 AI 两个页面切换。
struct MainShellView: View {
    @ObservedObject var store: FontStore
    @Environment(\.colorScheme) private var colorScheme

    @State private var page: MainPage

    init(store: FontStore, initialPage: MainPage = .library) {
        self.store = store
        _page = State(initialValue: initialPage)
    }

    var body: some View {
        VStack(spacing: 0) {
            navBar
            Rectangle().fill(Theme.hairline).frame(height: 1)

            switch page {
            case .library:
                SpecimenLibraryView(store: store)
            case .ai:
                AIPageView(store: store)
            case .settings:
                SettingsPage(store: store)
            }
        }
        .frame(minWidth: 1180, minHeight: 690)
        .background(Theme.paper)
        .onReceive(NotificationCenter.default.publisher(for: .fontdockOpenAIPage)) { _ in
            page = .ai
        }
        .onReceive(NotificationCenter.default.publisher(for: .fontdockOpenSettingsPage)) { _ in
            page = .settings
        }
    }

    private var navBar: some View {
        HStack(spacing: 24) {
            navButton(.library, L("字体库", "Library"))
            navButton(.ai, L("接入 AI", "Connect AI"))
            navButton(.settings, L("设置", "Settings"))
            Spacer()
            Text("FontDock \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")")
                .font(Theme.mono(8))
                .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 28)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private func navButton(_ target: MainPage, _ title: String) -> some View {
        Button {
            page = target
        } label: {
            Text(title)
                .font(Theme.ui(12, weight: page == target ? .semibold : .regular))
                .foregroundStyle(page == target ? Theme.ink : Theme.muted)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(page == target ? Theme.accent : Color.clear)
                        .frame(height: 1)
                        .offset(y: 6)
                }
        }
        .buttonStyle(.plain)
    }
}
