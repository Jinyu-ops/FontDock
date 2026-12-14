import SwiftUI

extension Notification.Name {
    /// 请求主窗口切到「接入 AI」页（菜单栏浮窗、字体库里的入口用）。
    static let fontdockOpenAIPage = Notification.Name("FontDockOpenAIPage")
    /// 请求主窗口切到「设置」页。
    static let fontdockOpenSettingsPage = Notification.Name("FontDockOpenSettingsPage")
    /// 请求主窗口切到「字体库」页。
    static let fontdockOpenLibraryPage = Notification.Name("FontDockOpenLibraryPage")
    /// 请求打开某个字体的详情弹窗（调试 / 自动化截图用）。
    static let fontdockOpenDetail = Notification.Name("FontDockOpenDetail")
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
    /// 上边栏「分享」卡片。
    @State private var showShare = false

    init(store: FontStore, initialPage: MainPage = .library) {
        self.store = store
        _page = State(initialValue: initialPage)
    }

    var body: some View {
        VStack(spacing: 0) {
            navBar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            if store.isWorking {
                importBanner
            }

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
        // 用 isWorking 而不是 $pendingImportReport：导入结束的同一批状态更新里，
        // body 重建会让 onReceive 的新订阅错过发布事件，结果卡会永远不弹。
        .onChange(of: store.isWorking) { _, working in
            if !working { presentPendingReport() }
        }
        .sheet(item: $importReport) { summary in
            ImportReportView(
                summary: summary,
                onTryText: {
                    page = .library
                    importReport = nil
                },
                onClose: { importReport = nil }
            )
        }
    }

    /// 导入进度：不挂在某个页面上，窗口停在哪一页都能看见；从菜单栏触发时窗口会自动打开。
    private var importBanner: some View {
        HStack(spacing: 12) {
            ProgressView(value: store.workProgress)
                .progressViewStyle(.linear)
                .frame(width: 150)
            Text(store.workLabel.isEmpty ? L("正在导入…", "Importing…") : store.workLabel)
                .font(Theme.ui(10))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Text("\(Int((store.workProgress * 100).rounded()))%")
                .font(Theme.mono(9))
                .foregroundStyle(Theme.muted)
            Button(L("取消", "Cancel")) { store.cancelImport() }
                .buttonStyle(.plain)
                .font(Theme.ui(10))
                .foregroundStyle(Theme.accent)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 8)
        .background(Theme.paper2)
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
            Text("FontDock \(SharePopover.version)")
                .font(Theme.mono(8))
                .foregroundStyle(Theme.muted)
            Button {
                showShare.toggle()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(L("分享给朋友", "Share with a friend"))
                        .font(Theme.ui(11, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .help(L("分享给朋友", "Share with a friend"))
            .popover(isPresented: $showShare, arrowEdge: .bottom) {
                SharePopover()
            }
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
