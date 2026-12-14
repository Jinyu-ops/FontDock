import SwiftUI
import AppKit
import CoreText
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    /// 主窗口固定宽度；仅允许纵向调整高度。
    private let libraryWindowWidth: CGFloat = 1000
    /// 默认高度：让右侧 Inspector 底部操作按钮（激活/复制给 AI/在 Finder 中显示）完整露出。
    /// 实测桌面窗口高度 776，最小高度仍保留 640 供用户压缩。
    private let libraryWindowDefaultHeight: CGFloat = 776
    private let libraryWindowMinHeight: CGFloat = 640
    var store: FontStore!
    var statusItem: NSStatusItem!
    var panel: PopoverPanel!
    var chrome: PopoverChromeView!
    var contentHosting: NSView!
    var resizeHandle: PopoverResizeHandle!
    var hostingHeight: NSLayoutConstraint!
    var manualHeight: CGFloat?
    var popoverHeight: CGFloat = 316
    /// 用户手工拖过的浮窗高度；nil = 按内容自动。
    var popoverUserHeight: CGFloat?
    /// 拖拽进行中：忽略内容高度回调，避免拖一次被内容尺寸抢回去。
    var isResizingPanel = false
    var localMonitor: Any?
    var globalMonitor: Any?
    var libraryWindow: NSWindow?
    var activityTimer: Timer?
    var onboardingWindow: NSWindow?
    var activityActive = false
    var lastAppearanceDark = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let arguments = CommandLine.arguments
        // 调试 / 自动化用：--detail <family> 启动后直接打开这个字体的详情弹窗。
        var pendingDetail: String?
        if let index = arguments.firstIndex(of: "--detail"),
           index + 1 < arguments.count {
            pendingDetail = arguments[index + 1]
        }
        if let index = arguments.firstIndex(of: "--data-root"),
           index + 1 < arguments.count {
            store = FontStore(root: URL(fileURLWithPath: arguments[index + 1]))
        } else if let index = arguments.firstIndex(of: "--library"),
           index + 1 < arguments.count {
            store = FontStore(libraryOverride: URL(fileURLWithPath: arguments[index + 1]))
        } else {
            store = FontStore()
        }

        guard store.acquireLock() else {
            let alert = NSAlert()
            alert.messageText = L("FontDock 已在运行", "FontDock is already running")
            alert.informativeText = L("菜单栏里已经有一个 FontDock 了。", "FontDock is already in the menu bar.")
            alert.runModal()
            NSApp.terminate(nil)
            return
        }

        store.start()
        L10n.overrideLanguage = store.settings.language
        NotificationCenter.default.addObserver(
            forName: .fontdockLanguageChanged, object: nil, queue: .main
        ) { [weak self] _ in
            if self?.panel != nil { self?.buildPanel() }
            self?.libraryWindow?.title = L("字体库", "Library")
        }
        buildMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            lastAppearanceDark = dark
            button.image = Self.statusIcon(active: false, dark: dark)
            button.toolTip = "FontDock"
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        if let pendingDetail {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .fontdockOpenDetail, object: pendingDetail)
            }
        }

        // AI 活动指示：每秒检查 activity.jsonl 是否有新写入
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refreshActivityIndicator()
        }
        RunLoop.main.add(timer, forMode: .common)
        activityTimer = timer

        if !store.settings.onboarded || CommandLine.arguments.contains("--show-onboarding") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                self.showOnboarding()
            }
        } else if !CommandLine.arguments.contains("--show-popover") {
            // 双击 App 图标启动时，直接把主窗口带出来。
            DispatchQueue.main.async {
                self.openLibraryWindow()
            }
        }

        if CommandLine.arguments.contains("--show-popover") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.showPanel()
            }
        }
        if CommandLine.arguments.contains("--show-library") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                self.openLibraryWindow()
            }
        }
    }

    /// AI 调用时在菜单栏图标右上角亮橙点；4 秒无调用自动熄灭。
    private func refreshActivityIndicator() {
        let url = store.dataRoot.appendingPathComponent("activity.jsonl")
        var active = false
        if let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
           let modified = attributes[.modificationDate] as? Date {
            active = Date().timeIntervalSince(modified) < 4
        }
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        guard active != activityActive || dark != lastAppearanceDark else { return }
        activityActive = active
        lastAppearanceDark = dark
        statusItem.button?.image = Self.statusIcon(active: active, dark: dark)
    }


    private func showOnboarding() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 560),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = L("欢迎使用 FontDock", "Welcome to FontDock")
        window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.backgroundColor = Theme.nsPaper
        window.contentView = NSHostingView(rootView: OnboardingView(store: store) { [weak self] root, importURLs in
            self?.finishOnboarding(root: root, importURLs: importURLs)
        })
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        onboardingWindow = window
    }

    private func finishOnboarding(root: URL?, importURLs: [URL]) {
        if let root, root.standardizedFileURL.path != store.dataRoot.standardizedFileURL.path {
            FontStore.rememberDataRoot(root)
            store.shutdown()
            store = FontStore(root: root)
            store.start()
            buildPanel()
        }
        store.setOnboarded(true)
        onboardingWindow?.close()
        onboardingWindow = nil
        if !importURLs.isEmpty {
            store.importFonts(importURLs)
        }
        openLibraryWindow()
    }

    private func buildPanel() {
        panel = PopoverPanel(
            contentRect: NSRect(x: 0, y: 0, width: 430, height: popoverHeight + 18),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hasShadow = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .utilityWindow
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        chrome = PopoverChromeView(frame: NSRect(x: 0, y: 0, width: 430, height: popoverHeight + 18))
        chrome.autoresizingMask = [.width, .height]
        let hosting = NSHostingView(rootView: PopoverView(
            store: store,
            onOpenLibrary: { [weak self] in
                self?.hidePanel()
                self?.openLibraryWindow()
            },
            onSizeChange: { [weak self] height in
                self?.setPanelHeight(height)
            }
        ))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        hosting.wantsLayer = true
        hosting.layer?.cornerRadius = 16
        hosting.layer?.masksToBounds = true
        chrome.addSubview(hosting)

        resizeHandle = PopoverResizeHandle()
        resizeHandle.translatesAutoresizingMaskIntoConstraints = false
        chrome.addSubview(resizeHandle)

        hostingHeight = hosting.heightAnchor.constraint(equalToConstant: popoverHeight)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: chrome.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: chrome.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: chrome.topAnchor, constant: 10),
            hostingHeight,
            resizeHandle.leadingAnchor.constraint(equalTo: chrome.leadingAnchor),
            resizeHandle.trailingAnchor.constraint(equalTo: chrome.trailingAnchor),
            resizeHandle.bottomAnchor.constraint(equalTo: chrome.bottomAnchor),
            resizeHandle.heightAnchor.constraint(equalToConstant: 8),
            hosting.bottomAnchor.constraint(equalTo: resizeHandle.topAnchor)
        ])
        resizeHandle.onDragDelta = { [weak self] delta in
            guard let self else { return }
            self.applyManualHeight(self.popoverHeight + delta)
        }
        contentHosting = hosting
        panel.contentView = chrome
    }

    @objc private func statusItemClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu()
        } else {
            togglePanel()
        }
    }

    private func togglePanel() {
        if panel == nil {
            showPanel()
            return
        }
        if panel.isVisible {
            hidePanel()
        } else {
            showPanel()
        }
    }

    private func showPanel() {
        showPanel(relayout: false)
    }

    private func showPanel(relayout: Bool) {
        if panel == nil { buildPanel() }
        guard let screen = panelScreen() else { return }
        // 高度由 PopoverView.updateSize 回传；这里只做屏幕上限钳制
        popoverHeight = min(max(popoverHeight, 280), maxPanelContentHeight)
        if abs(hostingHeight.constant - popoverHeight) > 1 {
            hostingHeight.constant = popoverHeight
        }
        let width: CGFloat = 430
        let height = popoverHeight + 18
        let anchor = panelAnchor()
        let visible = screen.visibleFrame
        var x = anchor.x - width / 2
        x = min(max(x, visible.minX + 8), visible.maxX - width - 8)
        // 顶部不高于菜单栏下沿，底部不低于屏幕可视区
        let top = min(anchor.top, visible.maxY) - 6
        let y = max(top - height, visible.minY + 8)
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
        chrome.arrowX = anchor.x - x
        chrome.needsDisplay = true
        NSApp.activate(ignoringOtherApps: true)
        panel.orderFrontRegardless()
        panel.makeKey()
        installMonitors()
        try? "showPanel relayout=\(relayout) visible=\(panel.isVisible) frame=\(panel.frame) level=\(panel.level.rawValue) occluded=\(panel.occlusionState.rawValue)\n".write(to: URL(fileURLWithPath: "/tmp/fd-panel.log"), atomically: true, encoding: .utf8)
        if !relayout {
            // 等 SwiftUI 完成首轮布局后按最终内容高度再定位一次
            DispatchQueue.main.async { [weak self] in
                guard let self, self.panel.isVisible else { return }
                self.showPanel(relayout: true)
            }
        }
    }

    /// 浮窗所在的屏幕：跟随菜单栏图标；图标不可用时退回主屏。
    private func panelScreen() -> NSScreen? {
        if let window = statusItem.button?.window, let screen = window.screen {
            return screen
        }
        return NSScreen.main
    }

    /// 浮窗锚点：优先跟随菜单栏图标；图标被系统隐藏或坐标异常时回退到屏幕右上角。
    private func panelAnchor() -> (x: CGFloat, top: CGFloat) {
        guard let screen = panelScreen() else { return (0, 0) }
        let visible = screen.visibleFrame
        var anchorX = visible.maxX - 60
        var anchorTop = visible.maxY
        if let button = statusItem.button, let buttonWindow = button.window {
            let rect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
            let midpoint = NSPoint(x: rect.midX, y: rect.midY)
            if screen.frame.insetBy(dx: -40, dy: -40).contains(midpoint) {
                anchorX = rect.midX
                anchorTop = rect.minY
            }
        }
        return (anchorX, anchorTop)
    }

    private func applyManualHeight(_ proposed: CGFloat) {
        guard let screen = panelScreen() else { return }
        let target = min(max(proposed, 280), screen.visibleFrame.height - 40)
        guard abs(target - popoverHeight) > 0.01 else { return }
        manualHeight = target
        popoverHeight = target
        hostingHeight.constant = target
        guard panel.isVisible else { return }
        var frame = panel.frame
        let top = frame.maxY
        let newHeight = target + 18
        frame.size.height = newHeight
        frame.origin.y = top - newHeight
        panel.setFrame(frame, display: true)
    }

    private func hidePanel() {
        guard panel != nil, panel.isVisible else { return }
        panel.orderOut(nil)
        removeMonitors()
    }

    private var repositionScheduled = false

    /// 允许的最大内容高度：手动拖拽后可以到屏幕高度，未拖拽时按 6 行限制
    private var maxPanelContentHeight: CGFloat {
        let screenMax = (panelScreen()?.visibleFrame.height ?? 700) - 40
        return manualHeight != nil ? screenMax : min(screenMax, 693)
    }

    private func setPanelHeight(_ contentHeight: CGFloat) {
        let preferred = manualHeight ?? contentHeight
        let target = min(max(preferred, 280), maxPanelContentHeight)
        guard abs(target - popoverHeight) > 0.5 else { return }
        popoverHeight = target
        // 注意：这里是 PopoverView 的 SwiftUI 回调，不能同步改 Auto Layout 约束/窗口 frame，
        // 否则会和布局过程重入（系统日志会报 layoutSubtreeIfNeeded 递归警告）。
        guard !repositionScheduled else { return }
        repositionScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.repositionScheduled = false
            if abs(self.hostingHeight.constant - self.popoverHeight) > 0.5 {
                self.hostingHeight.constant = self.popoverHeight
            }
            if self.panel.isVisible {
                self.showPanel(relayout: true)
            }
        }
    }

    private func installMonitors() {
        removeMonitors()
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self, self.panel.isVisible else { return event }
            if event.type == .keyDown, event.keyCode == 53 {
                self.hidePanel()
                return nil
            }
            // 点菜单栏图标本身交给按钮 action 处理，避免关了又开
            if event.window === self.statusItem.button?.window {
                return event
            }
            let point = NSEvent.mouseLocation
            if !self.panel.frame.contains(point) {
                self.hidePanel()
            }
            return event
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.hidePanel()
        }
    }

    private func removeMonitors() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
    }

    private func showContextMenu() {
        guard let button = statusItem.button else { return }
        let menu = NSMenu()

        let importItem = NSMenuItem(title: L("导入字体…", "Import fonts…"), action: #selector(importFromMenu), keyEquivalent: "")
        importItem.target = self
        menu.addItem(importItem)
        menu.addItem(NSMenuItem.separator())

        let aiItem = NSMenuItem(title: L("接入 AI…", "Connect AI…"), action: #selector(openAIFromMenu), keyEquivalent: "")
        aiItem.target = self
        menu.addItem(aiItem)

        let libraryItem = NSMenuItem(title: L("字体库…", "Library…"), action: #selector(openLibraryFromMenu), keyEquivalent: "")
        libraryItem.target = self
        menu.addItem(libraryItem)

        let settingsItem = NSMenuItem(title: L("设置…", "Settings…"), action: #selector(openSettingsFromMenu), keyEquivalent: "")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit FontDock", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    private func buildMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L("关于 FontDock", "About FontDock"), action: nil, keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())

        let importItem = NSMenuItem(title: L("导入字体…", "Import fonts…"), action: #selector(importFromMenu), keyEquivalent: "o")
        importItem.target = self
        appMenu.addItem(importItem)

        let libraryItem = NSMenuItem(title: L("字体库", "Library"), action: #selector(openLibraryFromMenu), keyEquivalent: "l")
        libraryItem.target = self
        appMenu.addItem(libraryItem)

        let panelItem = NSMenuItem(title: L("显示字体面板", "Show font panel"), action: #selector(showPanelFromMenu), keyEquivalent: "p")
        panelItem.target = self
        appMenu.addItem(panelItem)

        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Quit FontDock", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        NSApp.mainMenu = mainMenu
    }

    @objc private func importFromMenu() {
        if let urls = FontPicker.pick() {
            // 导入进度挂在主窗口顶部：先把窗口叫出来，否则从菜单栏导入会全程静默。
            openLibraryWindow()
            store.importFonts(urls)
        }
    }

    @objc private func openLibraryFromMenu() {
        openLibraryWindow()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .fontdockOpenLibraryPage, object: nil)
        }
    }

    @objc private func openAIFromMenu() {
        openLibraryWindow()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .fontdockOpenAIPage, object: nil)
        }
    }

    @objc private func openSettingsFromMenu() {
        openLibraryWindow()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .fontdockOpenSettingsPage, object: nil)
        }
    }

    @objc private func showPanelFromMenu() {
        togglePanel()
    }

    func openLibraryWindow() {
        if libraryWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(
                    x: 0,
                    y: 0,
                    width: libraryWindowWidth,
                    height: libraryWindowDefaultHeight
                ),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = L("字体库", "Library")
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.backgroundColor = Theme.nsPaper
            window.minSize = NSSize(width: libraryWindowWidth, height: libraryWindowMinHeight)
            window.maxSize = NSSize(width: libraryWindowWidth, height: 12000)
            window.collectionBehavior = [.fullScreenNone]
            window.isReleasedWhenClosed = false
            window.delegate = self
            // 使用自绘红绿灯：系统红绿灯固定贴在窗口顶部 16pt，无法和 52pt 高的品牌栏垂直居中。
            for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                window.standardWindowButton(button)?.isHidden = true
            }
            let initialPage: MainPage
            if CommandLine.arguments.contains("--show-settings") {
                initialPage = .settings
            } else if CommandLine.arguments.contains("--show-ai") {
                initialPage = .ai
            } else {
                initialPage = .library
            }
            window.contentView = NSHostingView(rootView: MainShellView(store: store, initialPage: initialPage))
            window.center()
            libraryWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        libraryWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: - 主窗口尺寸限制：宽度锁定，只允许纵向拉伸

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        guard sender === libraryWindow else { return frameSize }
        return NSSize(
            width: libraryWindowWidth,
            height: max(libraryWindowMinHeight, frameSize.height)
        )
    }

    func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool {
        window !== libraryWindow
    }

    func closeLibraryWindow() {
        libraryWindow?.performClose(nil)
    }

    func minimizeLibraryWindow() {
        libraryWindow?.miniaturize(nil)
    }

    /// 自绘绿灯：在「默认高度」和「屏幕可用高度」之间切换，宽度不变。
    func toggleLibraryWindowHeight() {
        guard let window = libraryWindow else { return }
        let visibleHeight = (window.screen ?? NSScreen.main)?.visibleFrame.height ?? 800
        let tallTarget = max(libraryWindowMinHeight, visibleHeight - 40)
        let current = window.frame
        let target = current.height >= tallTarget - 1 ? libraryWindowDefaultHeight : tallTarget
        guard abs(target - current.height) > 0.5 else { return }
        var frame = current
        frame.origin.y += current.height - target
        frame.size.height = target
        window.setFrame(frame, display: true)
    }

    /// 点击 Dock 图标（或从 Finder 再打开）时，把主窗口带出来。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openLibraryWindow()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        if store.settings.closePopoverUnloads {
            store.deactivateAll()
        }
        store?.shutdown()
    }

    private static func statusIcon(active: Bool, dark: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size)
        image.lockFocus()
        let font = NSFont(name: "Georgia-Italic", size: 15) ?? NSFont.systemFont(ofSize: 15)
        let ink: NSColor = dark ? .white : .black
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: ink
        ]
        let string = NSAttributedString(string: "ƒ", attributes: attributes)
        let textSize = string.size()
        string.draw(at: NSPoint(
            x: (size.width - textSize.width) / 2,
            y: (size.height - textSize.height) / 2 + 1
        ))
        if active {
            NSColor(srgbRed: 0.88, green: 0.42, blue: 0.29, alpha: 1).setFill()
            let d: CGFloat = 5
            NSBezierPath(ovalIn: NSRect(x: size.width - d - 1, y: size.height - d - 1, width: d, height: d)).fill()
        }
        image.unlockFocus()
        image.isTemplate = false
        return image
    }
}

