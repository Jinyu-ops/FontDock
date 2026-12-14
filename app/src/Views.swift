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
        switch use {
        case .allowed:
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 8.5, weight: .semibold))
        case .denied:
            Image(systemName: "xmark.octagon.fill")
                .font(.system(size: 8, weight: .semibold))
        case .unknown:
            Image(systemName: "questionmark.circle")
                .font(.system(size: 8, weight: .semibold))
        }
        Text(licenseText(for: family))
            .font(Theme.ui(8.5, weight: .semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
    .foregroundStyle(tint)
    .padding(.horizontal, 8)
    .padding(.vertical, 3)
    .fixedSize()
    .background(Capsule().fill(tint.opacity(0.12)))
    .overlay(Capsule().stroke(tint.opacity(0.3), lineWidth: 0.6))
}

func licenseTint(_ use: CommercialUse) -> Color {
    switch use {
    case .allowed: return Color.green.opacity(0.85)
    case .denied: return Color.red.opacity(0.85)
    case .unknown: return Theme.muted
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
    @Environment(\.colorScheme) private var colorScheme
    var onOpenLibrary: (() -> Void)? = nil
    var onSizeChange: ((CGFloat) -> Void)? = nil

    @State private var selected: String?
    @State private var quickFilter: QuickFilter = .all
    @State private var selectedWeights: [String: Int] = [:]
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            filterBar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            sampleBar
            content
            Rectangle().fill(Theme.hairline).frame(height: 1)
            footer
        }
        .frame(width: 380)
        .background(Theme.paper)
        .id(colorScheme)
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

    private var searchBar: some View {
        HStack(spacing: 10) {
            Text("⌕")
                .font(Theme.serif(19))
                .foregroundStyle(Theme.muted)

            TextField("", text: $store.search, prompt: Text(L("搜索字体…", "Search fonts…")).foregroundColor(Theme.muted))
                .textFieldStyle(.plain)
                .font(Theme.ui(14))
                .foregroundStyle(Theme.ink)
                .focused($searchFocused)

            Text("⌘F")
                .font(Theme.mono(8))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(Theme.hairline, lineWidth: 1)
                )
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    private var filterBar: some View {
        HStack(spacing: 16) {
            ForEach(QuickFilter.allCases) { filter in
                Button {
                    quickFilter = filter
                } label: {
                    Text(filter.label)
                        .font(Theme.ui(9, weight: quickFilter == filter ? .medium : .regular))
                        .foregroundStyle(quickFilter == filter ? Theme.ink : Theme.muted)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(quickFilter == filter ? Theme.accent : Color.clear)
                                .frame(height: 1)
                                .offset(y: 3)
                        }
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private var sampleBar: some View {
        HStack(spacing: 8) {
            Text(L("预览", "Preview"))
                .font(Theme.ui(8.5, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .frame(minWidth: 28, alignment: .leading)

            TextField("", text: sampleBinding(store), prompt: Text(L("输入文字，实时看效果…", "Type text to preview…")).foregroundColor(Theme.muted))
                .textFieldStyle(.plain)
                .font(Theme.ui(12))
                .foregroundStyle(Theme.ink)

            if !store.settings.sampleText.isEmpty {
                Button(L("清除", "Clear")) {
                    store.setSampleText("")
                }
                .buttonStyle(.plain)
                .font(Theme.ui(9))
                .foregroundStyle(Theme.accent)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 7)
        .background(Theme.paper2.opacity(0.5))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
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
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, 40)
        } else if visibleFamilies.isEmpty {
            Text(L("没有匹配的字体", "No matching fonts"))
                .font(Theme.serif(18))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 30)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(visibleFamilies.enumerated()), id: \.element.name) { index, family in
                        popoverRow(family, index: index)
                        Rectangle().fill(Theme.hairline).frame(height: 1)
                    }
                }
            }
            .frame(maxHeight: .infinity)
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
        return HStack(alignment: .top, spacing: 12) {
            Text(String(format: "%02d", index + 1))
                .font(Theme.mono(8))
                .foregroundStyle(Theme.muted.opacity(0.8))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(width: 26, alignment: .leading)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 4) {
                let preview = previewText(for: family, store: store)
                SpecimenTextView(
                    filePath: file?.path ?? "",
                    faceIndex: file?.faceIndex ?? 0,
                    text: preview.isEmpty ? displayName(family) : preview,
                    fontSize: 20,
                    color: Theme.nsInk
                )
                .frame(height: 24)
                .allowsHitTesting(false)

                if family.weights.count > 1 {
                    HStack(spacing: 3) {
                        ForEach(Array(family.weights.prefix(6)), id: \.self) { weight in
                            let on = (selectedWeights[family.name] ?? family.representativeFile?.weight) == weight
                            Button {
                                selectedWeights[family.name] = weight
                            } label: {
                                Text("\(weight)")
                                    .font(Theme.mono(7.5))
                                    .foregroundStyle(on ? Theme.accent : Theme.muted)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(on ? Theme.accent.opacity(0.12) : Color.clear))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        if family.weights.count > 6 {
                            Text("…")
                                .font(Theme.mono(7))
                                .foregroundStyle(Theme.muted)
                                .fixedSize()
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 4) {
                licenseIcon(for: family)
                qualityBadge(family.representativeFile?.quality)
            }

            SpecimenSwitch(isOn: Binding(
                get: { family.active },
                set: { store.setActive(family, $0) }
            ))
            .padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 11)
        .background(rowBackground(family))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            NotificationCenter.default.post(name: .fontdockOpenDetail, object: family.name)
        }
        .onTapGesture { selected = family.name }
        .contextMenu { AIBriefMenu(family: family, onEditTags: { editTags(for: family, store: store) }, onEditHint: { editHint(for: family, store: store) }) }
    }

    private func rowBackground(_ family: FontFamily) -> Color {
        if selected == family.name { return Theme.accent.opacity(0.07) }
        if family.active { return Theme.accent.opacity(0.04) }
        return Color.clear
    }

    private var footer: some View {
        HStack(spacing: 16) {
            Button {
                onOpenLibrary?()
                NotificationCenter.default.post(name: .fontdockOpenAIPage, object: nil)
            } label: {
                HStack(spacing: 4) {
                    Circle().fill(Theme.accent).frame(width: 4, height: 4)
                    Text("MCP")
                        .font(Theme.mono(8))
                        .foregroundStyle(Theme.muted)
                }
            }
            .buttonStyle(.plain)

            Text(L("\(store.activeCount) 个已激活", "\(store.activeCount) active"))
                .font(Theme.ui(9))
                .foregroundStyle(Theme.muted)

            Spacer()

            Button(L("全部激活", "Activate all")) {
                store.activateAll()
            }
            .buttonStyle(.plain)
            .font(Theme.ui(9, weight: .medium))
            .foregroundStyle(Theme.accent)

            Button(L("全部停用", "Deactivate all")) {
                store.deactivateAll()
            }
            .buttonStyle(.plain)
            .font(Theme.ui(9, weight: .medium))
            .foregroundStyle(Theme.accent)
        }
        .padding(.horizontal, 20)
        .frame(height: 42)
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
        // 实测值（字号放大 1.35 后）：头尾约 200，每行约 95，最多 6 行
        let height: CGFloat
        if store.families.isEmpty {
            height = 316
        } else if visibleFamilies.isEmpty {
            height = 200
        } else {
            let rows = min(visibleFamilies.count, 6)
            height = 200 + CGFloat(rows) * 95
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

    var body: some View {
        VStack(spacing: 0) {
            topStrip
            header
            filterBlock
            previewBar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            list
            Rectangle().fill(Theme.hairline).frame(height: 1)
            footer
        }
        .background(Theme.paper)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .id(colorScheme)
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

    private var topStrip: some View {
        HStack {
            Text(L("FONTDOCK — 字体标本索引", "FONTDOCK — Type Specimen Index"))
                .font(Theme.ui(9, weight: .medium))
                .tracking(0.6)
                .foregroundStyle(Theme.muted)
            Spacer()
            Text(L("\(store.families.count) 款", "\(store.families.count) families"))
                .font(Theme.ui(10, weight: .medium))
                .tracking(0.4)
                .foregroundStyle(Theme.ink.opacity(0.6))
        }
        .padding(.leading, 28)
        .padding(.trailing, 28)
        .padding(.top, 30)
        .padding(.bottom, 4)
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            Text(L("字体库", "Library"))
                .font(Theme.serif(44))
                .tracking(-0.5)
                .foregroundStyle(Theme.ink)

            Spacer()

            HStack(spacing: 8) {
                TextField("", text: $store.search, prompt: Text(L("搜索…", "Search…")).foregroundColor(Theme.muted))
                    .textFieldStyle(.plain)
                    .font(Theme.ui(12))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 220)

                Text("⌘F")
                    .font(Theme.mono(8))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.bottom, 7)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Theme.hairline).frame(height: 1)
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var filterBlock: some View {
        VStack(spacing: 6) {
            chipLine(
                L("语言", "Language"),
                options: [.all, .zh, .zhHant, .mixed, .latin].map { FilterOption(value: $0, label: $0.label) },
                selected: languages,
                count: languageCount,
                onToggle: toggleLanguage
            )
            chipLine(
                "",
                options: [.ja, .ko, .cyrillic, .greek, .arabic, .thai, .vietnamese, .other]
                    .map { FilterOption(value: $0, label: $0.label) },
                selected: languages,
                count: languageCount,
                onToggle: toggleLanguage
            )
            filterRow(
                L("结构", "Structure"),
                options: CategoryFilter.allCases.map { FilterOption(value: $0, label: $0.label) },
                selected: category,
                count: categoryCount,
                onSelect: { category = $0 }
            )
            chipLine(
                L("风格", "Style"),
                options: FontStyleTag.automatic.map { FilterOption(value: $0, label: FontStyleTag.label($0)) },
                selected: styles,
                count: styleCount,
                onToggle: toggleStyle
            )
            chipLine(
                "",
                options: FontStyleTag.manualOnly.map { FilterOption(value: $0, label: FontStyleTag.label($0)) },
                selected: styles,
                count: styleCount,
                onToggle: toggleStyle
            )
            filterRow(
                L("状态", "Status"),
                options: [StatusFilter.all, .active, .inactive, .missing, .warning, .untagged]
                    .map { FilterOption(value: $0, label: $0.label) },
                selected: status,
                count: statusCount,
                onSelect: { status = $0 }
            )
            filterRow(
                L("商用", "License"),
                options: [.commercialAllowed, .commercialDenied, .commercialUnknown]
                    .map { FilterOption(value: $0, label: $0.label) },
                selected: status,
                count: statusCount,
                onSelect: { status = $0 }
            )

            if isFiltering {
                HStack {
                    Spacer()
                    Button(L("重置筛选", "Reset filters")) {
                        languages.removeAll()
                        styles.removeAll()
                        category = .all
                        status = .all
                        selection.removeAll()
                        detailTarget = nil
                    }
                    .buttonStyle(.plain)
                    .font(Theme.ui(9))
                    .foregroundStyle(Theme.accent)
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 6)
            }
        }
        .padding(.bottom, 4)
    }

    private func filterRow<Value: Hashable>(
        _ title: String,
        options: [FilterOption<Value>],
        selected: Value,
        count: @escaping (Value) -> Int,
        onSelect: @escaping (Value) -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(Theme.ui(8.5, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .frame(width: 32, alignment: .leading)

            // 零值选项不渲染（计数基于全量库，不会随筛选跳动）；当前选中项始终保留
            ForEach(options.filter { count($0.value) > 0 || selected == $0.value }) { option in
                Button {
                    onSelect(option.value)
                } label: {
                    filterPill(option.label, count: count(option.value), isOn: selected == option.value)
                }
                .buttonStyle(.plain)
            }

            Spacer()
        }
        .padding(.horizontal, 28)
    }

    /// 多选筛选行：点击切换；空集合表示「全部」。
    private func chipLine<Value: Hashable>(
        _ title: String,
        options: [FilterOption<Value>],
        selected: Set<Value>,
        count: @escaping (Value) -> Int,
        onToggle: @escaping (Value) -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(Theme.ui(8.5, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .frame(width: 32, alignment: .leading)

            ForEach(options.filter { count($0.value) > 0 || selected.contains($0.value) }) { option in
                Button {
                    onToggle(option.value)
                } label: {
                    filterPill(option.label, count: count(option.value), isOn: selected.contains(option.value))
                }
                .buttonStyle(.plain)
            }

            Spacer()
        }
        .padding(.horizontal, 28)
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

    private var previewBar: some View {
        HStack(spacing: 10) {
            Text(L("预览", "Preview"))
                .font(Theme.ui(8.5, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .frame(minWidth: 32, alignment: .leading)

            TextField("", text: sampleBinding(store), prompt: Text(L("输入文字，实时看效果…", "Type text to preview…")).foregroundColor(Theme.muted))
                .textFieldStyle(.plain)
                .font(Theme.ui(12))
                .foregroundStyle(Theme.ink)

            if !store.settings.sampleText.isEmpty {
                Button(L("清除", "Clear")) {
                    store.setSampleText("")
                }
                .buttonStyle(.plain)
                .font(Theme.ui(9))
                .foregroundStyle(Theme.accent)
            }

            Spacer()
        }
        .padding(.horizontal, 28)
        .frame(height: 30)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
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
        .frame(maxHeight: .infinity)
    }

    private func libraryRow(_ family: FontFamily, index: Int) -> some View {
        let file = selectedFile(family)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 18) {
                Button {
                    // 双击打开详情；单击只选中（用 AppKit 的 clickCount 判，比手势竞争稳）
                    if NSApp.currentEvent?.clickCount == 2 {
                        detailTarget = family
                    } else {
                        handleTap(family)
                    }
                } label: {
                    HStack(alignment: .top, spacing: 18) {
                        Text(String(format: "%02d", index + 1))
                            .font(Theme.mono(9))
                            .foregroundStyle(Theme.muted.opacity(0.8))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(width: 34, alignment: .leading)
                            .padding(.top, 10)

                        VStack(alignment: .leading, spacing: 4) {
                            // 有输入的预览文字就显示它，否则显示字体名。
                            let preview = previewText(for: family, store: store)
                            SpecimenTextView(
                                filePath: file?.path ?? "",
                                faceIndex: file?.faceIndex ?? 0,
                                text: preview.isEmpty ? displayName(family) : preview,
                                fontSize: 32,
                                color: Theme.nsInk
                            )
                            .frame(height: 38)
                            .allowsHitTesting(false)

                            if !family.tagList.isEmpty {
                                Text(family.tagList.joined(separator: " · "))
                                    .font(Theme.ui(8))
                                    .foregroundStyle(Theme.accent.opacity(0.85))
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 12)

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
                        .frame(width: 130, alignment: .leading)
                        .padding(.top, 6)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("\(displayName(family)), \(metaLine(family)), \(statusText(family))"))

                Menu {
                    AIBriefMenu(family: family, weight: selectedWeights[family.name], onEditTags: { editTags(for: family, store: store) }, onEditHint: { editHint(for: family, store: store) })
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 7.5, weight: .semibold))
                        Text("AI")
                            .font(Theme.ui(8.5, weight: .semibold))
                    }
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(Theme.accent.opacity(0.12))
                    )
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .padding(.top, 9)
                .help(L("复制给 AI", "Copy for AI"))

                Menu {
                    Button(L("在 Finder 中显示", "Reveal in Finder")) {
                        reveal(family)
                    }
                    Button(L("删除字体…", "Delete font…")) {
                        confirmDelete(family)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .padding(.top, 9)
                .help(L("更多", "More"))

                SpecimenSwitch(isOn: Binding(
                    get: { family.active },
                    set: { store.setActive(family, $0) }
                ))
                .padding(.top, 9)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 14)

            if family.weights.count > 1 {
                weightStrip(family)
                    .padding(.leading, 66)
                    .padding(.trailing, 28)
                    .padding(.bottom, 8)
            }

        }
        .background(rowBackground(family))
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

    private func weightStrip(_ family: FontFamily) -> some View {
        let selected = selectedWeights[family.name] ?? family.representativeFile?.weight ?? 400
        return HStack(spacing: 4) {
            ForEach(family.weights, id: \.self) { weight in
                Button {
                    selectedWeights[family.name] = weight
                } label: {
                    Text("\(weight)")
                        .font(Theme.mono(8.5))
                        .foregroundStyle(selected == weight ? Theme.accent : Theme.muted)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule().fill(selected == weight ? Theme.accent.opacity(0.12) : Color.clear)
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(family.files.first(where: { $0.weight == weight })?.style ?? L("切换预览字重", "Preview this weight"))
            }
            if family.files.contains(where: { $0.isVariable == true }) {
                Text(L("可变", "Variable"))
                    .font(Theme.ui(8))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Button {
                NotificationCenter.default.post(name: .fontdockOpenAIPage, object: nil)
            } label: {
                HStack(spacing: 5) {
                    Circle().fill(Theme.accent).frame(width: 4, height: 4)
                    Text("MCP \(MCP.toolCount) tools · LOCAL · 0 cloud")
                        .font(Theme.mono(7.5))
                        .foregroundStyle(Theme.muted)
                    if let latestAIActivity {
                        Text(L("· 最近调用 \(relativeTime(latestAIActivity.at))", "· last call \(relativeTime(latestAIActivity.at))"))
                            .font(Theme.mono(7.5))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            .buttonStyle(.plain)

            Text(L("⌘O 导入字体", "⌘O Import fonts"))
                .font(Theme.ui(8.5))
                .foregroundStyle(Theme.muted)

            if !selection.isEmpty {
                Rectangle().fill(Theme.hairline).frame(width: 1, height: 12)
                Text(L("已选 \(selection.count) 个", "\(selection.count) selected"))
                    .font(Theme.ui(9.5, weight: .medium))
                    .foregroundStyle(Theme.ink)
                Button {
                    store.setActive(selectedFamilies, true)
                } label: {
                    Text(L("激活", "Activate"))
                        .font(Theme.ui(9.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3.5)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                Button(L("停用", "Deactivate")) { store.setActive(selectedFamilies, false) }
                    .buttonStyle(.plain)
                    .font(Theme.ui(9.5, weight: .medium))
                    .foregroundStyle(Theme.accent)
                Button(L("移除", "Remove")) { confirmRemoveSelection() }
                    .buttonStyle(.plain)
                    .font(Theme.ui(9.5, weight: .medium))
                    .foregroundStyle(Color.red.opacity(0.8))
            }

            Spacer()
            Text(L("\(visibleFamilies.count) 个可见", "\(visibleFamilies.count) visible"))
                .font(Theme.ui(10, weight: .semibold))
                .foregroundStyle(Theme.ink.opacity(0.65))
        }
        .padding(.horizontal, 28)
        .frame(height: 34)
    }

    private func refreshAIActivity() {
        latestAIActivity = AIActivityLog.recent(store: store, limit: 1).first
    }

    private func relativeTime(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private func rowBackground(_ family: FontFamily) -> Color {
        if selection.contains(family.name) { return Theme.accent.opacity(0.07) }
        if family.active { return Theme.accent.opacity(0.035) }
        return Color.clear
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
    @Environment(\.colorScheme) private var colorScheme
    @State private var cacheBytes: Int64 = 0

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Text(L("设置", "Settings"))
                    .font(Theme.serif(30))
                    .foregroundStyle(Theme.ink)
                    .padding(.bottom, 6)

                sectionLabel(L("字体库", "Library"))
                HStack(spacing: 12) {
                    Text(store.libraryPathDisplay)
                        .font(Theme.mono(9))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button(L("导入字体…", "Import fonts…")) {
                        if let urls = FontPicker.pick() {
                            store.importFonts(urls)
                        }
                    }
                    .buttonStyle(.plain)
                    .font(Theme.ui(10, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    Button(L("更改…", "Change…")) {
                        if let url = FontPicker.pickDirectory() {
                            store.setLibraryPath(url)
                        }
                    }
                    .buttonStyle(.plain)
                    .font(Theme.ui(10, weight: .medium))
                    .foregroundStyle(Theme.accent)
                }

                sectionLabel(L("缓存", "Cache"))
                HStack(spacing: 12) {
                    Text(cachePathDisplay)
                        .font(Theme.mono(9))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Text(cacheSizeText)
                        .font(Theme.mono(9))
                        .foregroundStyle(Theme.muted)
                    Button(L("清理", "Clear")) {
                        ThumbnailCache.shared.clear()
                        refreshCacheSize()
                    }
                    .buttonStyle(.plain)
                    .font(Theme.ui(10, weight: .medium))
                    .foregroundStyle(Theme.accent)
                }
                .onAppear { refreshCacheSize() }

                sectionLabel(L("挂载目录", "Mounted folders"))
                VStack(alignment: .leading, spacing: 6) {
                    if store.settings.mountedPaths.isEmpty {
                        Text(L("未挂载目录", "No mounted folders"))
                            .font(Theme.ui(9))
                            .foregroundStyle(Theme.muted)
                    }
                    ForEach(store.settings.mountedPaths, id: \.self) { path in
                        HStack(spacing: 8) {
                            Text(path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                                .font(Theme.mono(8.5))
                                .foregroundStyle(Theme.muted)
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
                    }
                    Button(L("添加目录…", "Add folder…")) {
                        if let url = FontPicker.pickDirectory() {
                            store.addMountedFolder(url)
                        }
                    }
                    .buttonStyle(.plain)
                    .font(Theme.ui(10, weight: .medium))
                    .foregroundStyle(Theme.accent)
                }

                sectionLabel(L("语言", "Language"))
                HStack(spacing: 12) {
                    Text(L("界面语言", "Interface language"))
                        .font(Theme.ui(11))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Picker("", selection: Binding(
                        get: { store.settings.language },
                        set: { store.setLanguage($0) }
                    )) {
                        Text(L("跟随系统", "System")).tag(String?.none)
                        Text("简体中文").tag(String?.some("zh-Hans"))
                        Text("繁體中文").tag(String?.some("zh-Hant"))
                        Text("English").tag(String?.some("en"))
                        Text("日本語").tag(String?.some("ja"))
                        Text("한국어").tag(String?.some("ko"))
                        Text("Deutsch").tag(String?.some("de"))
                        Text("Français").tag(String?.some("fr"))
                        Text("Español").tag(String?.some("es"))
                        Text("Português").tag(String?.some("pt"))
                        Text("Русский").tag(String?.some("ru"))
                        Text("Italiano").tag(String?.some("it"))
                    }
                    .labelsHidden()
                    .frame(width: 180)
                }

                sectionLabel(L("行为", "Behavior"))
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("关闭面板时停用全部字体", "Deactivate all fonts when closing the panel"))
                            .font(Theme.ui(11))
                            .foregroundStyle(Theme.ink)
                        Text(L("字体文件留在字体库里，只是暂时不注册到系统", "Font files stay in the library; they are only unregistered from the system."))
                            .font(Theme.ui(9))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    SpecimenSwitch(isOn: Binding(
                        get: { store.settings.closePopoverUnloads },
                        set: { store.setClosePopoverUnloads($0) }
                    ))
                    .padding(.top, 2)
                }

                HStack(spacing: 14) {
                    Button(L("重新扫描", "Rescan")) { store.rescan() }
                        .buttonStyle(.plain)
                        .font(Theme.ui(10, weight: .medium))
                        .foregroundStyle(Theme.accent)
                    if store.isWorking {
                        ProgressView(value: store.workProgress)
                            .frame(width: 120)
                        Text(store.workLabel)
                            .font(Theme.ui(9))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer()
                }
            }
            .frame(maxWidth: 880, alignment: .leading)
            .padding(.horizontal, 28)
            .padding(.top, 12)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(colorScheme)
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

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(Theme.ui(8.5, weight: .semibold))
            .tracking(0.5)
            .foregroundStyle(Theme.muted)
    }
}
