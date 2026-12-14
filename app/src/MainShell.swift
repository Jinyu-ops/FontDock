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
    /// 上边栏「为什么要接入 AI」说明卡片。
    @State private var showWhyHelp = false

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
        // 主窗口默认/最小尺寸是 1000×640（窗口级约束）；这里给 600 留出标题栏安全区，避免 SwiftUI 把窗口撑高。
        .frame(minWidth: 1000, minHeight: 600)
        .background(
            ZStack {
                Theme.paper
                RadialGradient(
                    colors: [Theme.accent.opacity(0.06), Color.clear],
                    center: .topLeading,
                    startRadius: 0,
                    endRadius: 520
                )
            }
        )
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
        // 只按语言 token 重建；外观变化交给动态色，不再重建整棵树。
        .id(languageToken)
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
        // 让顶栏贴到窗口最上面，和红绿灯同一行（不再留一条空白 titlebar）。
        .ignoresSafeArea(.container, edges: .top)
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
        importReport = pending
        // 不要在 SwiftUI 更新周期里直接写 @Published；延到下一轮主线程再清待展示标记。
        let target = store
        DispatchQueue.main.async {
            if target.pendingImportReport != nil {
                target.pendingImportReport = nil
            }
        }
    }

    private var navBar: some View {
        HStack(spacing: 16) {
            trafficLights
            HStack(spacing: 7) {
                Text("ƒ")
                    .font(Theme.serif(22))
                    .italic()
                    .foregroundStyle(Theme.accent)
                    .shadow(color: Theme.accent.opacity(0.4), radius: 6)
                Text("FontDock")
                    .font(Theme.ui(13, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(SharePopover.version)
                    .font(Theme.mono(8))
                    .foregroundStyle(Theme.muted)
            }
            HStack(spacing: 4) {
                navButton(.library, L("字体库", "Library"))
                navButton(.ai, L("接入 AI", "Connect AI"))
                navButton(.settings, L("设置", "Settings"))
            }
            .padding(.leading, 6)
            Spacer()
            HStack(spacing: 10) {
                Button {
                    showWhyHelp.toggle()
                } label: {
                    Image(systemName: "questionmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(showWhyHelp ? Theme.accent : Theme.muted)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(showWhyHelp ? Theme.accent.opacity(0.12) : Theme.ink.opacity(0.05)))
                        .overlay(
                            Circle().stroke(
                                showWhyHelp ? Theme.accent.opacity(0.32) : Theme.hairline,
                                lineWidth: 1
                            )
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(L("为什么要接入 AI？", "Why connect AI?"))
                .popover(isPresented: $showWhyHelp, arrowEdge: .bottom) {
                    WhyConnectHelpPopover(store: store) {
                        showWhyHelp = false
                        page = .ai
                    }
                }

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
                    .padding(.vertical, 6)
                    .background(
                        LinearGradient(colors: [Theme.accent2, Theme.accent], startPoint: .top, endPoint: .bottom),
                        in: Capsule()
                    )
                    .shadow(color: Theme.accent.opacity(0.28), radius: 8, y: 4)
                }
                .buttonStyle(.plain)
                .help(L("分享给朋友", "Share with a friend"))
                .popover(isPresented: $showShare, arrowEdge: .bottom) {
                    SharePopover()
                }
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 20)
        .frame(height: 52)
    }

    /// 自绘红绿灯：和 52pt 顶栏里的品牌 / 导航 / 分享按钮同一水平中线。
    private var trafficLights: some View {
        HStack(spacing: 4) {
            TrafficLightButton(
                color: Color(red: 1.0, green: 0.37, blue: 0.34),
                symbol: "xmark",
                label: L("关闭", "Close")
            ) {
                (NSApp.delegate as? AppDelegate)?.closeLibraryWindow()
            }
            TrafficLightButton(
                color: Color(red: 0.99, green: 0.74, blue: 0.18),
                symbol: "minus",
                label: L("最小化", "Minimize")
            ) {
                (NSApp.delegate as? AppDelegate)?.minimizeLibraryWindow()
            }
            TrafficLightButton(
                color: Color(red: 0.16, green: 0.78, blue: 0.25),
                symbol: "arrow.up.and.down",
                label: L("切换高度", "Toggle height")
            ) {
                (NSApp.delegate as? AppDelegate)?.toggleLibraryWindowHeight()
            }
        }
    }

    private func navButton(_ target: MainPage, _ title: String) -> some View {
        Button {
            page = target
        } label: {
            Text(title)
                .font(Theme.ui(11.5, weight: page == target ? .semibold : .regular))
                .foregroundStyle(page == target ? Theme.ink : Theme.muted)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Capsule().fill(page == target ? Theme.ink.opacity(0.08) : Color.clear))
                .overlay(Capsule().stroke(page == target ? Theme.hairline : Color.clear, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct TrafficLightButton: View {
    let color: Color
    let symbol: String
    let label: String
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(color)
                    .frame(width: 12, height: 12)
                if hovering {
                    Image(systemName: symbol)
                        .font(.system(size: 6.5, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.55))
                }
            }
            .frame(width: 16, height: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}