// MARK: - 选择器

enum FontPicker {
    static func pick() -> [URL]? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.font, .zip]
        return panel.runModal() == .OK ? panel.urls : nil
    }

    static func pickDirectory() -> URL? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }
}

func userMessage(for error: FontDockError?) -> String {
    guard let error else { return "" }
    switch error {
    case .noImportableFonts:
        return L("没有找到可导入的字体文件（支持 ttf / otf / ttc / otc）。", "No importable font files found (ttf / otf / ttc / otc).")
    case .copyFailed(let file, let reason):
        return L("复制失败：\(file)\n\(reason)", "Copy failed: \(file)\n\(reason)")
    case .unreadableFont(let file):
        return L("无法解析字体：\(file)", "Cannot parse font: \(file)")
    case .registerFailed(let family, let files):
        return L("无法激活 \(family)：\n\(files.joined(separator: "\n"))", "Cannot activate \(family):\n\(files.joined(separator: "\n"))")
    case .archiveFailed(let file, let reason):
        return L("解压失败：\(file)\n\(reason)", "Unzip failed: \(file)\n\(reason)")
    case .dataVersionTooNew(let version):
        return L("数据版本 \(version) 高于当前 App 支持的版本，请升级 App。", "Data version \(version) is newer than this app supports. Please update.")
    case .libraryCorrupted(let message):
        return L("字体库文件损坏：\(message)", "Library file corrupted: \(message)")
    case .noLibrary(let path):
        return L("找不到字体库目录：\(path)", "Library folder not found: \(path)")
    }
}

