import SwiftUI
import AppKit

/// 单个字体的详情与管理弹窗。
/// 先看它长什么样、适合什么；元数据分两层，常用的人能改，工程字段收进「文件信息」。
struct FontDetailSheet: View {
    @ObservedObject var store: FontStore
    let familyName: String
    var onClose: () -> Void

    @State private var editing: Field?
    @State private var draft = ""
    @State private var draftStyles = Set<String>()
    @State private var confirmDelete = false
    @State private var showFileInfo = false

    private enum Field: String, Identifiable {
        case displayName
        case category
        case license
        case note
        case usageHint
        case tags
        case styles

        var id: String { rawValue }
    }

    private var family: FontFamily? {
        store.families.first { $0.name == familyName }
    }

    var body: some View {
        if let family {
            content(family)
        } else {
            // 刚被删掉：弹窗自己收起来。
            Color.clear
                .frame(width: 1, height: 1)
                .onAppear { onClose() }
        }
    }

    private func content(_ family: FontFamily) -> some View {
        let file = family.representativeFile
        return VStack(alignment: .leading, spacing: 0) {
            header(family)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            hintBlock(family)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            styleBlock(family)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            qualityBlock(family)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            metaBlock(family)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            fileBlock(family, file: file)
            footer(family)
        }
        .frame(width: 640)
        .background(Theme.paper)
        .alert(
            L("删除「\(displayName(family))」？", "Delete “\(displayName(family))”?"),
            isPresented: $confirmDelete
        ) {
            if canDeleteFiles(family) {
                Button(L("删除字体和文件", "Delete font and file"), role: .destructive) {
                    delete(family, files: true)
                }
            }
            Button(L("仅从字体库移除", "Remove from library")) {
                delete(family, files: false)
            }
            Button(L("取消", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("文件会移到废纸篓，可以恢复。", "The file goes to Trash and can be recovered."))
        }
    }

    // MARK: 顶部

    private func header(_ family: FontFamily) -> some View {
        let file = family.representativeFile
        let use = commercialUse(for: family)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer()
                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
                .help(L("关闭", "Close"))
            }
            .padding(.top, 14)

            SpecimenTextView(
                filePath: file?.path ?? "",
                faceIndex: file?.faceIndex ?? 0,
                text: displayName(family),
                fontSize: 44,
                color: Theme.nsInk
            )
            .frame(height: 64)
            .padding(.top, 2)

            if let file {
                SpecimenTextView(
                    filePath: file.path,
                    faceIndex: file.faceIndex ?? 0,
                    text: specimenSample(family),
                    fontSize: 15,
                    color: Theme.nsMuted
                )
                .frame(height: 24)
            }

            HStack(spacing: 8) {
                Text(languageLabel(family.primaryLanguage))
                Text("·")
                Text(categoryLabel(family.effectiveCategory))
                Text("·")
                Text(family.weights.count > 1
                     ? L("\(family.weights.count) 个字重", "\(family.weights.count) weights")
                     : L("1 个字重", "1 weight"))
                Text("·")
                Text(licenseText(for: family))
                    .foregroundStyle(licenseTint(use))
            }
            .font(Theme.ui(9.5))
            .foregroundStyle(Theme.muted)
            .padding(.top, 8)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 18)
    }

    // MARK: 适合什么 + 标签

    private func hintBlock(_ family: FontFamily) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L("适合什么", "Best for"))
                    .font(Theme.ui(9, weight: .semibold))
                    .tracking(0.4)
                    .foregroundStyle(Theme.muted)
                Spacer()
                if editing != .usageHint {
                    editButton(.usageHint, value: family.usageHint ?? "")
                }
            }

            Group {
            if editing == .usageHint {
                TextEditor(text: $draft)
                    .font(Theme.ui(11.5))
                    .scrollContentBackground(.hidden)
                    .frame(height: 54)
                    .padding(6)
                    .background(Theme.paper2)
                    .overlay(Rectangle().fill(Theme.hairline).frame(height: 1), alignment: .bottom)
                editActions(.usageHint, family: family)
            } else {
                Text(family.usageHint.flatMap { $0.isEmpty ? nil : $0 }
                     ?? L("写一句它适合什么场景，AI 选字时会参考。",
                          "One line about where it works; AI reads this too."))
                    .font(family.usageHint == nil ? Theme.ui(11) : Theme.ui(11.5))
                    .foregroundStyle(family.usageHint == nil ? Theme.muted : Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            }
            .padding(.top, -4)

            HStack(spacing: 6) {
                Text(L("标签", "Tags"))
                    .font(Theme.ui(9))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 32, alignment: .leading)
                if editing == .tags {
                    TextField(L("用逗号分开", "Comma separated"), text: $draft)
                        .textFieldStyle(.plain)
                        .font(Theme.ui(10.5))
                        .onSubmit { commit(.tags, family: family) }
                        .onExitCommand { editing = nil }
                    editActions(.tags, family: family)
                } else {
                    if family.tagList.isEmpty {
                        Button {
                            editing = .tags
                            draft = ""
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "plus")
                                    .font(.system(size: 8, weight: .semibold))
                                Text(L("加标签", "Add tags"))
                                    .font(Theme.ui(9.5))
                            }
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        Spacer(minLength: 0)
                    } else {
                        ForEach(family.tagList, id: \.self) { tag in
                            Text(tag)
                                .font(Theme.ui(9))
                                .foregroundStyle(Theme.accent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Theme.accent.opacity(0.1)))
                        }
                        Spacer(minLength: 0)
                        editButton(.tags, value: family.tagList.joined(separator: ", "))
                    }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    // MARK: 风格

    private func styleBlock(_ family: FontFamily) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("风格", "Style"))
                    .font(Theme.ui(9, weight: .semibold))
                    .tracking(0.4)
                    .foregroundStyle(Theme.muted)
                Spacer()
                if editing != .styles {
                    Button {
                        editing = .styles
                        draftStyles = Set(family.effectiveStyles)
                    } label: {
                        Text(L("编辑", "Edit"))
                            .font(Theme.ui(9))
                            .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                }
            }

            if editing == .styles {
                VStack(alignment: .leading, spacing: 6) {
                    styleChips(Set(FontStyleTag.automatic), family: family)
                    styleChips(Set(FontStyleTag.manualOnly), family: family)
                }
                HStack(spacing: 10) {
                    Button(L("保存", "Save")) { commitStyles(family) }
                        .buttonStyle(.plain)
                        .font(Theme.ui(9, weight: .medium))
                        .foregroundStyle(Theme.accent)
                    Button(L("取消", "Cancel")) { editing = nil }
                        .buttonStyle(.plain)
                        .font(Theme.ui(9))
                        .foregroundStyle(Theme.muted)
                }
            } else if family.effectiveStyles.isEmpty {
                Text(L("没识别到风格，可以手动加。", "No style detected; add manually."))
                    .font(Theme.ui(10))
                    .foregroundStyle(Theme.muted)
            } else {
                HStack(spacing: 6) {
                    ForEach(family.effectiveStyles, id: \.self) { tag in
                        Text(FontStyleTag.label(tag))
                            .font(Theme.ui(9))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.accent.opacity(0.1)))
                    }
                    if let confidence = family.styleConfidence, confidence != "high" {
                        Text(confidence == "low" ? L("不确定", "Unsure") : L("较可靠", "Likely"))
                            .font(Theme.ui(8.5))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer()
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private func styleChips(_ tags: Set<String>, family: FontFamily) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(tags).sorted(), id: \.self) { tag in
                let on = draftStyles.contains(tag)
                Button {
                    if on { draftStyles.remove(tag) } else { draftStyles.insert(tag) }
                } label: {
                    Text(FontStyleTag.label(tag))
                        .font(Theme.ui(9, weight: on ? .medium : .regular))
                        .foregroundStyle(on ? .white : Theme.muted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(on ? Theme.accent : Theme.paper2))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func commitStyles(_ family: FontFamily) {
        store.setStyles(family.name, Array(draftStyles))
        editing = nil
    }

    // MARK: 体检

    /// 标注「别用 / 注意」的字体，理由要直接摆出来，不能藏在折叠区或 hover 里。
    private func qualityBlock(_ family: FontFamily) -> some View {
        let quality = family.representativeFile?.quality
        let tier = quality?.tier ?? "unknown"
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L("体检", "Health"))
                    .font(Theme.ui(9, weight: .semibold))
                    .tracking(0.4)
                    .foregroundStyle(Theme.muted)
                Spacer()
                if quality != nil {
                    Text(qualityLabel(tier))
                        .font(Theme.ui(9, weight: .medium))
                        .foregroundStyle(qualityTint(tier))
                }
            }
            if let quality {
                if tier == "ok" {
                    Text(quality.summary)
                        .font(Theme.ui(11))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    // 有问题的字体：逐条列具体原因，不再重复一句总结。
                    ForEach(quality.checks.filter { $0.level != "ok" }, id: \.id) { check in
                        HStack(alignment: .top, spacing: 8) {
                            Circle()
                                .fill(qualityTint(check.level))
                                .frame(width: 5, height: 5)
                                .padding(.top, 5)
                            Text(check.summary)
                                .font(Theme.ui(10.5))
                                .foregroundStyle(qualityTint(check.level))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            } else {
                Text(L("还没体检过，可以在设置里「重新扫描」补上。", "Not audited yet; run Rescan in Settings."))
                    .font(Theme.ui(10))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    // MARK: 可改的元数据

    private func metaBlock(_ family: FontFamily) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            editableRow(
                L("显示名", "Display name"),
                value: family.displayName ?? "",
                placeholder: family.name,
                field: .displayName,
                family: family
            )
            editableRow(
                L("类别", "Category"),
                value: categoryLabel(family.effectiveCategory),
                editValue: family.effectiveCategory ?? "other",
                field: .category,
                family: family
            )
            editableRow(
                L("商用", "Commercial"),
                value: licenseText(for: family),
                editValue: licenseCode(for: family),
                field: .license,
                family: family
            )
            editableRow(
                L("许可备注", "License note"),
                value: family.licenseNote ?? "",
                placeholder: L("为什么这么判断、出处", "Why, and where it comes from"),
                field: .note,
                family: family
            )
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
    }

    // MARK: 文件信息

    private func fileBlock(_ family: FontFamily, file: FontFile?) -> some View {
        let info = licenseInfo(for: family)
        return VStack(alignment: .leading, spacing: 0) {
            DisclosureGroup(isExpanded: $showFileInfo) {
                VStack(alignment: .leading, spacing: 6) {
                    if let file {
                        infoLine(L("家族名", "Family"), file.family)
                        infoLine("PostScript", file.postScriptName)
                        infoLine(L("字重 / 宽度", "Weight / width"),
                                 "\(file.weight ?? 400) / \(file.width ?? 100)")
                        infoLine(L("字形数", "Glyphs"), "\(file.glyphCount ?? 0)")
                        infoLine(L("可变", "Variable"), file.isVariable == true ? L("是", "Yes") : L("否", "No"))
                        if let embedding = file.embeddingType {
                            infoLine(L("嵌入", "Embedding"), "\(embedding)")
                        }
                        infoLine(L("来源", "Source"), sourceLabel(file.sourceID))
                        infoLine(L("路径", "Path"), file.path)
                        if let sha = file.sha256 {
                            infoLine("SHA-256", String(sha.prefix(24)) + "…")
                        }
                    }
                    if let copyright = info.copyright, !copyright.isEmpty {
                        infoLine(L("版权", "Copyright"), copyright)
                    }
                }
                .padding(.top, 8)
            } label: {
                Text(L("文件信息", "File info"))
                    .font(Theme.ui(9, weight: .semibold))
                    .tracking(0.4)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }

    // MARK: 底部操作

    private func footer(_ family: FontFamily) -> some View {
        HStack(spacing: 18) {
            Button(L("复制给 AI", "Copy for AI")) {
                AIBrief.copy(AIBrief.briefText(family))
            }
            .buttonStyle(.plain)
            .font(Theme.ui(10, weight: .medium))
            .foregroundStyle(Theme.accent)

            Button(L("在 Finder 中显示", "Reveal in Finder")) {
                if let file = family.representativeFile {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: file.path)])
                }
            }
            .buttonStyle(.plain)
            .font(Theme.ui(10))
            .foregroundStyle(Theme.muted)

            Spacer()

            Button {
                confirmDelete = true
            } label: {
                Text(L("删除字体", "Delete font"))
                    .font(Theme.ui(10, weight: .medium))
                    .foregroundStyle(Color.red.opacity(0.8))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    // MARK: 行

    private func editableRow(
        _ label: String,
        value: String,
        placeholder: String = "",
        editValue: String? = nil,
        field: Field,
        family: FontFamily
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(Theme.ui(9.5))
                .foregroundStyle(Theme.muted)
                .frame(width: 64, alignment: .leading)

            if editing == field {
                switch field {
                case .category:
                    Picker("", selection: $draft) {
                        ForEach(categoryOptions, id: \.0) { code, name in
                            Text(name).tag(code)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 150)
                case .license:
                    Picker("", selection: $draft) {
                        Text(L("可商用", "Commercial")).tag("allowed")
                        Text(L("不可商用", "Not commercial")).tag("denied")
                        Text(L("未知", "Unknown")).tag("unknown")
                    }
                    .labelsHidden()
                    .frame(width: 170)
                default:
                    TextField(placeholder, text: $draft)
                        .textFieldStyle(.plain)
                        .font(Theme.ui(11))
                        .onSubmit { commit(field, family: family) }
                        .onExitCommand { editing = nil }
                }
                editActions(field, family: family)
            } else {
                Text(value.isEmpty ? (placeholder.isEmpty ? L("未填写", "Not set") : placeholder) : value)
                    .font(Theme.ui(11))
                    .foregroundStyle(value.isEmpty ? Theme.muted : Theme.ink)
                    .lineLimit(2)
                    .textSelection(.enabled)
                Spacer(minLength: 0)
                editButton(field, value: value, editValue: editValue)
            }
        }
        .padding(.vertical, 6)
    }

    private func editButton(_ field: Field, value: String, editValue: String? = nil) -> some View {
        let isEmpty = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return Button {
            editing = field
            // 展示文案和存储 code 可能不同（如类别/商用）；编辑时要用 code，避免把中文写进 library.json。
            draft = editValue ?? value
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isEmpty ? "plus" : "square.and.pencil")
                    .font(.system(size: 9, weight: .medium))
                Text(isEmpty ? L("填写", "Add") : L("编辑", "Edit"))
                    .font(Theme.ui(9.5, weight: .medium))
            }
            .foregroundStyle(isEmpty ? Theme.accent : Theme.muted)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(isEmpty ? Theme.accent.opacity(0.1) : Color.clear))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(isEmpty ? L("填写", "Add") : L("编辑", "Edit"))
    }

    private func licenseCode(for family: FontFamily) -> String {
        switch commercialUse(for: family) {
        case .allowed: return "allowed"
        case .denied: return "denied"
        case .unknown: return "unknown"
        }
    }

    private func editActions(_ field: Field, family: FontFamily) -> some View {
        HStack(spacing: 10) {
            Button(L("保存", "Save")) { commit(field, family: family) }
                .buttonStyle(.plain)
                .font(Theme.ui(9, weight: .medium))
                .foregroundStyle(Theme.accent)
            Button(L("取消", "Cancel")) { editing = nil }
                .buttonStyle(.plain)
                .font(Theme.ui(9))
                .foregroundStyle(Theme.muted)
        }
    }

    private var categoryOptions: [(String, String)] {
        [
            ("sans", L("无衬线", "Sans")),
            ("serif", L("衬线", "Serif")),
            ("monospace", L("等宽", "Mono")),
            ("script", L("手写", "Script")),
            ("display", L("展示", "Display")),
            ("other", L("其他", "Other"))
        ]
    }

    private func infoLine(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(Theme.ui(9))
                .foregroundStyle(Theme.muted)
                .frame(width: 78, alignment: .leading)
            Text(value)
                .font(Theme.mono(8.5))
                .foregroundStyle(Theme.muted)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
    }

    // MARK: 提交

    private func commit(_ field: Field, family: FontFamily) {
        switch field {
        case .displayName:
            store.setDisplayName(family.name, draft)
        case .category:
            store.setCategoryOverride(family.name, draft)
        case .license:
            store.setLicenseOverride(family.name, draft, note: family.licenseNote)
        case .note:
            store.setLicenseOverride(family.name, family.licenseOverride, note: draft)
        case .usageHint:
            store.setUsageHint(family.name, draft)
        case .tags:
            store.setTags(family.name, draft.split(separator: ",").map(String.init))
        case .styles:
            store.setStyles(family.name, Array(draftStyles))
        }
        editing = nil
    }

    private func canDeleteFiles(_ family: FontFamily) -> Bool {
        family.files.first?.sourceID == "managed"
    }

    private func delete(_ family: FontFamily, files: Bool) {
        store.deleteFamily(family.name, removeFiles: files)
        onClose()
    }
}
