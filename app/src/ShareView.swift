import SwiftUI
import AppKit

/// 上边栏「分享」按钮弹出的卡片：把安装指令复制给朋友。
/// 指令不绑定本机版本，直接用 latest release——朋友装的永远是最新发布版，
/// 也顺便避开「下载源码 ZIP 后版本回退 0.1.0」那类问题。
struct SharePopover: View {
    @State private var copied: String?

    static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    }

    private var installPrompt: String {
        """
        帮我在 macOS 上安装 FontDock（一个菜单栏字体工具），按下面步骤做：
        1. 下载 https://github.com/Jinyu-ops/FontDock/releases/latest/download/FontDock.zip 到 /tmp
        2. 解压，把里面的 FontDock.app 移到 /Applications；如果已经有旧版，先删掉旧版再移
        3. 终端运行：xattr -d com.apple.quarantine /Applications/FontDock.app
        4. 运行：open /Applications/FontDock.app
        5. 装完确认版本：defaults read /Applications/FontDock.app/Contents/Info.plist CFBundleShortVersionString
        """
    }

    private var sourcePrompt: String {
        """
        git clone --depth 1 https://github.com/Jinyu-ops/FontDock.git /tmp/FontDock
        cd /tmp/FontDock/app && ./build.sh
        rm -rf /Applications/FontDock.app && cp -R FontDock.app /Applications/ && open /Applications/FontDock.app
        """
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(L("分享 FontDock", "Share FontDock"))
                    .font(Theme.serif(18))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(SharePopover.version)
                    .font(Theme.mono(9))
                    .foregroundStyle(Theme.muted)
            }

            Text(L("发给朋友，让他的 AI 照着装。", "Send to a friend; their AI can install it."))
                .font(Theme.ui(10))
                .foregroundStyle(Theme.muted)
                .padding(.top, 4)

            VStack(spacing: 0) {
                shareRow(
                    L("AI 安装指令", "Install prompt for AI"),
                    detail: L("下载安装包，不用装 Xcode", "Downloads the app; no Xcode needed"),
                    text: installPrompt
                )
                Rectangle().fill(Theme.hairline).frame(height: 1)
                shareRow(
                    L("源码安装指令", "Build from source"),
                    detail: L("需要 Xcode Command Line Tools", "Requires Xcode Command Line Tools"),
                    text: sourcePrompt
                )
            }
            .padding(.top, 12)

            if let copied {
                Text(L("已复制：\(copied)", "Copied: \(copied)"))
                    .font(Theme.ui(9))
                    .foregroundStyle(Theme.accent)
                    .padding(.top, 10)
            }
        }
        .padding(20)
        .frame(width: 380)
    }

    private func shareRow(_ title: String, detail: String, text: String) -> some View {
        Button {
            AIBrief.copy(text)
            copied = title
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Theme.ui(11, weight: .medium))
                        .foregroundStyle(Theme.ink)
                    Text(detail)
                        .font(Theme.ui(9))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
