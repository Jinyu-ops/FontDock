import SwiftUI
import AppKit

// MARK: - 筛选

enum QuickFilter: String, CaseIterable, Identifiable {
    case all
    case chinese
    case latin
    case active

    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return L("全部", "All")
        case .chinese: return L("中文", "Chinese")
        case .latin: return L("西文", "Latin")
        case .active: return L("已激活", "Active")
        }
    }
}

enum LanguageFilter: String, CaseIterable, Identifiable {
    case all
    case zh
    case zhHant
    case mixed
    case latin
    case ja
    case ko
    case cyrillic
    case greek
    case arabic
    case thai
    case vietnamese
    case other

    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return L("全部", "All")
        case .zh: return L("中文", "Chinese")
        case .zhHant: return L("繁体", "Traditional")
        case .mixed: return L("中西", "Mixed")
        case .latin: return L("西文", "Latin")
        case .ja: return L("日文", "Japanese")
        case .ko: return L("韩文", "Korean")
        case .cyrillic: return L("西里尔", "Cyrillic")
        case .greek: return L("希腊", "Greek")
        case .arabic: return L("阿拉伯", "Arabic")
        case .thai: return L("泰文", "Thai")
        case .vietnamese: return L("越南语", "Vietnamese")
        case .other: return L("其他", "Other")
        }
    }

    func matches(_ family: FontFamily) -> Bool {
        guard let file = family.files.first else { return false }
        let primary = family.primaryLanguage
        let languages = file.languages ?? []
        switch self {
        case .all: return true
        case .zh: return primary == "zh"
        case .zhHant: return languages.contains("zh-Hant")
        case .mixed: return primary == "mixed"
        case .latin: return primary == "latin"
        case .ja: return primary == "ja"
        case .ko: return primary == "ko"
        case .cyrillic: return primary == "cyrillic"
        case .greek: return primary == "greek"
        case .arabic: return primary == "arabic"
        case .thai: return languages.contains("thai")
        case .vietnamese: return languages.contains("vietnamese")
        case .other: return !["zh", "mixed", "latin", "ja", "ko", "cyrillic", "greek", "arabic"].contains(primary)
        }
    }
}

enum CategoryFilter: String, CaseIterable, Identifiable {
    case all
    case sans
    case serif
    case mono
    case script
    case display
    case other

    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return L("全部", "All")
        case .sans: return L("无衬线", "Sans")
        case .serif: return L("衬线", "Serif")
        case .mono: return L("等宽", "Mono")
        case .script: return L("手写", "Script")
        case .display: return L("展示", "Display")
        case .other: return L("其他", "Other")
        }
    }

    func matches(_ code: String?) -> Bool {
        switch self {
        case .all: return true
        case .sans: return code == "sans"
        case .serif: return code == "serif"
        case .mono: return code == "monospace"
        case .script: return code == "script"
        case .display: return code == "display"
        case .other: return !["sans", "serif", "monospace", "script", "display"].contains(code ?? "")
        }
    }
}

enum StatusFilter: String, CaseIterable, Identifiable {
    case all
    case active
    case inactive
    case missing
    case warning
    case untagged
    case commercialAllowed
    case commercialDenied
    case commercialUnknown

    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return L("全部", "All")
        case .active: return L("已激活", "Active")
        case .inactive: return L("未激活", "Inactive")
        case .missing: return L("缺失", "Missing")
        case .warning: return L("体检异常", "Needs check")
        case .untagged: return L("未标注", "Unlabeled")
        case .commercialAllowed: return L("可商用", "Commercial")
        case .commercialDenied: return L("不可商用", "No commercial")
        case .commercialUnknown: return L("未知", "Unknown")
        }
    }

    func matches(_ family: FontFamily) -> Bool {
        switch self {
        case .all: return true
        case .active: return family.active
        case .inactive: return !family.active
        case .missing: return family.files.contains { $0.missing == true }
        case .warning: return family.files.contains { ($0.quality?.tier ?? "ok") != "ok" }
        case .untagged: return family.tagList.isEmpty && (family.usageHint?.isEmpty ?? true)
        case .commercialAllowed: return commercialUse(for: family) == .allowed
        case .commercialDenied: return commercialUse(for: family) == .denied
        case .commercialUnknown: return commercialUse(for: family) == .unknown
        }
    }
}

private struct FilterOption<Value: Hashable>: Identifiable {
    let value: Value
    let label: String
    var id: Value { value }
}

/// 筛选面板里的胶囊流式布局：一行放不下就自动换行。
private struct FilterFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth.isFinite ? min(widest, maxWidth) : widest,
                      height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > bounds.width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: bounds.minX + x, y: bounds.minY + y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - 文案

func displayName(_ family: FontFamily) -> String {
    if let value = family.displayName, !value.isEmpty { return value }
    if ["zh", "mixed", "ja", "ko"].contains(family.primaryLanguage),
       let localized = family.localizedName,
       !localized.isEmpty {
        return localized
    }
    return family.name
}

func specimenSample(_ family: FontFamily) -> String {
    switch family.primaryLanguage {
    case "zh", "mixed":
        return L("字体的样子 · 永字八法", "Type specimen")
    case "ja":
        return "あいうえお 漢字かな"
    case "ko":
        return "한글 가나다라"
    case "latin":
        return "The quick brown fox — Aa Bb Cc"
    default:
        return "Aa Bb Cc 0123"
    }
}

private func previewText(for family: FontFamily, store: FontStore) -> String {
    store.settings.sampleText.trimmingCharacters(in: .whitespacesAndNewlines)
}

private func sampleBinding(_ store: FontStore) -> Binding<String> {
    Binding(
        get: { store.settings.sampleText },
        set: { store.setSampleText($0) }
    )
}

func languageLabel(_ code: String) -> String {
    switch code {
    case "zh": return L("中文", "Chinese")
    case "zh-Hant": return L("繁体", "Traditional")
    case "latin": return L("西文", "Latin")
    case "mixed": return L("中西", "Mixed")
    case "ja": return L("日文", "Japanese")
    case "ko": return L("韩文", "Korean")
    case "cyrillic": return L("西里尔", "Cyrillic")
    case "greek": return L("希腊", "Greek")
    case "arabic": return L("阿拉伯", "Arabic")
    default: return L("其他", "Other")
    }
}

func categoryLabel(_ code: String?) -> String {
    switch code {
    case "sans": return L("无衬线", "Sans")
    case "serif": return L("衬线", "Serif")
    case "monospace": return L("等宽", "Mono")
    case "script": return L("手写", "Script")
    case "display": return L("展示", "Display")
    default: return L("其他", "Other")
    }
}

func licenseLabel(_ kind: LicenseKind) -> String {
    switch kind.commercialUse {
    case .allowed: return L("可商用", "Commercial use")
    case .denied: return L("不可商用", "No commercial use")
    case .unknown: return L("未知", "Unknown")
    }
}

func commercialUse(for family: FontFamily) -> CommercialUse {
    // 人纠正过就听人的：字体文件里的许可经常只写「All rights reserved」。
    switch family.licenseOverride {
    case "allowed": return .allowed
    case "denied": return .denied
    case "unknown": return .unknown
    default: break
    }
    if let known = KnownLicenses.commercialUse(for: family.name) {
        return known
    }
    return licenseInfo(for: family).kind.commercialUse
}

func licenseText(for family: FontFamily) -> String {
    switch commercialUse(for: family) {
    case .allowed: return L("可商用", "Commercial use")
    case .denied: return L("不可商用", "No commercial use")
    case .unknown: return L("未知", "Unknown")
    }
}

/// 浮窗用：只给图标，不带文字。
@ViewBuilder
private func licenseIcon(for family: FontFamily) -> some View {
    let use = commercialUse(for: family)
    let tint = licenseTint(use)
    Group {
        switch use {
        case .allowed:
            Image(systemName: "checkmark.seal.fill")
        case .denied:
            Image(systemName: "xmark.octagon.fill")
        case .unknown:
            Image(systemName: "questionmark.circle")
        }
    }
    .font(.system(size: 12, weight: .semibold))
    .foregroundStyle(tint)
    .help(licenseText(for: family))
}