func isRegisteredOnSystem(_ path: String) -> Bool {
    let array = CTFontManagerCopyAvailableFontURLs() as NSArray
    return array.contains { ($0 as? NSURL)?.path == path }
}

func runSelfTest(fontPath: String) -> Bool {
    let fm = FileManager.default
    guard !fontPath.isEmpty, fm.fileExists(atPath: fontPath) else {
        print("selftest: font not found: \(fontPath)")
        return false
    }

    let temp = fm.temporaryDirectory.appendingPathComponent("FontDockSelfTest-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: temp) }

    let store = FontStore(root: temp)
    store.importFonts([URL(fileURLWithPath: fontPath)])
    let deadline = Date().addingTimeInterval(20)
    while store.isWorking && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    guard let summary = store.lastImport, summary.imported == 1, store.error == nil,
          let family = store.families.first, let file = family.files.first else {
        print("selftest: import failed")
        return false
    }
    print("selftest: imported \(family.name) -> \(file.path)")
    print("selftest: language \(file.primaryLanguage ?? "nil") / category \(file.category ?? "nil") / glyphs \(file.glyphCount ?? 0)")
    print("selftest: license \(file.licenseKind ?? "nil") / \(file.copyright?.prefix(40) ?? "nil")")

    store.setActive(family, true)
    let activeDeadline = Date().addingTimeInterval(20)
    while store.pendingFontOperations > 0 && Date() < activeDeadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    guard store.error == nil,
          store.families.first(where: { $0.name == family.name })?.active == true,
          isRegisteredOnSystem(file.path) else {
        print("selftest: activation failed")
        return false
    }
    print("selftest: active OK")

    store.shutdown()
    guard !isRegisteredOnSystem(file.path) else {
        print("selftest: shutdown did not unregister")
        return false
    }
    print("selftest: quit unload OK")

    store.start(scan: false)
    let restoreDeadline = Date().addingTimeInterval(20)
    while store.pendingFontOperations > 0 && Date() < restoreDeadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    guard store.error == nil, isRegisteredOnSystem(file.path) else {
        print("selftest: restart did not restore active set")
        return false
    }
    print("selftest: restart restore OK")

    store.shutdown()
    guard !isRegisteredOnSystem(file.path) else {
        print("selftest: final cleanup failed")
        return false
    }
    print("selftest: OK")
    return true
}

if CommandLine.arguments.contains("--mcp") {
    exit(MCP.run(CommandLine.arguments))
}

if let cliIndex = CommandLine.arguments.firstIndex(of: "--cli") {
    let cliArguments = Array(CommandLine.arguments[(cliIndex + 1)...])
    exit(FontCLI.run(cliArguments))
}

if CommandLine.arguments.contains("--selftest") {
    let path = CommandLine.arguments.last ?? ""
    exit(runSelfTest(fontPath: path) ? 0 : 1)
}

if CommandLine.arguments.contains("--import") {
    let paths = CommandLine.arguments.drop { $0 != "--import" }.dropFirst()
    let urls = paths.map { URL(fileURLWithPath: $0) }
    let arguments = CommandLine.arguments
    let libraryURL: URL?
    if let index = arguments.firstIndex(of: "--library"), index + 1 < arguments.count {
        libraryURL = URL(fileURLWithPath: arguments[index + 1])
    } else {
        libraryURL = nil
    }
    let dataRoot: URL?
    if let index = arguments.firstIndex(of: "--data-root"), index + 1 < arguments.count {
        dataRoot = URL(fileURLWithPath: arguments[index + 1])
    } else {
        dataRoot = nil
    }
    let store: FontStore
    if let dataRoot {
        store = FontStore(root: dataRoot)
    } else {
        store = FontStore(libraryOverride: libraryURL)
    }
    store.importFonts(urls)
    let deadline = Date().addingTimeInterval(120)
    while store.isWorking && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    print("imported: \(store.lastImport?.imported ?? 0), total families: \(store.families.count)")
    exit(0)
}

if CommandLine.arguments.contains("--group-test") {
    let paths = CommandLine.arguments.drop { $0 != "--group-test" }.dropFirst()
    let urls = paths.map { URL(fileURLWithPath: $0) }
    let temp = FileManager.default.temporaryDirectory
        .appendingPathComponent("FontDockGroupTest-\(UUID().uuidString)")
    let store = FontStore(root: temp)
    store.importFonts(urls)
    let deadline = Date().addingTimeInterval(60)
    while store.isWorking && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    print("families: \(store.families.count)")
    for family in store.families {
        print("\(family.name) | files \(family.files.count) | weights \(family.weights) | styles \(family.files.map(\.style))")
    }
    try? FileManager.default.removeItem(at: temp)
    exit(0)
}

let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.setActivationPolicy(.accessory)
application.run()
