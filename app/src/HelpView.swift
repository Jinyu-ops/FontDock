import SwiftUI

/// 顶栏问号按钮弹出的说明浮窗：告诉用户为什么要接入 AI。
struct WhyConnectHelpPopover: View {
    @ObservedObject var store: FontStore
    var onOpenConnect: () -> Void

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                header
                comparison
                Rectangle().fill(Theme.hairline).frame(height: 1)
                capabilitiesHeader
                VStack(spacing: 8) {
                    benefitRow(
                        title: L("看见", "See"),
                        detail: L("列出你有哪些字体、字重和语言，按项目挑合适的字。", "List your fonts, weights, and languages, then pick the right one for the job.")
                    ) {
                        fontListMini
                    }
                    benefitRow(
                        title: L("判断", "Check"),
                        detail: L("出图前先查字形覆盖和商用许可，少一次返工。", "Check glyph coverage and commercial licenses before rendering.")
                    ) {
                        coverageMini
                    }
                    benefitRow(
                        title: L("出图", "Render"),
                        detail: L("用真实字体直接渲染 PNG / PDF，排版不跑版。", "Render PNG / PDF with your real fonts, with no layout surprises.")
                    ) {
                        renderMini
                    }
                }
                footer
            }
            .padding(20)
        }
        .frame(width: 560, height: 640)
        .background(
            ZStack {
                Theme.panel
                RadialGradient(
                    colors: [Theme.accent.opacity(0.08), Color.clear],
                    center: .topTrailing,
                    startRadius: 0,
                    endRadius: 320
                )
            }
        )
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 4, height: 4)
                    .shadow(color: Theme.accent, radius: 4)
                Text("FIELD GUIDE")
                    .font(Theme.mono(7))
                    .tracking(1.0)
                    .foregroundStyle(Theme.muted)
                Text("·")
                    .font(Theme.mono(7))
                    .foregroundStyle(Theme.muted)
                Text("WHY AI")
                    .font(Theme.mono(7))
                    .tracking(1.0)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Text("FontDock × AI")
                    .font(Theme.mono(7))
                    .tracking(0.5)
                    .foregroundStyle(Theme.muted)
            }
            Text(L("为什么要接入 AI？", "Why connect AI?"))
                .font(Theme.serif(28, weight: .semibold))
                .tracking(-0.8)
                .foregroundStyle(Theme.ink)
            Text(L(
                "AI 能写会画，但它默认只认识系统那几款字体。接入 FontDock 后，它能看到、判断并用上你自己的字体库。",
                "AI can write and draw, but it only knows system fonts by default. Connect FontDock and it can see, judge, and use your own font library."
            ))
            .font(Theme.ui(10))
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var comparison: some View {
        HStack(alignment: .center, spacing: 10) {
            beforePanel
            bridgeConnector
            afterPanel
        }
    }

    private var beforePanel: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Circle()
                    .fill(Theme.muted.opacity(0.45))
                    .frame(width: 4, height: 4)
                Text(L("未接入", "WITHOUT FONTDOCK"))
                    .font(Theme.mono(6.8))
                    .tracking(0.7)
                    .foregroundStyle(Theme.muted)
                Spacer()
            }
            Text(L("用我的收藏字体做个标题", "Use one of my fonts"))
                .font(Theme.ui(8.5))
                .foregroundStyle(Theme.ink.opacity(0.72))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Capsule().fill(Theme.ink.opacity(0.05)))
            Text(L("我只有系统默认字体…", "I only have the system font…"))
                .font(Theme.ui(8.5))
                .foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline) {
                Text("Aa 字")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Theme.muted.opacity(0.45))
                Spacer()
                Text("SYSTEM")
                    .font(Theme.mono(6.2))
                    .tracking(0.7)
                    .foregroundStyle(Theme.muted.opacity(0.6))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 134, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 11).fill(Theme.ink.opacity(0.025)))
        .overlay(
            RoundedRectangle(cornerRadius: 11)
                .stroke(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        )
    }

    private var afterPanel: some View {
        let family = showcaseFamily
        let file = family?.representativeFile
        let license = family.map { licenseText(for: $0) } ?? L("可商用", "Commercial")
        let licenseGood = family.map { commercialUse(for: $0) == .allowed } ?? true
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 4, height: 4)
                    .shadow(color: Theme.accent, radius: 4)
                Text(L("接入 FontDock 后", "WITH FONTDOCK"))
                    .font(Theme.mono(6.8))
                    .tracking(0.7)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Text("MCP \(MCP.toolCount)")
                    .font(Theme.mono(6.2))
                    .tracking(0.6)
                    .foregroundStyle(Theme.accent.opacity(0.9))
            }
            Text(L("用我库里的字体做个标题", "Use one of my fonts"))
                .font(Theme.ui(8.5))
                .foregroundStyle(Theme.ink.opacity(0.85))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Capsule().fill(Theme.accent.opacity(0.10)))
            SpecimenTextView(
                filePath: file?.path ?? "",
                faceIndex: file?.faceIndex ?? 0,
                text: showcaseText,
                fontSize: 29,
                color: Theme.nsInk
            )
            .frame(height: 38)
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                miniStatus(L("无缺字", "Coverage OK"), good: true)
                miniStatus(license, good: licenseGood)
                Spacer()
                Text("PNG · PDF")
                    .font(Theme.mono(6.2))
                    .tracking(0.7)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 134, alignment: .topLeading)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 11).fill(Theme.accent.opacity(0.055))
                RadialGradient(
                    colors: [Theme.accent.opacity(0.12), Color.clear],
                    center: .topLeading,
                    startRadius: 0,
                    endRadius: 180
                )
                .clipShape(RoundedRectangle(cornerRadius: 11))
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Theme.accent.opacity(0.28), lineWidth: 1))
    }

    private var bridgeConnector: some View {
        VStack(spacing: 5) {
            ZStack {
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [Theme.hairline, Theme.accent.opacity(0.55), Theme.hairline],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 1)
                Circle()
                    .fill(Theme.paper)
                    .frame(width: 26, height: 26)
                    .overlay(Circle().stroke(Theme.accent.opacity(0.45), lineWidth: 1))
                    .overlay(
                        Text("ƒ")
                            .font(Theme.serif(14))
                            .italic()
                            .foregroundStyle(Theme.accent)
                    )
                    .shadow(color: Theme.accent.opacity(0.25), radius: 8)
            }
            Text("MCP")
                .font(Theme.mono(6.2))
                .tracking(1.0)
                .foregroundStyle(Theme.muted)
        }
        .frame(width: 50)
    }

    private var capabilitiesHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(L("接入后，AI 多了三种能力", "After connecting, AI gains three abilities"))
                .font(Theme.ui(12, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Spacer()
            Text("01 — 03")
                .font(Theme.mono(6.5))
                .tracking(0.8)
                .foregroundStyle(Theme.muted)
        }
    }

    private func benefitRow<Illustration: View>(
        title: String,
        detail: String,
        @ViewBuilder illustration: () -> Illustration
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            illustration()
                .frame(width: 150, height: 58)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(Theme.ui(11, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(Theme.ui(9))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.ink.opacity(0.025)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.hairline, lineWidth: 1))
    }

    private var fontListMini: some View {
        let families = Array(store.families.prefix(3))
        return VStack(alignment: .leading, spacing: 3) {
            if families.isEmpty {
                HStack(spacing: 5) {
                    Text("Aa").font(Theme.serif(13, weight: .medium)).foregroundStyle(Theme.ink.opacity(0.8))
                    Text(L("字体库", "Library")).font(Theme.ui(8)).foregroundStyle(Theme.muted)
                }
            } else {
                ForEach(Array(families.enumerated()), id: \.element.name) { index, family in
                    HStack(spacing: 5) {
                        Text(String(format: "%02d", index + 1))
                            .font(Theme.mono(6))
                            .foregroundStyle(Theme.muted.opacity(0.7))
                        SpecimenTextView(
                            filePath: family.representativeFile?.path ?? "",
                            faceIndex: family.representativeFile?.faceIndex ?? 0,
                            text: displayName(family),
                            fontSize: 13,
                            color: Theme.nsInk
                        )
                        .frame(height: 15)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9).fill(Theme.ink.opacity(0.035)))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.hairline, lineWidth: 1))
    }

    private var coverageMini: some View {
        VStack(alignment: .leading, spacing: 4) {
            miniCheck(L("字形覆盖", "Coverage"), value: "100%")
            miniCheck(L("商用许可", "Commercial"), value: L("可商用", "Allowed"))
            miniCheck(L("缺字", "Missing"), value: "0")
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9).fill(Theme.ink.opacity(0.035)))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.hairline, lineWidth: 1))
    }

    private func miniCheck(_ label: String, value: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(Theme.good)
            Text(label)
                .font(Theme.ui(8))
                .foregroundStyle(Theme.ink.opacity(0.78))
            Spacer(minLength: 0)
            Text(value)
                .font(Theme.mono(7))
                .foregroundStyle(Theme.good.opacity(0.9))
                .lineLimit(1)
        }
    }

    private var renderMini: some View {
        let family = showcaseFamily
        let file = family?.representativeFile
        return HStack(spacing: 8) {
            SpecimenTextView(
                filePath: file?.path ?? "",
                faceIndex: file?.faceIndex ?? 0,
                text: showcaseText,
                fontSize: 20,
                color: Theme.nsInk
            )
            .frame(height: 34)
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 3) {
                Image(systemName: "photo")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.accent)
                Text("PNG·PDF")
                    .font(Theme.mono(6))
                    .tracking(0.5)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(Theme.accent.opacity(0.06))
        )
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.accent.opacity(0.24), lineWidth: 1))
    }

    private var footer: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("准备好了？", "Ready?"))
                    .font(Theme.ui(11, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(L("复制提示词，或接入 MCP 一次配置。", "Copy a prompt, or set up MCP once."))
                    .font(Theme.ui(9))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            Button(action: onOpenConnect) {
                HStack(spacing: 5) {
                    Text(L("去接入 AI", "Connect AI"))
                    Image(systemName: "arrow.right")
                        .font(.system(size: 8, weight: .semibold))
                }
                .font(Theme.ui(10, weight: .semibold))
                .foregroundStyle(Color(red: 23 / 255, green: 16 / 255, blue: 10 / 255))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    LinearGradient(colors: [Theme.accent2, Theme.accent], startPoint: .top, endPoint: .bottom),
                    in: Capsule()
                )
                .shadow(color: Theme.accent.opacity(0.25), radius: 8, y: 4)
            }
            .buttonStyle(.plain)
        }
    }

    private var showcaseFamily: FontFamily? {
        store.families.first { family in
            ["zh", "mixed"].contains(family.primaryLanguage) && commercialUse(for: family) == .allowed
        } ?? store.families.first
    }

    private var showcaseText: String {
        guard let family = showcaseFamily else { return "Aa Bb Cc" }
        return ["zh", "mixed", "ja", "ko"].contains(family.primaryLanguage)
            ? L("中秋快乐", "Type 123")
            : "Type 123"
    }

    private func miniStatus(_ text: String, good: Bool) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(good ? Theme.good : Theme.warn)
                .frame(width: 4, height: 4)
            Text(text)
                .font(Theme.ui(7.5, weight: .medium))
        }
        .foregroundStyle(good ? Theme.good : Theme.warn)
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(Capsule().fill((good ? Theme.good : Theme.warn).opacity(0.10)))
    }
}