@ViewBuilder
private func licenseBadge(for family: FontFamily) -> some View {
    let use = commercialUse(for: family)
    let tint = licenseTint(use)
    HStack(spacing: 4) {
        Circle()
            .fill(tint)
            .frame(width: 4, height: 4)
            .shadow(color: tint.opacity(0.8), radius: 3)
        Text(licenseText(for: family))
            .font(Theme.ui(8.5, weight: .semibold))
            .lineLimit(1)
    }
    .foregroundStyle(tint)
    .padding(.horizontal, 8)
    .padding(.vertical, 3.5)
    .background(Capsule().fill(tint.opacity(0.10)))
}

func licenseTint(_ use: CommercialUse) -> Color {
    switch use {
    case .allowed: return Theme.good
    case .denied: return Theme.accent
    case .unknown: return Theme.warn
    }
}

func licenseInfo(for family: FontFamily) -> LicenseInfo {
    guard let file = family.files.first else { return LicenseInfo() }
    if let raw = file.licenseKind, let kind = LicenseKind(rawValue: raw) {
        return LicenseInfo(kind: kind, name: file.licenseName, url: file.licenseURL, copyright: file.copyright)
    }
    return LicenseInspector.inspect(filePath: file.path)
}

func sourceLabel(_ sourceID: String?) -> String {
    guard let sourceID else { return "—" }
    if sourceID == "managed" { return L("字体库", "Library") }
    return sourceID.replacingOccurrences(of: NSHomeDirectory(), with: "~")
}

private func metaLine(_ family: FontFamily) -> String {
    var parts = [
        languageLabel(family.primaryLanguage),
        categoryLabel(family.effectiveCategory)
    ]
    if family.weights.count > 1 {
        parts.append(L("\(family.weights.count) 个字重", "\(family.weights.count) weights"))
    } else if family.files.first?.isVariable == true {
        parts.append(L("可变", "Variable"))
    }
    return parts.joined(separator: " · ")
}

private func representativeFile(_ family: FontFamily, weight: Int? = nil) -> FontFile? {
    if let weight, let file = family.files.first(where: { $0.weight == weight }) {
        return file
    }
    return family.representativeFile
}

/// 质量徽标：绿点=可用，橙=注意，红=别用；hover 显示一句总结。
/// 只显示状态，不重复解释——详细原因在元数据面板和 CLI / MCP 里。
@ViewBuilder
private func qualityBadge(_ quality: FontQuality?) -> some View {
    if let quality, quality.tier != "ok" {
        HStack(spacing: 3) {
            Circle()
                .fill(qualityTint(quality.tier))
                .frame(width: 5, height: 5)
            Text(qualityLabel(quality.tier))
                .font(Theme.ui(8))
                .foregroundStyle(qualityTint(quality.tier))
        }
        .help(quality.summary)
    } else if quality != nil {
        Circle()
            .fill(qualityTint("ok"))
            .frame(width: 5, height: 5)
            .help(quality?.summary ?? "")
    }
}

func qualityTint(_ tier: String) -> Color {
    switch tier {
    case "bad": return Color.red.opacity(0.85)
    case "warn": return Color.orange.opacity(0.9)
    default: return Color.green.opacity(0.7)
    }
}

func qualityLabel(_ tier: String) -> String {
    switch tier {
    case "bad": return L("别用", "Bad")
    case "warn": return L("注意", "Check")
    case "unknown": return L("未体检", "Unaudited")
    default: return L("可用", "OK")
    }
}

private func statusText(_ family: FontFamily) -> String {
    if family.files.contains(where: { $0.missing == true }) { return L("缺失", "Missing") }
    return family.active ? L("已激活", "Active") : L("未激活", "Inactive")
}

private func statusColor(_ family: FontFamily) -> Color {
    if family.files.contains(where: { $0.missing == true }) { return .red.opacity(0.75) }
    return family.active ? Theme.accent : Theme.muted
}

// MARK: - 菜单栏弹层

struct PopoverView: View {
    @ObservedObject var store: FontStore
    var onOpenLibrary: (() -> Void)? = nil
    var onSizeChange: ((CGFloat) -> Void)? = nil

