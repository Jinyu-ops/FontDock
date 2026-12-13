import SwiftUI

extension Notification.Name {
    /// 请求主窗口切到「接入 AI」页（菜单栏浮窗、字体库里的入口用）。
    static let fontdockOpenAIPage = Notification.Name("FontDockOpenAIPage")
    /// 请求主窗口切到「设置」页。
    static let fontdockOpenSettingsPage = Notification.Name("FontDockOpenSettingsPage")
    /// 请求主窗口切到「字体库」页。
    static let fontdockOpenLibraryPage = Notification.Name("FontDockOpenLibraryPage")
    /// 界面语言变了，需要重建视图。
    static let fontdockLanguageChanged = Notification.Name("FontDockLanguageChanged")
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

    @State private var languageToken = 0
    @State private var page: MainPage
    /// 导入完成后的结果卡；nil 表示不显示。
    @State private var importReport: ImportSummary?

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
        .frame(minWidth: 760, minHeight: 560)
        .background(Theme.paper)
        .onReceive(NotificationCenter.default.publisher(for: .fontdockOpenAIPage)) { _ in
            page = .ai
        }
        .onReceive(NotificationCenter.default.publisher(for: .fontdockOpenSettingsPage)) { _ in
            page = .settings
        }
        .onReceive(NotificationCenter.default.publisher(for: .fontdockOpenLibraryPage)) { _ in
            page = .library
        }
        .onReceive(NotificationCenter.default.publisher(for: .fontdockLanguageChanged)) { _ in
            languageToken += 1
        }
        .id("\(colorScheme)-\(languageToken)")
        .onAppear { presentPendingReport() }
        .onReceive(store.$pendingImportReport) { _ in
            presentPendingReport()
        }
        .sheet(item: $importReport) { summary in
            ImportReportView(
                summary: summary,
                onOpenLibrary: {
                    page = .library
                    importReport = nil
                },
                onClose: { importReport = nil }
            )
        }
    }

    /// 导入可能在窗口没开时发生：结果卡先存着，窗口出现时补展示。
    private func presentPendingReport() {
        guard importReport == nil, let pending = store.pendingImportReport else { return }
        store.pendingImportReport = nil
        importReport = pending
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
