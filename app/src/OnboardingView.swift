import SwiftUI
import AppKit

enum OnboardingStep {
    case location
    case scan
}

/// 首次启动引导：
/// 1. 确认数据文件夹（字体、索引、设置都放这里）
/// 2. 扫描本机字体，勾选要入库的；也可以直接跳过。
struct OnboardingView: View {
    @ObservedObject var store: FontStore
    var onFinish: (URL?, [URL]) -> Void

    @Environment(\.colorScheme) private var colorScheme

    @State private var step: OnboardingStep = .location
    @State private var chosenRoot: URL?
    @State private var scanned: [ScannedFont] = []
    @State private var isScanning = false
    @State private var scanCount = 0
    @State private var hasScanned = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch step {
            case .location:
                locationStep
            case .scan:
                scanStep
            }
        }
        .padding(32)
        .frame(width: 640, height: 560, alignment: .topLeading)
        .background(Theme.paper)
        .id(colorScheme)
    }

    // MARK: - 第一步：数据文件夹

    private var locationStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L("欢迎使用 FontDock", "Welcome to FontDock"))
                .font(Theme.serif(30))
                .foregroundStyle(Theme.ink)

            Text(L("字体、索引和设置都存在这个文件夹里。备份或换电脑时，拷贝它就行。",
                   "Fonts, index and settings all live in this folder. Copy it to back up or move to another Mac."))
                .font(Theme.ui(11))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)

            Text(displayPath)
                .font(Theme.mono(10))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)

            HStack(spacing: 14) {
                Button(L("更改位置…", "Change location…")) {
                    chooseLocation()
                }
                .buttonStyle(.plain)
                .font(Theme.ui(11, weight: .medium))
                .foregroundStyle(Theme.accent)

                Spacer()

                primaryButton(L("下一步", "Next")) {
                    step = .scan
                }
            }
            .padding(.top, 8)

            Spacer()
        }
    }

    // MARK: - 第二步：扫描字体

    private var scanStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("扫描本机字体", "Scan local fonts"))
                .font(Theme.serif(30))
                .foregroundStyle(Theme.ink)

            Text(L("从常见位置找字体（~/.Library/Fonts、/Library/Fonts、文档/桌面/下载），勾选要入库的。跳过后也可以随时导入。",
                   "Look for fonts in common places (~/.Library/Fonts, /Library/Fonts, Documents/Desktop/Downloads). Pick the ones to keep; you can import later."))
                .font(Theme.ui(11))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)

            if !hasScanned && !isScanning {
                Button {
                    startScan()
                } label: {
                    primaryLabel(L("开始扫描", "Scan"))
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            } else if isScanning {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(L("已找到 \(scanCount) 个…", "Found \(scanCount)…"))
                        .font(Theme.mono(10))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.top, 6)
            } else if scanned.isEmpty {
                Text(L("没有找到字体文件。", "No font files found."))
                    .font(Theme.ui(11))
                    .foregroundStyle(Theme.muted)
            } else {
                HStack(spacing: 14) {
                    Button(L("全选", "Select all")) {
                        for index in scanned.indices { scanned[index].selected = true }
                    }
                    Button(L("全不选", "Select none")) {
                        for index in scanned.indices { scanned[index].selected = false }
                    }
                    Spacer()
                    Text(L("已选 \(selectedCount) / \(scanned.count)", "\(selectedCount) of \(scanned.count) selected"))
                        .font(Theme.mono(9))
                        .foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
                .font(Theme.ui(10, weight: .medium))
                .foregroundStyle(Theme.accent)

                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 0) {
                        ForEach($scanned) { $font in
                            scanRow(font: $font)
                        }
                    }
                }
                .frame(maxHeight: 260)
                .overlay(Rectangle().stroke(Theme.hairline, lineWidth: 1))
            }

            Spacer()

            HStack(spacing: 14) {
                Button(L("跳过", "Skip")) {
                    onFinish(chosenRoot, [])
                }
                .buttonStyle(.plain)
                .font(Theme.ui(11, weight: .medium))
                .foregroundStyle(Theme.muted)

                Spacer()

                if !scanned.isEmpty {
                    primaryButton(L("导入选中 \(selectedCount) 个", "Import \(selectedCount)")) {
                        let urls = scanned.filter(\.selected).map { URL(fileURLWithPath: $0.path) }
                        onFinish(chosenRoot, urls)
                    }
                }
            }
        }
    }

    private func scanRow(font: Binding<ScannedFont>) -> some View {
        HStack(spacing: 10) {
            Toggle("", isOn: font.selected)
                .toggleStyle(.checkbox)
                .labelsHidden()
            VStack(alignment: .leading, spacing: 1) {
                Text(font.wrappedValue.family)
                    .font(Theme.ui(10.5, weight: .medium))
                    .foregroundStyle(Theme.ink)
                Text(tildePath(font.wrappedValue.path))
                    .font(Theme.mono(8))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if font.wrappedValue.isSystem {
                Text(L("系统", "System"))
                    .font(Theme.mono(8))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    // MARK: - 动作

    private var selectedCount: Int {
        scanned.filter(\.selected).count
    }

    private func startScan() {
        isScanning = true
        scanCount = 0
        DispatchQueue.global(qos: .userInitiated).async {
            let results = FontScanner.scan(limit: 500) { count in
                DispatchQueue.main.async { scanCount = count }
            }
            DispatchQueue.main.async {
                scanned = results
                isScanning = false
                hasScanned = true
            }
        }
    }

    private func chooseLocation() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = L("选择", "Choose")
        panel.message = L("选择存放字体和数据的文件夹", "Choose a folder for fonts and data")
        if panel.runModal() == .OK, let url = panel.url {
            chosenRoot = url
        }
    }

    private var displayPath: String {
        tildePath((chosenRoot ?? store.dataRoot).path)
    }

    private func tildePath(_ path: String) -> String {
        path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    private func primaryLabel(_ text: String) -> some View {
        Text(text)
            .font(Theme.ui(11, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.accent))
    }

    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            primaryLabel(title)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.defaultAction)
    }
}