    @State private var selected: String?
    @State private var hovered: String?
    @State private var quickFilter: QuickFilter = .all
    @State private var selectedWeights: [String: Int] = [:]
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            searchBar
            quickFilters
            sampleBar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            content
            footer
        }
        .frame(width: 430)
        .background(panelBackground)
        .onAppear {
            selectFirstIfNeeded()
            updateSize()
            searchFocused = true
        }
        .onChange(of: store.families.count) { _, _ in
            selectFirstIfNeeded()
            updateSize()
        }
        .onChange(of: store.search) { _, _ in
            selectFirstIfNeeded()
            updateSize()
        }
        .onChange(of: quickFilter) { _, _ in
            selectFirstIfNeeded()
            updateSize()
        }
        .alert("FontDock", isPresented: Binding(
            get: { store.error != nil },
            set: { if !$0 { store.error = nil } }
        )) {
            Button(L("好", "OK"), role: .cancel) { store.error = nil }
        } message: {
            Text(userMessage(for: store.error))
        }
    }

    private var panelBackground: some View {
        let glow = (hovered ?? selected).flatMap { name in
            store.families.first(where: { $0.name == name })
        }.map { glowColor(for: $0) } ?? Theme.accent
        return ZStack {
            Theme.paper
            RadialGradient(
                colors: [glow.opacity(0.11), Color.clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 360
            )
            RadialGradient(
                colors: [Theme.accent.opacity(0.05), Color.clear],
                center: .bottomTrailing,
                startRadius: 0,
                endRadius: 300
            )
        }
        .animation(.easeOut(duration: 0.25), value: hovered)
        .animation(.easeOut(duration: 0.25), value: selected)
    }

    private func glowColor(for family: FontFamily) -> Color {
        switch family.effectiveCategory {
        case "serif": return Color(red: 0.96, green: 0.78, blue: 0.47)
        case "display": return Color(red: 0.71, green: 0.67, blue: 1.0)
        case "script": return Color(red: 1.0, green: 0.67, blue: 0.75)
        case "monospace": return Color(red: 0.48, green: 0.84, blue: 0.77)
        default: return Color(red: 1.0, green: 0.54, blue: 0.36)
        }
    }

    private var headerBar: some View {
        HStack(spacing: 7) {
            Text("ƒ")
                .font(Theme.serif(20))
                .italic()
                .foregroundStyle(Theme.accent)
                .shadow(color: Theme.accent.opacity(0.4), radius: 6)
            Text("FontDock")
                .font(Theme.ui(11, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Text("FOCUS DECK")
                .font(Theme.mono(7))
                .tracking(1.1)
                .foregroundStyle(Theme.muted)
            Spacer()
            HStack(spacing: 5) {
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 4, height: 4)
                    .shadow(color: Theme.accent, radius: 4)
                Text(String(format: "%02d ACTIVE", store.activeCount))
                    .font(Theme.mono(7))
                    .tracking(0.7)
                    .foregroundStyle(Theme.muted)
            }
            Button {
                onOpenLibrary?()
            } label: {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Theme.ink.opacity(0.05)))
                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(L("打开字体库", "Open library"))
        }
        .padding(.horizontal, 18)
        .frame(height: 24)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var searchBar: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)

            TextField(
                "",
                text: $store.search,
                prompt: Text(L("搜索字体、风格、语言…", "Search fonts, styles, languages…")).foregroundColor(Theme.muted)
            )
                .textFieldStyle(.plain)
                .font(Theme.ui(12))
                .foregroundStyle(Theme.ink)
                .focused($searchFocused)

            Text("⌘ F")
                .font(Theme.mono(7.5))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 5)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5).fill(Theme.ink.opacity(0.04)))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.hairline, lineWidth: 1))
        }
        .padding(.horizontal, 11)
        .frame(height: 38)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.ink.opacity(0.045)))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(searchFocused ? Theme.accent.opacity(0.5) : Theme.hairline, lineWidth: 1)
        )
        .padding(.horizontal, 18)
        .padding(.bottom, 10)
    }

    private var quickFilters: some View {
        let base = store.filtered
        return HStack(spacing: 6) {
            ForEach(QuickFilter.allCases) { filter in
                Button {
                    quickFilter = filter
                } label: {
                    HStack(spacing: 4) {
                        Text(filter.label)
                            .font(Theme.ui(9, weight: quickFilter == filter ? .semibold : .regular))
                        Text("\(quickCount(filter, base: base))")
                            .font(Theme.mono(7))
                            .opacity(0.55)
                    }
                    .foregroundStyle(quickFilter == filter ? Theme.accent : Theme.muted)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        Capsule().fill(quickFilter == filter ? Theme.accent.opacity(0.11) : Color.clear)
                    )
                    .overlay(
                        Capsule().stroke(
                            quickFilter == filter ? Theme.accent.opacity(0.28) : Color.clear,
                            lineWidth: 1
                        )
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 18)
        .frame(height: 26)
        .padding(.bottom, 10)
        .animation(.easeOut(duration: 0.18), value: quickFilter)
    }

    private func quickCount(_ filter: QuickFilter, base: [FontFamily]) -> Int {
        switch filter {
        case .all: return base.count
        case .chinese: return base.filter { ["zh", "mixed"].contains($0.primaryLanguage) }.count
        case .latin: return base.filter { $0.primaryLanguage == "latin" }.count
        case .active: return base.filter { $0.active }.count
        }
    }

    private var sampleBar: some View {
        HStack(spacing: 8) {
            Text("SPECIMEN")
                .font(Theme.mono(7))
                .tracking(0.9)
                .foregroundStyle(Theme.muted)

            TextField(
                "",
                text: sampleBinding(store),
                prompt: Text(L("输入文字，实时看效果…", "Type text to preview…")).foregroundColor(Theme.muted)
            )
                .textFieldStyle(.plain)
                .font(Theme.ui(10.5))
                .foregroundStyle(Theme.ink)

            if !store.settings.sampleText.isEmpty {
                Button(L("清除", "Clear")) {
                    store.setSampleText("")
                }
                .buttonStyle(.plain)
                .font(Theme.ui(8.5))
                .foregroundStyle(Theme.accent)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 9).fill(Theme.ink.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.hairline, lineWidth: 1))
        .padding(.horizontal, 18)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var content: some View {
        if store.families.isEmpty {
            VStack(spacing: 14) {
                Text(L("还没有字体", "No fonts yet"))
                    .font(Theme.serif(24))
                    .foregroundStyle(Theme.ink)
                Button {
                    if let urls = FontPicker.pick() {
                        store.importFonts(urls)
                    }
                } label: {
                    Text(L("导入字体", "Import fonts"))
                        .font(Theme.ui(11, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Theme.accent.opacity(0.10)))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, 36)
        } else if visibleFamilies.isEmpty {
            VStack(spacing: 8) {
                Text(L("没有匹配的字体", "No matching fonts"))
                    .font(Theme.serif(18))
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, 34)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(visibleFamilies.enumerated()), id: \.element.name) { index, family in
                        popoverRow(family, index: index)
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    /// 浮窗双击：先把主窗口带出来，等它的视图挂好后再发「打开详情」通知。
    private func openDetailFromPopover(_ family: FontFamily) {
        onOpenLibrary?()
        let name = family.name
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            NotificationCenter.default.post(name: .fontdockOpenDetail, object: name)
        }
    }

    private func selectedWeightFile(_ family: FontFamily) -> FontFile? {
        if let weight = selectedWeights[family.name],
           let file = family.files.first(where: { $0.weight == weight }) {
            return file
        }
        return representativeFile(family)
    }

    private func popoverRow(_ family: FontFamily, index: Int) -> some View {
        let file = selectedWeightFile(family)
        let isSelected = selected == family.name
        let isHovered = hovered == family.name
        let preview = previewText(for: family, store: store)
        let sample = preview.isEmpty ? displayName(family) : preview
        let selectedWeight = selectedWeights[family.name] ?? family.representativeFile?.weight ?? 400
        let use = commercialUse(for: family)
        let tint = licenseTint(use)

        return HStack(alignment: .center, spacing: 10) {
            Text(String(format: "%02d", index + 1))
                .font(Theme.mono(8))
                .foregroundStyle(isSelected ? Theme.accent : Theme.muted.opacity(0.8))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(width: 22, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                SpecimenTextView(
                    filePath: file?.path ?? "",
                    faceIndex: file?.faceIndex ?? 0,
                    text: sample,
                    fontSize: 22,
                    color: Theme.nsInk
                )
                .frame(height: 26)
                .allowsHitTesting(false)

                HStack(spacing: 5) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(tint)
                            .frame(width: 4, height: 4)
                            .shadow(color: tint.opacity(0.6), radius: 3)
                        Text(licenseText(for: family))
                            .font(Theme.ui(7.5, weight: .medium))
                            .foregroundStyle(tint)
                    }

                    if family.files.contains(where: { $0.missing == true }) {
                        Text(L("缺失", "Missing"))
                            .font(Theme.ui(7.5))
                            .foregroundStyle(.red.opacity(0.8))
                    } else if let quality = family.representativeFile?.quality, quality.tier != "ok" {
                        qualityBadge(quality)
                    }

                    Text("·")
                        .font(Theme.ui(7.5))
                        .foregroundStyle(Theme.muted.opacity(0.5))

                    if family.weights.count > 1 {
                        ForEach(Array(family.weights.prefix(5)), id: \.self) { weight in
                            Button {
                                selectedWeights[family.name] = weight
                                selected = family.name
                            } label: {
                                Text("\(weight)")
                                    .font(Theme.mono(7))
                                    .foregroundStyle(selectedWeight == weight ? Theme.accent : Theme.muted)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1.5)
                                    .background(
                                        Capsule().fill(selectedWeight == weight ? Theme.accent.opacity(0.14) : Color.clear)
                                    )
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        if family.weights.count > 5 {
                            Text("…")
                                .font(Theme.mono(7))
                                .foregroundStyle(Theme.muted)
                        }
                    } else {
                        Text("\(selectedWeight)")
                            .font(Theme.mono(7))
                            .foregroundStyle(Theme.muted)
                    }
                }
                .lineLimit(1)
            }

            Spacer(minLength: 4)

            SpecimenSwitch(isOn: Binding(
                get: { family.active },
                set: { store.setActive(family, $0) }
            ))
        }
        .padding(.horizontal, 18)
        .frame(height: 68)
        .background {
            if isSelected || isHovered {
                LinearGradient(
                    colors: [Theme.accent.opacity(isSelected ? 0.11 : 0.05), Color.clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            } else if family.active {
                Theme.accent.opacity(0.018)
            }
        }
        .overlay(alignment: .leading) {
            if isSelected {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.accent)
                    .frame(width: 2, height: 34)
                    .shadow(color: Theme.accent, radius: 6)
                    .padding(.leading, 2)
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
        .contentShape(Rectangle())
        .onHover { inside in
            if inside {
                hovered = family.name
            } else if hovered == family.name {
                hovered = nil
            }
        }
        .onTapGesture { selected = family.name }
        // 双击：不阻塞单击（simultaneousGesture 不会延迟单击手势），并先把主窗口带出来，
        // 否则主窗口没打开时这条通知没人接，看起来像"双击没反应"。
        .simultaneousGesture(
            TapGesture(count: 2).onEnded { openDetailFromPopover(family) }
        )
        .contextMenu {
            AIBriefMenu(
                family: family,
                weight: selectedWeights[family.name],
                onEditTags: { editTags(for: family, store: store) },
                onEditHint: { editHint(for: family, store: store) }
            )
        }
    }

    private var footer: some View {
        HStack(spacing: 7) {
            Button {
                onOpenLibrary?()
                NotificationCenter.default.post(name: .fontdockOpenAIPage, object: nil)
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(Theme.good)
                        .frame(width: 4, height: 4)
                        .shadow(color: Theme.good, radius: 3)
                    Text("MCP \(MCP.toolCount) · LOCAL")
                        .font(Theme.mono(6.8))
                        .tracking(0.5)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .buttonStyle(.plain)

            Spacer()

            Text("\(store.activeCount)/\(store.families.count) ACTIVE")
                .font(Theme.mono(7))
                .tracking(0.5)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            Rectangle().fill(Theme.hairline).frame(width: 1, height: 10)

            Button {
                store.setActive(store.families, true)
            } label: {
                Text(L("全部激活", "Activate all"))
                    .font(Theme.ui(8.5, weight: .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Theme.accent.opacity(0.10)))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)

            Button {
                store.setActive(store.families, false)
            } label: {
                Text(L("全部停用", "Deactivate all"))
                    .font(Theme.ui(8.5, weight: .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Capsule().stroke(Theme.hairline, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .frame(height: 42)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    private var visibleFamilies: [FontFamily] {
        let base = store.filtered
        switch quickFilter {
        case .all:
            return base
        case .chinese:
            return base.filter { ["zh", "mixed"].contains($0.primaryLanguage) }
        case .latin:
            return base.filter { $0.primaryLanguage == "latin" }
        case .active:
            return base.filter { $0.active }
        }
    }

    private func selectFirstIfNeeded() {
        if selected == nil || !visibleFamilies.contains(where: { $0.name == selected }) {
            selected = visibleFamilies.first?.name
        }
    }

    private func updateSize() {
        // 新版浮窗：固定部分（头/搜索/快筛/示例/分隔/底栏）约 211pt，每行 68pt，最多 6 行。
        let height: CGFloat
        if store.families.isEmpty || visibleFamilies.isEmpty {
            height = 330
        } else {
            let rows = min(visibleFamilies.count, 6)
            height = 211 + CGFloat(rows) * 68
        }
        onSizeChange?(height)
    }
}

// MARK: - 字体库

struct SpecimenLibraryView: View {
    @ObservedObject var store: FontStore
    @Environment(\.colorScheme) private var colorScheme

    @State private var languages = Set<LanguageFilter>()
    @State private var category: CategoryFilter = .all
    @State private var status: StatusFilter = .all
    @State private var styles = Set<String>()
    @State private var selection = Set<String>()
    @State private var anchor: String?
    @State private var detailTarget: FontFamily?
    @State private var selectedWeights: [String: Int] = [:]
    @State private var latestAIActivity: AIActivity?
    @State private var showFilters = false
    @State private var inspectedName: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    hero
                    filterBar
                    list
                }
                if let family = inspectedFamily {
                    inspectorPanel(family)
                }
            }
            footer
        }
        .background(Theme.paper)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            refreshAIActivity()
        }
        .onReceive(NotificationCenter.default.publisher(for: .fontdockOpenDetail)) { note in
            guard let name = note.object as? String,
                  let family = store.families.first(where: { $0.name == name }) else { return }
            detailTarget = family
        }
        .sheet(item: $detailTarget) { family in
            FontDetailSheet(store: store, familyName: family.name) {
                detailTarget = nil
            }
        }
    }

    private var hero: some View {
        HStack(alignment: .bottom, spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("TYPE SPECIMEN INDEX")
                        .font(Theme.mono(7.5))
                        .tracking(1.1)
                        .foregroundStyle(Theme.muted)
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 3, height: 3)
                        .shadow(color: Theme.accent, radius: 4)
                    Text(L("\(store.families.count) FAMILIES", "\(store.families.count) FAMILIES"))
                        .font(Theme.mono(7.5))
                        .tracking(1.1)
                        .foregroundStyle(Theme.muted)
                }
                Text(L("字体库", "Library"))
                    .font(Theme.serif(46, weight: .semibold))
                    .tracking(-1.5)
                    .foregroundStyle(Theme.ink)
            }

            Spacer(minLength: 12)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                TextField(
                    "",
                    text: $store.search,
                    prompt: Text(L("搜索字体、风格、语言…", "Search fonts, styles, languages…")).foregroundColor(Theme.muted)
                )
                .textFieldStyle(.plain)
                .font(Theme.ui(11))
                .foregroundStyle(Theme.ink)
                Text("⌘ F")
                    .font(Theme.mono(7.5))
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Theme.ink.opacity(0.04)))
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.hairline, lineWidth: 1))
            }
            .padding(.horizontal, 12)
            .frame(width: 280, height: 36)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.ink.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.hairline, lineWidth: 1))
            .padding(.bottom, 4)
        }
        .padding(.horizontal, 28)
        .padding(.top, 16)
        .padding(.bottom, 10)
    }

    private var activeFilterCount: Int {
        languages.count + styles.count + (category == .all ? 0 : 1) + (status == .all ? 0 : 1)
    }

    private func resetFilters() {
        languages.removeAll()
        styles.removeAll()
        category = .all
        status = .all
        selection.removeAll()
        inspectedName = nil
        detailTarget = nil
    }

    private var filterBar: some View {
        HStack(spacing: 10) {
            Button {
                showFilters.toggle()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.system(size: 9, weight: .semibold))
                    Text(L("筛选", "Filters"))
                        .font(Theme.ui(10, weight: .medium))
                    if activeFilterCount > 0 {
                        Text("\(activeFilterCount)")
                            .font(Theme.mono(8))
                            .foregroundStyle(Theme.accent)
                    }
                }
                .foregroundStyle(isFiltering ? Theme.accent : Theme.ink.opacity(0.8))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(isFiltering ? Theme.accent.opacity(0.1) : Color.clear))
                .overlay(Capsule().stroke(isFiltering ? Theme.accent.opacity(0.3) : Theme.hairline, lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showFilters, arrowEdge: .bottom) {
                filterPopover
            }

            if isFiltering {
                activeFilterChips
                Button(L("重置", "Reset")) { resetFilters() }
                    .buttonStyle(.plain)
                    .font(Theme.ui(9))
                    .foregroundStyle(Theme.accent)
            }

            Spacer(minLength: 6)

            HStack(spacing: 6) {
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 4, height: 4)
                    .shadow(color: Theme.accent, radius: 4)
                Text(String(format: "%02d ACTIVE", store.activeCount))
                    .font(Theme.mono(7.5))
                    .tracking(0.6)
                    .foregroundStyle(Theme.muted)
            }
            Rectangle().fill(Theme.hairline).frame(width: 1, height: 10)
            Text("\(visibleFamilies.count) VISIBLE")
                .font(Theme.mono(7.5))
                .tracking(0.4)
                .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 28)
        .frame(height: 40)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    @ViewBuilder
    private var activeFilterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(LanguageFilter.allCases.filter { languages.contains($0) }) { language in
                    summaryChip(language.label) { languages.remove(language) }
                }
                if category != .all {
                    summaryChip(category.label) { category = .all }
                }
                ForEach(FontStyleTag.all.filter { styles.contains($0) }, id: \.self) { style in
                    summaryChip(FontStyleTag.label(style)) { styles.remove(style) }
                }
                if status != .all {
                    summaryChip(status.label) { status = .all }
                }
            }
        }
        .frame(maxWidth: 300, alignment: .leading)
    }

    private func summaryChip(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(label)
                    .font(Theme.ui(9, weight: .medium))
                Image(systemName: "xmark")
                    .font(.system(size: 6.5, weight: .semibold))
            }
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(Theme.accent.opacity(0.12)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
    }

    private var filterPopover: some View {
        VStack(alignment: .leading, spacing: 14) {
            panelChipRow(
                L("语言", "Language"),
                options: LanguageFilter.allCases.map { FilterOption(value: $0, label: $0.label) },
                selected: languages,
                count: languageCount,
                onToggle: toggleLanguage
            )
            panelFilterRow(
                L("结构", "Structure"),
                options: CategoryFilter.allCases.map { FilterOption(value: $0, label: $0.label) },
                selected: category,
                count: categoryCount,
                onSelect: { category = $0 }
            )
            panelChipRow(
                L("风格", "Style"),
                options: FontStyleTag.all.map { FilterOption(value: $0, label: FontStyleTag.label($0)) },
                selected: styles,
                count: styleCount,
                onToggle: toggleStyle
            )
            panelFilterRow(
                L("状态", "Status"),
                options: [StatusFilter.all, .active, .inactive, .missing, .warning, .untagged]
                    .map { FilterOption(value: $0, label: $0.label) },
                selected: status,
                count: statusCount,
                onSelect: { status = $0 }
            )
            panelFilterRow(
                L("商用", "License"),
                options: [.commercialAllowed, .commercialDenied, .commercialUnknown]
                    .map { FilterOption(value: $0, label: $0.label) },
                selected: status,
                count: statusCount,
                onSelect: { status = $0 }
            )
            if isFiltering {
                Rectangle().fill(Theme.hairline).frame(height: 1)
                HStack {
                    Spacer()
                    Button(L("重置筛选", "Reset filters")) { resetFilters() }
                        .buttonStyle(.plain)
                        .font(Theme.ui(9))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .padding(18)
        .frame(width: 430, alignment: .leading)
    }

    private func panelFilterRow<Value: Hashable>(
        _ title: String,
        options: [FilterOption<Value>],
        selected: Value,
        count: @escaping (Value) -> Int,
        onSelect: @escaping (Value) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(Theme.ui(8.5, weight: .semibold))
                .foregroundStyle(Theme.muted)
            FilterFlowLayout(spacing: 6) {
                // 零值选项不渲染（计数基于全量库，不会随筛选跳动）；当前选中项始终保留
                ForEach(options.filter { count($0.value) > 0 || selected == $0.value }) { option in
                    Button {
                        onSelect(option.value)
                    } label: {
                        filterPill(option.label, count: count(option.value), isOn: selected == option.value)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// 多选筛选组：点击切换；空集合表示「全部」。
    private func panelChipRow<Value: Hashable>(
        _ title: String,
        options: [FilterOption<Value>],
        selected: Set<Value>,
        count: @escaping (Value) -> Int,
        onToggle: @escaping (Value) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(Theme.ui(8.5, weight: .semibold))
                .foregroundStyle(Theme.muted)
            FilterFlowLayout(spacing: 6) {
                ForEach(options.filter { count($0.value) > 0 || selected.contains($0.value) }) { option in
                    Button {
                        onToggle(option.value)
                    } label: {
                        filterPill(option.label, count: count(option.value), isOn: selected.contains(option.value))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// 筛选选项的统一形态：选中 = 浅色胶囊 + 主色文字；数字永远比标签轻。
    private func filterPill(_ label: String, count: Int, isOn: Bool) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(Theme.ui(9.5, weight: isOn ? .medium : .regular))
            Text("\(count)")
                .font(Theme.mono(8))
                .opacity(isOn ? 0.8 : 0.5)
        }
        .foregroundStyle(isOn ? Theme.accent : Theme.muted)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
            Capsule()
                .fill(isOn ? Theme.accent.opacity(0.12) : Color.clear)
        )
        .contentShape(Capsule())
    }

    private var isFiltering: Bool {
        !languages.isEmpty || category != .all || status != .all || !styles.isEmpty
    }

    private var list: some View {
        // 字体库首页可能几百行：滚动条要能看见，否则用户以为只有前几款。
        ScrollView(.vertical, showsIndicators: true) {
            LazyVStack(spacing: 0) {
                if visibleFamilies.isEmpty {
                    VStack(spacing: 12) {
                        Text(L("这个筛选下没有字体", "No fonts in this filter"))
                            .font(Theme.serif(22))
                            .foregroundStyle(Theme.muted)
                        Button(L("导入字体", "Import fonts")) {
                            if let urls = FontPicker.pick() {
                                store.importFonts(urls)
                            }
                        }
                        .buttonStyle(.plain)
                        .font(Theme.ui(10, weight: .medium))
                        .foregroundStyle(Theme.accent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 80)
                } else {
                    ForEach(Array(visibleFamilies.enumerated()), id: \.element.name) { index, family in
                        libraryRow(family, index: index)
                    }
                }
            }
            .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func libraryRow(_ family: FontFamily, index: Int) -> some View {
        let file = selectedFile(family)
        let selected = selection.contains(family.name) || inspectedFamily?.name == family.name
        let preview = previewText(for: family, store: store)
        let sample = preview.isEmpty ? displayName(family) : preview
        let weightText = family.weights.count > 1
            ? "\(family.weights.count) WEIGHTS"
            : "\(family.representativeFile?.weight ?? 400)"
        return HStack(spacing: 12) {
            Button {
                // 双击打开详情；单击只选中（用 AppKit 的 clickCount 判，比手势竞争稳）
                if NSApp.currentEvent?.clickCount == 2 {
                    detailTarget = family
                } else {
                    handleTap(family)
                }
            } label: {
                HStack(spacing: 12) {
                    Text(String(format: "%02d", index + 1))
                        .font(Theme.mono(8.5))
                        .foregroundStyle(selected ? Theme.accent : Theme.muted.opacity(0.8))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(width: 26, alignment: .leading)

                    VStack(alignment: .leading, spacing: 4) {
                        // 有输入的预览文字就显示它，否则显示字体名。
                        SpecimenTextView(
                            filePath: file?.path ?? "",
                            faceIndex: file?.faceIndex ?? 0,
                            text: sample,
                            fontSize: 30,
                            color: Theme.nsInk
                        )
                        .frame(height: 36)
                        .allowsHitTesting(false)

                        HStack(spacing: 6) {
                            Text(categoryLabel(family.effectiveCategory))
                            Text("·")
                            Text(weightText)
                            ForEach(family.tagList.prefix(2), id: \.self) { tag in
                                Text("·")
                                Text(tag).foregroundStyle(Theme.accent.opacity(0.85))
                            }
                        }
                        .font(Theme.ui(8.5))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    }

                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("\(displayName(family)), \(metaLine(family)), \(statusText(family))"))

            VStack(alignment: .leading, spacing: 2) {
                licenseBadge(for: family)
                if family.files.contains(where: { $0.missing == true }) {
                    Text(L("缺失", "Missing"))
                        .foregroundStyle(.red.opacity(0.75))
                }
                if let quality = file?.quality, quality.tier != "ok" {
                    Text(qualityLabel(quality.tier))
                        .foregroundStyle(qualityTint(quality.tier))
                        .help(quality.summary)
                }
            }
            .font(Theme.ui(8.5))
            .foregroundStyle(Theme.muted)
            .frame(width: 122, alignment: .leading)

            Button {
                showAIBriefMenu(
                    for: family,
                    weight: selectedWeights[family.name],
                    onEditTags: { editTags(for: family, store: store) },
                    onEditHint: { editHint(for: family, store: store) }
                )
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 7.5, weight: .semibold))
                    Text("AI")
                        .font(Theme.ui(8.5, weight: .semibold))
                }
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(Capsule().fill(Theme.accent.opacity(0.10)))
            }
            .buttonStyle(.plain)
            .contentShape(Capsule())
            .fixedSize()
            .help(L("复制给 AI", "Copy for AI"))

            Button {
                presentRowMoreMenu(family)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 18, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .help(L("更多", "More"))

            SpecimenSwitch(isOn: Binding(
                get: { family.active },
                set: { store.setActive(family, $0) }
            ))
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 10)
        .frame(minHeight: 74)
        .background {
            if selected {
                LinearGradient(
                    colors: [Theme.accent.opacity(0.11), Color.clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
        }
        .overlay(alignment: .leading) {
            if selected {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.accent)
                    .frame(width: 2, height: 44)
                    .shadow(color: Theme.accent, radius: 6)
                    .padding(.leading, 2)
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
        .contextMenu {
            AIBriefMenu(family: family, weight: selectedWeights[family.name], onEditTags: { editTags(for: family, store: store) }, onEditHint: { editHint(for: family, store: store) })
            Divider()
            Button(L("删除字体…", "Delete font…")) {
                confirmDelete(family)
            }
        }
    }

    private func selectedFile(_ family: FontFamily) -> FontFile? {
        if let weight = selectedWeights[family.name],
           let file = family.files.first(where: { $0.weight == weight }) {
            return file
        }
        return family.representativeFile
    }

    private var inspectedFamily: FontFamily? {
        let visible = visibleFamilies
        if let name = inspectedName, let family = visible.first(where: { $0.name == name }) {
            return family
        }
        if let name = selection.first, let family = visible.first(where: { $0.name == name }) {
            return family
        }
        return visible.first ?? store.families.first
    }

    private func glowColor(for family: FontFamily) -> Color {
        switch family.effectiveCategory {
        case "serif": return Color(red: 0.96, green: 0.78, blue: 0.47)
        case "display": return Color(red: 0.71, green: 0.67, blue: 1.0)
        case "script": return Color(red: 1.0, green: 0.67, blue: 0.75)
        case "monospace": return Color(red: 0.48, green: 0.84, blue: 0.77)
        default: return Color(red: 1.0, green: 0.54, blue: 0.36)
        }
    }

    private func inspectorLanguageText(_ family: FontFamily) -> String {
        let raw = family.files.first?.languages ?? []
        var seen = Set<String>()
        let labels = raw.filter { seen.insert($0).inserted }.prefix(2).map { languageLabel($0) }
        return labels.isEmpty ? languageLabel(family.primaryLanguage) : labels.joined(separator: " · ")
    }

    private func inspectorSubtitle(_ family: FontFamily) -> String {
        let shown = displayName(family)
        if shown == family.name {
            return "\(categoryLabel(family.effectiveCategory)) · \(family.weights.count) WEIGHTS"
        }
        return "\(family.name) · \(categoryLabel(family.effectiveCategory))"
    }

    private func inspectorLabel(_ text: String) -> some View {
        Text(text)
            .font(Theme.mono(7))
            .tracking(0.9)
            .foregroundStyle(Theme.muted)
    }

    private func inspectorMetaRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            inspectorLabel(label)
            Spacer(minLength: 8)
            Text(value)
                .font(Theme.ui(9))
                .foregroundStyle(Theme.ink.opacity(0.82))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    private func specimenStage(
        _ family: FontFamily,
        file: FontFile?,
        sample: String,
        weight: Int,
        glow: Color
    ) -> some View {
        let fontSize: CGFloat = sample.count > 10 ? 32 : (sample.count > 6 ? 42 : 58)
        let glyphs = file?.glyphCount ?? family.files.first?.glyphCount ?? 0
        return ZStack {
            RoundedRectangle(cornerRadius: 14)
                .fill(
                    LinearGradient(
                        colors: [Theme.ink.opacity(0.055), Theme.ink.opacity(0.012)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            RadialGradient(
                colors: [glow.opacity(0.24), Color.clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 180
            )
            .clipShape(RoundedRectangle(cornerRadius: 14))

            VStack(spacing: 0) {
                HStack {
                    Text("LIVE SPECIMEN")
                    Spacer()
                    Text("WEIGHT \(weight)")
                }
                .font(Theme.mono(7))
                .tracking(0.8)
                .foregroundStyle(Theme.muted)

                Spacer(minLength: 0)

                SpecimenTextView(
                    filePath: file?.path ?? "",
                    faceIndex: file?.faceIndex ?? 0,
                    text: sample,
                    fontSize: fontSize,
                    color: Theme.nsInk
                )
                .frame(height: 100)
                .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)

                HStack {
                    Text("EM 1000")
                    Spacer()
                    Text("\(glyphs) GLYPHS")
                }
                .font(Theme.mono(7))
                .tracking(0.8)
                .foregroundStyle(Theme.muted)
            }
            .padding(14)
        }
        .frame(height: 160)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.hairline, lineWidth: 1))
        .padding(.top, 16)
    }

    private func inspectorPanel(_ family: FontFamily) -> some View {
        let file = selectedFile(family)
        let weight = selectedWeights[family.name] ?? family.representativeFile?.weight ?? 400
        let weights = family.weights.isEmpty ? [weight] : family.weights
        let preview = previewText(for: family, store: store)
        let sample = preview.isEmpty ? displayName(family) : preview
        let glow = glowColor(for: family)
        let total = store.families.count
        let order = (store.families.firstIndex(where: { $0.name == family.name }) ?? 0) + 1
        let styles = family.effectiveStyles.isEmpty
            ? "—"
            : family.effectiveStyles.map { FontStyleTag.label($0) }.joined(separator: " · ")

        return ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 4, height: 4)
                        .shadow(color: Theme.accent, radius: 4)
                    inspectorLabel("SELECTED")
                    Spacer()
                    Text(String(format: "%02d / %02d", order, total))
                        .font(Theme.mono(7.5))
                        .foregroundStyle(Theme.muted)
                }

                SpecimenTextView(
                    filePath: file?.path ?? "",
                    faceIndex: file?.faceIndex ?? 0,
                    text: displayName(family),
                    fontSize: 24,
                    color: Theme.nsInk
                )
                .frame(height: 30)
                .padding(.top, 8)

                Text(inspectorSubtitle(family))
                    .font(Theme.mono(8))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 2)

                specimenStage(family, file: file, sample: sample, weight: weight, glow: glow)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        inspectorLabel("WEIGHTS")
                        Spacer()
                        Text("\(weight)")
                            .font(Theme.mono(7.5))
                            .foregroundStyle(Theme.ink.opacity(0.8))
                    }
                    FilterFlowLayout(spacing: 5) {
                        ForEach(weights, id: \.self) { item in
                            Button {
                                selectedWeights[family.name] = item
                            } label: {
                                Text("\(item)")
                                    .font(Theme.mono(8))
                                    .foregroundStyle(item == weight ? Theme.accent : Theme.muted)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 4)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7)
                                            .fill(item == weight ? Theme.accent.opacity(0.12) : Theme.ink.opacity(0.04))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7)
                                            .stroke(item == weight ? Theme.accent.opacity(0.28) : Color.clear, lineWidth: 1)
                                    )
                                    .contentShape(RoundedRectangle(cornerRadius: 7))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.top, 14)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        inspectorLabel("SPECIMEN TEXT")
                        Spacer()
                        Text("LIVE")
                            .font(Theme.mono(7.5))
                            .foregroundStyle(Theme.muted)
                    }
                    HStack(spacing: 6) {
                        TextField(
                            "",
                            text: sampleBinding(store),
                            prompt: Text(L("输入文字，实时看效果…", "Type text to preview…")).foregroundColor(Theme.muted)
                        )
                        .textFieldStyle(.plain)
                        .font(Theme.ui(10.5))
                        .foregroundStyle(Theme.ink)
                        if !store.settings.sampleText.isEmpty {
                            Button(L("清除", "Clear")) { store.setSampleText("") }
                                .buttonStyle(.plain)
                                .font(Theme.ui(8.5))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.ink.opacity(0.045)))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.hairline, lineWidth: 1))
                }
                .padding(.top, 14)

                VStack(spacing: 0) {
                    HStack(alignment: .center, spacing: 12) {
                        inspectorLabel("LICENSE")
                        Spacer(minLength: 8)
                        licenseBadge(for: family)
                    }
                    .padding(.vertical, 6)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Theme.hairline).frame(height: 1)
                    }
                    inspectorMetaRow("CATEGORY", categoryLabel(family.effectiveCategory))
                    inspectorMetaRow("LANGUAGE", inspectorLanguageText(family))
                    inspectorMetaRow("GLYPHS", "\(file?.glyphCount ?? family.files.first?.glyphCount ?? 0)")
                    inspectorMetaRow("FILES", "\(family.files.count) FILE\(family.files.count == 1 ? "" : "S")")
                    inspectorMetaRow("STYLES", styles)
                }
                .padding(.top, 12)

                VStack(spacing: 8) {
                    Button {
                        store.setActive(family, !family.active)
                    } label: {
                        HStack(spacing: 7) {
                            Text(family.active ? "●" : "○")
                            Text(family.active ? L("已激活 · 点击停用", "Active · click to deactivate") : L("激活字体", "Activate font"))
                        }
                        .font(Theme.ui(11, weight: .semibold))
                        .foregroundStyle(family.active ? Color(red: 23 / 255, green: 16 / 255, blue: 10 / 255) : Theme.accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background {
                            if family.active {
                                LinearGradient(colors: [Theme.accent2, Theme.accent], startPoint: .top, endPoint: .bottom)
                            } else {
                                Theme.accent.opacity(0.10)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 11))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11)
                                .stroke(family.active ? Color.clear : Theme.accent.opacity(0.35), lineWidth: 1)
                        )
                        .shadow(color: family.active ? Theme.accent.opacity(0.28) : .clear, radius: 10, y: 4)
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 7) {
                        Button {
                            AIBrief.copy(AIBrief.briefText(family, weight: weight))
                        } label: {
                            Text(L("复制给 AI", "Copy for AI"))
                                .font(Theme.ui(9.5))
                                .foregroundStyle(Theme.muted)
                                .frame(maxWidth: .infinity)
                                .frame(height: 30)
                                .background(RoundedRectangle(cornerRadius: 9).stroke(Theme.hairline, lineWidth: 1))
                                .contentShape(RoundedRectangle(cornerRadius: 9))
                        }
                        .buttonStyle(.plain)

                        Button {
                            reveal(family)
                        } label: {
                            Text(L("在 Finder 中显示", "Reveal in Finder"))
                                .font(Theme.ui(9.5))
                                .foregroundStyle(Theme.muted)
                                .frame(maxWidth: .infinity)
                                .frame(height: 30)
                                .background(RoundedRectangle(cornerRadius: 9).stroke(Theme.hairline, lineWidth: 1))
                                .contentShape(RoundedRectangle(cornerRadius: 9))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 14)
            }
            .padding(.horizontal, 22)
            .padding(.top, 16)
            .padding(.bottom, 14)
        }
        .frame(width: 336)
        .frame(maxHeight: .infinity)
        .background(
            ZStack {
                Theme.panel
                RadialGradient(
                    colors: [glow.opacity(0.11), Color.clear],
                    center: .topTrailing,
                    startRadius: 0,
                    endRadius: 260
                )
            }
        )
        .overlay(alignment: .leading) {
            Rectangle().fill(Theme.hairline).frame(width: 1)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button {
                NotificationCenter.default.post(name: .fontdockOpenAIPage, object: nil)
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(Theme.good)
                        .frame(width: 4, height: 4)
                        .shadow(color: Theme.good, radius: 3)
                    Text("MCP \(MCP.toolCount) TOOLS · LOCAL · 0 CLOUD")
                        .font(Theme.mono(7))
                        .tracking(0.4)
                        .foregroundStyle(Theme.muted)
                    if let latestAIActivity {
                        Text("· LAST CALL \(relativeTime(latestAIActivity.at))")
                            .font(Theme.mono(7))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            .buttonStyle(.plain)

            if !selection.isEmpty {
                Rectangle().fill(Theme.hairline).frame(width: 1, height: 10)
                Text(L("已选 \(selection.count) 个", "\(selection.count) selected"))
                    .font(Theme.mono(7.5))
                    .foregroundStyle(Theme.ink.opacity(0.8))
                Button {
                    store.setActive(selectedFamilies, true)
                } label: {
                    Text(L("激活", "Activate"))
                        .font(Theme.ui(9, weight: .semibold))
                        .foregroundStyle(Color(red: 23 / 255, green: 16 / 255, blue: 10 / 255))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                Button(L("停用", "Deactivate")) { store.setActive(selectedFamilies, false) }
                    .buttonStyle(.plain)
                    .font(Theme.ui(9, weight: .medium))
                    .foregroundStyle(Theme.accent)
                Button(L("移除", "Remove")) { confirmRemoveSelection() }
                    .buttonStyle(.plain)
                    .font(Theme.ui(9, weight: .medium))
                    .foregroundStyle(Color.red.opacity(0.8))
            }

            Spacer()
            Text("\(visibleFamilies.count) VISIBLE")
                .font(Theme.mono(7))
                .tracking(0.4)
                .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 20)
        .frame(height: 36)
        .background(Theme.paper)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    private func refreshAIActivity() {
        latestAIActivity = AIActivityLog.recent(store: store, limit: 1).first
    }

    private func relativeTime(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        let code: String
        switch L10n.current {
        case "zh-Hans": code = "zh_CN"
        case "zh-Hant": code = "zh_TW"
        default: code = L10n.current
        }
        formatter.locale = Locale(identifier: code)
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private func reveal(_ family: FontFamily) {
        guard let file = family.representativeFile else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: file.path)])
    }

    /// 单条删除：托管库的文件可以一起删（移到废纸篓，可恢复）；挂载目录只移除索引。
    private func confirmDelete(_ family: FontFamily) {
        let alert = NSAlert()
        alert.messageText = L("删除「\(displayName(family))」？", "Delete “\(displayName(family))”?")
        alert.alertStyle = .warning
        let managed = family.files.first?.sourceID == "managed"
        if managed {
            alert.informativeText = L("文件会移到废纸篓，可以恢复。", "The file goes to Trash and can be recovered.")
            alert.addButton(withTitle: L("删除字体和文件", "Delete font and file"))
            alert.addButton(withTitle: L("仅从字体库移除", "Remove from library"))
        } else {
            alert.informativeText = L("挂载目录里的文件不会被删除。", "Files in mounted folders are never deleted.")
            alert.addButton(withTitle: L("从字体库移除", "Remove from library"))
        }
        alert.addButton(withTitle: L("取消", "Cancel"))

        let response = alert.runModal()
        if managed {
            if response == .alertFirstButtonReturn {
                store.deleteFamily(family.name, removeFiles: true)
            } else if response == .alertSecondButtonReturn {
                store.deleteFamily(family.name, removeFiles: false)
            }
        } else if response == .alertFirstButtonReturn {
            store.deleteFamily(family.name, removeFiles: false)
        }
    }

    /// 行内「…」按需菜单：点击时才构造 NSMenu，避免每行常驻 SwiftUI Menu 的更新开销。
    private func presentRowMoreMenu(_ family: FontFamily) {
        NativeMenu.show([
            .action(L("在 Finder 中显示", "Reveal in Finder"), {
                reveal(family)
            }),
            .action(L("删除字体…", "Delete font…"), {
                confirmDelete(family)
            })
        ])
    }

    /// 批量：只移除索引，不动文件。
    private func confirmRemoveSelection() {
        let targets = selectedFamilies
        guard !targets.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = L("从字体库移除选中的 \(targets.count) 个字体？",
                              "Remove \(targets.count) selected fonts from the library?")
        alert.informativeText = L("只移除索引，字体文件保留。", "Only the library index is removed; font files are kept.")
        alert.addButton(withTitle: L("移除", "Remove"))
        alert.addButton(withTitle: L("取消", "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        for family in targets {
            store.deleteFamily(family.name, removeFiles: false)
        }
        selection.removeAll()
    }

    private var visibleFamilies: [FontFamily] {
        store.filtered.filter { family in
            languageMatches(family) &&
            category.matches(family.effectiveCategory) &&
            status.matches(family) &&
            styleMatches(family)
        }
    }

    private func languageMatches(_ family: FontFamily) -> Bool {
        languages.isEmpty || languages.contains { $0.matches(family) }
    }

    private func styleMatches(_ family: FontFamily) -> Bool {
        styles.isEmpty || !styles.isDisjoint(with: family.effectiveStyles)
    }

    private var selectedFamilies: [FontFamily] {
        store.families.filter { selection.contains($0.name) }
    }

    private func languageCount(_ filter: LanguageFilter) -> Int {
        store.families.filter { filter.matches($0) }.count
    }

    private func styleCount(_ tag: String) -> Int {
        store.families.filter { $0.effectiveStyles.contains(tag) }.count
    }

    private func toggleLanguage(_ value: LanguageFilter) {
        if value == .all {
            languages.removeAll()
        } else if languages.contains(value) {
            languages.remove(value)
        } else {
            languages.insert(value)
        }
    }

    private func toggleStyle(_ value: String) {
        if styles.contains(value) {
            styles.remove(value)
        } else {
            styles.insert(value)
        }
    }

    private func categoryCount(_ filter: CategoryFilter) -> Int {
        store.families.filter { filter.matches($0.effectiveCategory) }.count
    }

    private func statusCount(_ filter: StatusFilter) -> Int {
        store.families.filter { filter.matches($0) }.count
    }

    private func handleTap(_ family: FontFamily) {
        let flags = NSEvent.modifierFlags
        inspectedName = family.name

        if flags.contains(.shift),
           let anchor,
           let start = visibleFamilies.firstIndex(where: { $0.name == anchor }),
           let end = visibleFamilies.firstIndex(where: { $0.name == family.name }) {
            let range = start <= end ? start...end : end...start
            selection = Set(visibleFamilies[range].map(\.name))
            return
        }
        if flags.contains(.command) {
            if selection.contains(family.name) {
                selection.remove(family.name)
            } else {
                selection.insert(family.name)
            }
            anchor = family.name
            return
        }
        selection = [family.name]
        anchor = family.name
    }
}

// MARK: - 设置

struct SettingsPage: View {
    @ObservedObject var store: FontStore
    @State private var cacheBytes: Int64 = 0

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                hero
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 18) {
                        libraryCard
                        mountedCard
                    }
                    VStack(alignment: .leading, spacing: 18) {
                        cacheCard
                        languageCard
                        behaviorCard
                    }
                    .frame(width: 330)
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 36)
            }
            .frame(maxWidth: 1120, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { refreshCacheSize() }
    }

    private var hero: some View {
        HStack(alignment: .bottom, spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    microLabel("WORKSPACE CONFIG")
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 3, height: 3)
                        .shadow(color: Theme.accent, radius: 4)
                    microLabel("LOCAL ONLY")
                }
                Text(L("设置", "Settings"))
                    .font(Theme.serif(46, weight: .semibold))
                    .tracking(-1.5)
                    .foregroundStyle(Theme.ink)
            }
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                statTile("\(store.families.count)", L("FAMILIES", "FAMILIES"))
                statTile("\(store.activeCount)", L("ACTIVE", "ACTIVE"))
                statTile(cacheSizeText, L("CACHE", "CACHE"))
            }
            .padding(.bottom, 4)
        }
        .padding(.horizontal, 28)
        .padding(.top, 16)
        .padding(.bottom, 14)
    }

    private func microLabel(_ text: String) -> some View {
        Text(text)
            .font(Theme.mono(7))
            .tracking(1.0)
            .foregroundStyle(Theme.muted)
    }

    private func statTile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: Theme.scaled(11), weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            Text(label)
                .font(Theme.mono(6.5))
                .tracking(0.8)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(minWidth: 78, alignment: .leading)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 11).fill(Theme.ink.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Theme.hairline, lineWidth: 1))
    }

    private func pillButton(
        _ title: String,
        icon: String? = nil,
        primary: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 8, weight: .semibold))
                }
                Text(title)
                    .font(Theme.ui(9.5, weight: primary ? .semibold : .medium))
            }
            .foregroundStyle(primary ? Color(red: 23 / 255, green: 16 / 255, blue: 10 / 255) : Theme.accent)
            .padding(.horizontal, primary ? 12 : 10)
            .padding(.vertical, 7)
            .background {
                if primary {
                    LinearGradient(colors: [Theme.accent2, Theme.accent], startPoint: .top, endPoint: .bottom)
                } else {
                    Theme.accent.opacity(0.08)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(
                RoundedRectangle(cornerRadius: 9)
                    .stroke(primary ? Color.clear : Theme.accent.opacity(0.28), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
    }

    private var libraryCard: some View {
        FeatureCard(padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    microLabel("LIBRARY")
                    Spacer()
                    Text(L("\(store.families.count) 款字体", "\(store.families.count) families"))
                        .font(Theme.mono(7.5))
                        .foregroundStyle(Theme.muted)
                }

                HStack(spacing: 8) {
                    Image(systemName: "folder")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.accent)
                    Text(store.libraryPathDisplay)
                        .font(Theme.mono(8.5))
                        .foregroundStyle(Theme.ink.opacity(0.82))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .frame(height: 36)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.ink.opacity(0.04)))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.hairline, lineWidth: 1))

                HStack(spacing: 8) {
                    pillButton(L("导入字体…", "Import fonts…"), icon: "plus", primary: true) {
                        if let urls = FontPicker.pick() {
                            store.importFonts(urls)
                        }
                    }
                    pillButton(L("更改…", "Change…"), icon: "folder.badge.gearshape") {
                        if let url = FontPicker.pickDirectory() {
                            store.setLibraryPath(url)
                        }
                    }
                    Spacer()
                    pillButton(L("重新扫描", "Rescan"), icon: "arrow.clockwise") {
                        store.rescan()
                    }
                }

                if store.isWorking {
                    HStack(spacing: 10) {
                        ProgressView(value: store.workProgress)
                            .frame(width: 130)
                        Text(store.workLabel.isEmpty ? L("正在导入…", "Importing…") : store.workLabel)
                            .font(Theme.ui(9))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                        Spacer()
                        Text("\(Int((store.workProgress * 100).rounded()))%")
                            .font(Theme.mono(8))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
        }
    }

    private var mountedCard: some View {
        FeatureCard(padding: 18) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    microLabel("MOUNTED FOLDERS")
                    Spacer()
                    Text("\(store.settings.mountedPaths.count)")
                        .font(Theme.mono(7.5))
                        .foregroundStyle(Theme.muted)
                }

                if store.settings.mountedPaths.isEmpty {
                    HStack(spacing: 10) {
                        Image(systemName: "externaldrive")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.muted)
                        Text(L("未挂载目录", "No mounted folders"))
                            .font(Theme.ui(10))
                            .foregroundStyle(Theme.muted)
                        Spacer()
                        pillButton(L("添加目录…", "Add folder…"), icon: "plus") {
                            if let url = FontPicker.pickDirectory() {
                                store.addMountedFolder(url)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(store.settings.mountedPaths.enumerated()), id: \.element) { index, path in
                            if index > 0 {
                                Rectangle().fill(Theme.hairline).frame(height: 1)
                            }
                            HStack(spacing: 8) {
                                Image(systemName: "folder")
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(Theme.accent.opacity(0.85))
                                Text(path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                                    .font(Theme.mono(8))
                                    .foregroundStyle(Theme.ink.opacity(0.8))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Button {
                                    store.removeMountedFolder(path)
                                } label: {
                                    Text(L("移除", "Remove"))
                                        .font(Theme.ui(9))
                                        .foregroundStyle(Theme.accent)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 8)
                        }
                    }
                    HStack {
                        Spacer()
                        pillButton(L("添加目录…", "Add folder…"), icon: "plus") {
                            if let url = FontPicker.pickDirectory() {
                                store.addMountedFolder(url)
                            }
                        }
                    }
                }
            }
        }
    }

    private var cacheCard: some View {
        FeatureCard(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    microLabel("CACHE")
                    Spacer()
                    Text(cacheSizeText)
                        .font(Theme.serif(22, weight: .medium))
                        .foregroundStyle(Theme.ink)
                }
                Text(cachePathDisplay)
                    .font(Theme.mono(7.5))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack {
                    Spacer()
                    pillButton(L("清理", "Clear"), icon: "trash") {
                        ThumbnailCache.shared.clear()
                        refreshCacheSize()
                    }
                }
            }
        }
    }

    private var languageCard: some View {
        FeatureCard(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                microLabel("LANGUAGE")
                HStack(spacing: 12) {
                    Text(L("界面语言", "Interface language"))
                        .font(Theme.ui(11))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Button {
                        presentLanguageMenu()
                    } label: {
                        HStack(spacing: 6) {
                            Text(languageTitle)
                                .font(Theme.ui(10, weight: .medium))
                                .foregroundStyle(Theme.ink)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 7, weight: .semibold))
                                .foregroundStyle(Theme.muted)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 9).fill(Theme.ink.opacity(0.045)))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.hairline, lineWidth: 1))
                        .contentShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var languageTitle: String {
        switch store.settings.language {
        case nil: return L("跟随系统", "System")
        case "zh-Hans": return "简体中文"
        case "zh-Hant": return "繁體中文"
        case "en": return "English"
        case "ja": return "日本語"
        case "ko": return "한국어"
        case "de": return "Deutsch"
        case "fr": return "Français"
        case "es": return "Español"
        case "pt": return "Português"
        case "ru": return "Русский"
        case "it": return "Italiano"
        default: return store.settings.language ?? L("跟随系统", "System")
        }
    }

    private func presentLanguageMenu() {
        let options: [(String?, String)] = [
            (nil, L("跟随系统", "System")),
            ("zh-Hans", "简体中文"),
            ("zh-Hant", "繁體中文"),
            ("en", "English"),
            ("ja", "日本語"),
            ("ko", "한국어"),
            ("de", "Deutsch"),
            ("fr", "Français"),
            ("es", "Español"),
            ("pt", "Português"),
            ("ru", "Русский"),
            ("it", "Italiano")
        ]
        let items = options.map { code, label in
            NativeMenu.Item.action(label) {
                store.setLanguage(code)
            }
        }
        NativeMenu.show(items)
    }

    private var behaviorCard: some View {
        FeatureCard(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                microLabel("BEHAVIOR")
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("关闭面板时停用全部字体", "Deactivate all fonts when closing the panel"))
                            .font(Theme.ui(11))
                            .foregroundStyle(Theme.ink)
                        Text(L("字体文件留在字体库里，只是暂时不注册到系统", "Font files stay in the library; they are only unregistered from the system."))
                            .font(Theme.ui(9))
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    SpecimenSwitch(isOn: Binding(
                        get: { store.settings.closePopoverUnloads },
                        set: { store.setClosePopoverUnloads($0) }
                    ))
                }
            }
        }
    }

    private var cachePathDisplay: String {
        (ThumbnailCache.shared.directory?.path ?? "—")
            .replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    private var cacheSizeText: String {
        if cacheBytes == 0 { return L("空", "Empty") }
        let mb = Double(cacheBytes) / 1024 / 1024
        return mb >= 1 ? String(format: "%.1f MB", mb) : String(format: "%.0f KB", Double(cacheBytes) / 1024)
    }

    private func refreshCacheSize() {
        DispatchQueue.global(qos: .utility).async {
            let size = ThumbnailCache.shared.diskSize()
            DispatchQueue.main.async { cacheBytes = size }
        }
    }
}
