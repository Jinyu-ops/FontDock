import SwiftUI
import AppKit

// MARK: - AI activity

struct AIActivity: Identifiable {
    let id = UUID()
    let at: Date
    let client: String
    let tool: String
    let ok: Bool
    let summary: String
    let path: String
}

enum AIActivityLog {
    static func recent(store: FontStore, limit: Int = 12) -> [AIActivity] {
        let url = store.dataRoot.appendingPathComponent("activity.jsonl")
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8) else {
            return []
        }

        let parser = ISO8601DateFormatter()
        var items: [AIActivity] = []

        for line in text.split(separator: "\n").reversed() {
            guard items.count < limit else { break }
            guard let lineData = String(line).data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                continue
            }
            let at = parser.date(from: object["at"] as? String ?? "") ?? Date.distantPast
            items.append(AIActivity(
                at: at,
                client: object["client"] as? String ?? "unknown",
                tool: object["tool"] as? String ?? "",
                ok: object["ok"] as? Bool ?? false,
                summary: object["summary"] as? String ?? "",
                path: object["path"] as? String ?? ""
            ))
        }
        return items
    }
}

// MARK: - Copy helpers

enum AIBrief {
    static var binaryPath: String {
        Bundle.main.executableURL?.path ?? CommandLine.arguments.first ?? "fontdock"
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func fileFor(_ family: FontFamily, weight: Int?) -> FontFile? {
        guard let weight else { return family.representativeFile }
        return family.files.first(where: { $0.weight == weight }) ?? family.representativeFile
    }

    static func briefJSON(_ family: FontFamily, weight: Int? = nil) -> String {
        guard let file = fileFor(family, weight: weight) else { return "{}" }
        let effectiveWeight = weight ?? file.weight ?? 400
        let payload: [String: Any] = [
            "familyId": family.name,
            "family": family.name,
            "localizedName": family.localizedName ?? "",
            "faceId": file.postScriptName,
            "path": file.path,
            "weight": effectiveWeight,
            "style": file.style,
            "variable": file.isVariable == true,
            "language": family.primaryLanguage,
            "category": file.category ?? "other",
            "license": licenseLabel(file),
            "copyright": file.copyright ?? "",
            "embedding": embeddingLabel(file.embeddingType),
            "weights": family.weights,
            "tags": family.tagList
        ]
        return prettyJSON(payload)
    }

    static func briefText(_ family: FontFamily, weight: Int? = nil) -> String {
        guard let file = fileFor(family, weight: weight) else { return family.name }
        let effectiveWeight = weight ?? file.weight ?? 400
        var lines: [String] = []
        lines.append("用「\(family.localizedName ?? family.name)」帮我做设计。")
        lines.append("")
        lines.append("字体信息：")
        lines.append("- 名称：\(family.localizedName ?? family.name)（\(file.postScriptName)）")
        lines.append("- 字重：\(effectiveWeight)（家族 \(family.weights.map(String.init).joined(separator: "、"))）")
        lines.append("- 语言：\(languageText(family.primaryLanguage))")
        lines.append("- 类别：\(categoryText(file.category))")
        lines.append("- 许可：\(licenseText(file, family: family))")
        let hint = (family.usageHint ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !hint.isEmpty {
            lines.append("- 使用说明：\(hint)")
        }
        if !family.tagList.isEmpty {
            lines.append("- 标签：\(family.tagList.joined(separator: "、"))")
        }
        lines.append("- 文件：\(file.path)")
        lines.append("")
        lines.append("用之前先确认许可；渲染后检查有没有缺字。")
        return lines.joined(separator: "\n")
    }

    private static func languageText(_ code: String) -> String {
        switch code {
        case "zh": return "中文"
        case "latin": return "西文"
        case "mixed": return "中西"
        case "ja": return "日文"
        case "ko": return "韩文"
        case "cyrillic": return "西里尔"
        case "greek": return "希腊"
        case "arabic": return "阿拉伯"
        default: return "其他"
        }
    }

    private static func categoryText(_ code: String?) -> String {
        switch code {
        case "sans": return "无衬线"
        case "serif": return "衬线"
        case "monospace": return "等宽"
        case "script": return "手写"
        case "display": return "展示"
        default: return "其他"
        }
    }

    private static func licenseText(_ file: FontFile, family: FontFamily) -> String {
        if let known = KnownLicenses.commercialUse(for: family.name) {
            return known == .allowed ? "可商用" : known == .denied ? "不可商用" : "未知"
        }
        if let raw = file.licenseKind, let kind = LicenseKind(rawValue: raw) {
            switch kind.commercialUse {
            case .allowed: return "可商用"
            case .denied: return "不可商用"
            case .unknown: return "未知"
            }
        }
        return "未知"
    }

    static func mcpCall(_ family: FontFamily, weight: Int? = nil) -> String {
        let effective = weight ?? fileFor(family, weight: weight)?.weight ?? 400
        let payload: [String: Any] = [
            "tool": "fontdock_resolve_font",
            "arguments": [
                "family": family.name,
                "weight": effective
            ]
        ]
        return prettyJSON(payload)
    }

    static func css(_ family: FontFamily, weight: Int? = nil) -> String {
        guard let file = fileFor(family, weight: weight) else { return "" }
        let url = URL(fileURLWithPath: file.path).absoluteString
        let ext = URL(fileURLWithPath: file.path).pathExtension.lowercased()
        let format: String
        switch ext {
        case "otf": format = "opentype"
        case "ttc", "otc": format = "collection"
        default: format = "truetype"
        }
        let italic = file.style.lowercased().contains("italic") || file.style.lowercased().contains("oblique")
        return """
        @font-face {
          font-family: '\(family.name)';
          src: url('\(url)') format('\(format)');
          font-weight: \(weight ?? file.weight ?? 400);
          font-style: \(italic ? "italic" : "normal");
        }
        """
    }

    static func renderCommand(_ family: FontFamily, weight: Int? = nil) -> String {
        let effective = weight ?? fileFor(family, weight: weight)?.weight ?? 400
        return "\"\(binaryPath)\" --cli render --family \"\(family.name)\" --weight \(effective) --text \"\(L("在此输入文字", "Type your text"))\" --out /tmp/fontdock-title.png"
    }

    static func prettyJSON(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(
            withJSONObject: object,
            options: [.prettyPrinted, .sortedKeys]
        ) else {
            return "{}"
        }
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    static func licenseLabel(_ file: FontFile?) -> String {
        guard let raw = file?.licenseKind, let kind = LicenseKind(rawValue: raw) else {
            return "unknown"
        }
        switch kind.commercialUse {
        case .allowed: return "commercial_use"
        case .denied: return "no_commercial_use"
        case .unknown: return "unknown"
        }
    }

    static func embeddingLabel(_ value: Int?) -> String {
        guard let value else { return "unknown" }
        if value == 0 { return "installable" }
        var parts: [String] = []
        if value & 0x0002 != 0 { parts.append("restricted") }
        if value & 0x0004 != 0 { parts.append("preview-print") }
        if value & 0x0008 != 0 { parts.append("editable") }
        if value & 0x0100 != 0 { parts.append("no-subsetting") }
        if value & 0x0200 != 0 { parts.append("bitmap-only") }
        return parts.isEmpty ? "restricted" : parts.joined(separator: "+")
    }
}

/// 用原生输入框编辑字体语义标签（逗号分隔），保存到 library.json。
func editTags(for family: FontFamily, store: FontStore) {
    DispatchQueue.main.async {
        let alert = NSAlert()
        alert.messageText = L("标签 · \(family.name)", "Tags · \(family.name)")
        alert.informativeText = L("用逗号分隔，例如：中文, 标题, 人文", "Comma separated, e.g. 中文, 标题, 人文")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = family.tagList.joined(separator: ", ")
        alert.accessoryView = field
        alert.addButton(withTitle: L("保存", "Save"))
        alert.addButton(withTitle: L("取消", "Cancel"))
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let tags = field.stringValue
            .split(separator: ",")
            .map { String($0).trimmingCharacters(in: .whitespaces) }
        store.setTags(family.name, tags)
    }
}

/// 用原生输入框编辑「使用说明」（面向 AI 的一句话），保存到 library.json。
func editHint(for family: FontFamily, store: FontStore) {
    DispatchQueue.main.async {
        let alert = NSAlert()
        alert.messageText = L("使用说明 · \(family.name)", "Usage · \(family.name)")
        alert.informativeText = L("给 AI 看的一句话：适合什么、注意什么", "One line for AI: what it fits, what to watch")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        field.stringValue = family.usageHint ?? ""
        alert.accessoryView = field
        alert.addButton(withTitle: L("保存", "Save"))
        alert.addButton(withTitle: L("取消", "Cancel"))
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        store.setUsageHint(family.name, field.stringValue)
    }
}

struct AIBriefMenu: View {
    let family: FontFamily
    var weight: Int? = nil
    /// 传了才显示编辑入口；由调用方提供 store。
    var onEditTags: (() -> Void)? = nil
    var onEditHint: (() -> Void)? = nil

    var body: some View {
        if onEditTags != nil || onEditHint != nil {
            if let onEditTags {
                Button(L("编辑标签…", "Edit tags…")) {
                    onEditTags()
                }
            }
            if let onEditHint {
                Button(L("编辑使用说明…", "Edit usage note…")) {
                    onEditHint()
                }
            }
            Divider()
        }
        Button(L("复制字体说明（给 AI）", "Copy font notes for AI")) {
            AIBrief.copy(AIBrief.briefText(family, weight: weight))
        }
        Button(L("复制 MCP 调用", "Copy MCP call")) {
            AIBrief.copy(AIBrief.mcpCall(family, weight: weight))
        }
        Button(L("复制 CSS @font-face", "Copy CSS @font-face")) {
            AIBrief.copy(AIBrief.css(family, weight: weight))
        }
        Button(L("复制渲染命令", "Copy render command")) {
            AIBrief.copy(AIBrief.renderCommand(family, weight: weight))
        }
        Divider()
        Button(L("在 Finder 中显示", "Reveal in Finder")) {
            if let file = family.representativeFile {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: file.path)])
            }
        }
    }
}

// MARK: - Connect sheet

enum AIConnectTab: String, CaseIterable, Identifiable {
    case dsh
    case mcp
    case cli

    var id: String { rawValue }
    var label: String {
        switch self {
        case .dsh: return "DSH"
        case .mcp: return L("通用 MCP", "MCP clients")
        case .cli: return "CLI"
        }
    }
}

struct AIPageView: View {
    @ObservedObject var store: FontStore
    @Environment(\.colorScheme) private var colorScheme

    @State private var tab: AIConnectTab = .dsh
    @State private var copied: String?
    @State private var activity: [AIActivity] = []
    @State private var showConfig = false
    @State private var showMCP = false

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                header
                Rectangle().fill(Theme.hairline).frame(height: 1)
                promptBlock
                skillBlock
                permissionsBlock
                activityBlock
            }
            .frame(maxWidth: 880, alignment: .leading)
            .padding(.horizontal, 28)
            .padding(.top, 12)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { activity = AIActivityLog.recent(store: store) }
        .id(colorScheme)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("接入 AI", "Connect AI"))
                .font(Theme.serif(30))
                .foregroundStyle(Theme.ink)
            Text(L("本地运行 · 无云 · 随时可撤回", "Local · no cloud · reversible anytime"))
                .font(Theme.ui(9))
                .foregroundStyle(Theme.muted)
            HStack(spacing: 7) {
                Circle().fill(Theme.accent).frame(width: 5, height: 5)
                Text("MCP ready · \(MCP.toolCount) tools · LOCAL · 0 cloud")
                    .font(Theme.mono(8))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.top, 8)
        }
        .padding(.bottom, 18)
    }

    private var tabBar: some View {
        HStack(spacing: 18) {
            ForEach(AIConnectTab.allCases) { item in
                Button {
                    tab = item
                } label: {
                    Text(item.label)
                        .font(Theme.ui(10, weight: tab == item ? .medium : .regular))
                        .foregroundStyle(tab == item ? Theme.ink : Theme.muted)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(tab == item ? Theme.accent : Color.clear)
                                .frame(height: 1)
                                .offset(y: 4)
                        }
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.vertical, 12)
    }

    private var promptBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("把这段话复制给 AI", "Copy this to your AI"))
                .font(Theme.ui(12, weight: .semibold))
                .foregroundStyle(Theme.ink)

            Text(L("AI 会通过命令行调用本机字体库，不需要改任何配置。", "The AI calls the local library via CLI. No configuration needed."))
                .font(Theme.ui(10))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 14) {
                Button {
                    copy(starterPrompt, label: L("提示词", "prompt"))
                } label: {
                    Text(L("复制提示词", "Copy prompt"))
                        .font(Theme.ui(11, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.accent))
                }
                .buttonStyle(.plain)
                if let copied {
                    Text(L("已复制\(copied)", "Copied \(copied)"))
                        .font(Theme.ui(9))
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(.top, 2)

            Button {
                showMCP.toggle()
            } label: {
                HStack(spacing: 6) {
                    Text(showMCP ? "▾" : "▸")
                        .font(Theme.mono(9))
                    Text(L("进阶：用 MCP 接入（DSH / Claude / Cursor）", "Advanced: connect via MCP (DSH / Claude / Cursor)"))
                        .font(Theme.ui(9.5))
                }
                .foregroundStyle(Theme.muted)
            }
            .buttonStyle(.plain)
            .padding(.top, 8)

            if showMCP {
                tabBar
                stepsSection
                    .padding(.top, 4)
            }
        }
        .padding(.vertical, 16)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    private var stepsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            stepRow(number: "01", title: L("复制配置", "Copy config"), desc: hint) {
                HStack(spacing: 14) {
                    Button {
                        copy(configText, label: L("配置", "config"))
                    } label: {
                        Text(L("复制配置", "Copy config"))
                            .font(Theme.ui(10, weight: .medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.accent))
                    }
                    .buttonStyle(.plain)
                    if let copied {
                        Text(L("已复制\(copied)", "Copied \(copied)"))
                            .font(Theme.ui(9))
                            .foregroundStyle(Theme.accent)
                    }
                }
                .padding(.top, 10)

                Button {
                    showConfig.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Text(showConfig ? "▾" : "▸")
                            .font(Theme.mono(9))
                        Text(L("查看配置原文", "Show raw config"))
                            .font(Theme.ui(9))
                    }
                    .foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
                .padding(.top, 10)

                if showConfig {
                    ScrollView(.vertical, showsIndicators: false) {
                        Text(configText)
                            .font(Theme.mono(8.5))
                            .foregroundStyle(Theme.ink)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                    }
                    .frame(maxHeight: 180)
                    .background(Theme.paper2)
                    .overlay(Rectangle().stroke(Theme.hairline, lineWidth: 1))
                    .padding(.top, 10)
                }
            }

            stepRow(
                number: "02",
                title: L("粘贴", "Paste"),
                desc: L("DSH 设置 → MCP，粘贴并保存。", "DSH settings → MCP, paste and save.")
            ) { EmptyView() }

            stepRow(
                number: "03",
                title: L("验证", "Verify"),
                desc: L("新建一个会话，问它「本机有哪些字体」。能看到 \(MCP.toolCount) 个 fontdock 工具就通了。", "Start a new session and ask which fonts are available. If it sees \(MCP.toolCount) fontdock tools, it works.")
            ) { EmptyView() }
        }
    }

    private func stepRow<Content: View>(
        number: String,
        title: String,
        desc: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .top, spacing: 18) {
            Text(number)
                .font(Theme.mono(9))
                .foregroundStyle(Theme.muted)
                .padding(.top, 2)
                .frame(width: 24, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(Theme.ui(11, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(desc)
                    .font(Theme.ui(9.5))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                content()
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    private var skillBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel(L("Skill", "Skill"))
            Text(L("复制后粘给 AI，它就知道怎么用本机字体。", "Copy and paste to an AI so it knows how to use this library."))
                .font(Theme.ui(9.5))
                .foregroundStyle(Theme.muted)
            HStack(spacing: 14) {
                Button {
                    copy(fontdockSkillText(), label: L("Skill", "skill"))
                } label: {
                    Text(L("复制 Skill", "Copy skill"))
                        .font(Theme.ui(10, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Theme.accent.opacity(0.7), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                Button(L("安装到 DSH 技能目录", "Install to DSH skills")) {
                    installSkill()
                }
                .buttonStyle(.plain)
                .font(Theme.ui(9.5))
                .foregroundStyle(Theme.accent)

                Spacer()
            }
            .padding(.top, 2)
        }
        .padding(.vertical, 16)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    private var permissionsBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel(L("AI 能做什么", "What AI can do"))
                .padding(.bottom, 2)
            permissionRow(
                title: L("读取字体库", "Read library"),
                detail: "list · resolve · license · coverage",
                isOn: Binding(
                    get: { store.settings.allowAIRead },
                    set: { store.setAllowAIRead($0) }
                )
            )
            permissionRow(
                title: L("渲染文字", "Render text"),
                detail: "render · PNG / PDF",
                isOn: Binding(
                    get: { store.settings.allowAIRender },
                    set: { store.setAllowAIRender($0) }
                )
            )
            permissionRow(
                title: L("导入与修改字体库", "Import and edit library"),
                detail: L("导入 · 标签 · 体检", "import · tags · audit"),
                isOn: Binding(
                    get: { store.settings.allowAIImport },
                    set: { store.setAllowAIImport($0) }
                )
            )
            permissionRow(
                title: L("激活字体", "Activate fonts"),
                detail: "activate · deactivate",
                isOn: Binding(
                    get: { store.settings.allowAIActivate },
                    set: { store.setAllowAIActivate($0) }
                )
            )
            Text(L("关掉后 AI 调用会被拒绝；用字体的命令还要求字体已激活、FontDock 正在运行。", "Turning these off rejects AI calls. Commands that use a font also require it to be active and FontDock to be running."))
                .font(Theme.ui(9))
                .foregroundStyle(Theme.muted)
                .padding(.top, 4)
        }
        .padding(.vertical, 16)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    private var activityBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                sectionLabel(L("最近调用", "Recent calls"))
                Spacer()
                Button(L("刷新", "Refresh")) {
                    activity = AIActivityLog.recent(store: store)
                }
                .buttonStyle(.plain)
                .font(Theme.ui(9))
                .foregroundStyle(Theme.muted)
            }

            if activity.isEmpty {
                Text(L("接入后，AI 每次调用会记录在这里。", "Once connected, AI calls are logged here."))
                    .font(Theme.ui(9.5))
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(activity.prefix(8).enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Rectangle().fill(Theme.hairline).frame(height: 1)
                        }
                        activityRow(item)
                    }
                }
            }
        }
        .padding(.top, 16)
    }

    private func installSkill() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let directory = home.appendingPathComponent(".agents/skills/fontdock", isDirectory: true)
        let file = directory.appendingPathComponent("SKILL.md")
        let alert = NSAlert()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try fontdockSkillText().write(to: file, atomically: true, encoding: .utf8)
            alert.messageText = L("Skill 已安装", "Skill installed")
            alert.informativeText = file.path
        } catch {
            alert.messageText = L("安装失败", "Install failed")
            alert.informativeText = error.localizedDescription
        }
        alert.runModal()
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(Theme.ui(10, weight: .semibold))
            .tracking(0.3)
            .foregroundStyle(Theme.ink)
    }

    private func permissionRow(title: String, detail: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(Theme.ui(10, weight: .medium))
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(Theme.mono(8))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            SpecimenSwitch(isOn: isOn)
        }
        .padding(.vertical, 5)
    }

    private func activityRow(_ item: AIActivity) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(item.ok ? Theme.accent : Color.red.opacity(0.7))
                .frame(width: 4, height: 4)
                .padding(.top, 6)
            Text(time(item.at))
                .font(Theme.mono(8))
                .foregroundStyle(Theme.muted)
                .frame(width: 40, alignment: .leading)
            Text(item.client)
                .font(Theme.ui(9, weight: .medium))
                .foregroundStyle(Theme.ink)
                .frame(width: 60, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.tool.replacingOccurrences(of: "fontdock_", with: ""))
                    .font(Theme.mono(8))
                    .foregroundStyle(Theme.muted)
                Text(item.summary)
                    .font(Theme.ui(9))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
    }

    private var hint: String {
        switch tab {
        case .dsh: return L("把这段设置放进 DSH 的 MCP client 配置。", "Put this into DSH's MCP client config.")
        case .mcp: return L("写进支持 mcpServers 的客户端配置：Claude Desktop、Cursor、Windsurf、Cline 等。", "Add to any client that takes mcpServers config: Claude Desktop, Cursor, Windsurf, Cline, …")
        case .cli: return L("不接 MCP 时，直接让 AI 调用 CLI。", "Without MCP, let AI call the CLI directly.")
        }
    }

    private var configText: String {
        switch tab {
        case .dsh:
            return """
            - insert:
                - id: fontdock-mcp
                  name: '@deepseek-ai/dsh-mcp-client'
                  config:
                    serverName: fontdock
                    transport: stdio
                    command: \(AIBrief.binaryPath)
                    args: ["--mcp"]
                    failOnStartupError: true
            """
        case .mcp:
            let object: [String: Any] = [
                "mcpServers": [
                    "fontdock": [
                        "command": AIBrief.binaryPath,
                        "args": ["--mcp"]
                    ]
                ]
            ]
            return AIBrief.prettyJSON(object)
        case .cli:
            return """
            BIN="\(AIBrief.binaryPath)"
            "$BIN" --cli list --json
            "$BIN" --cli render --family "Inter" --weight 700 --text "中秋礼盒" --out /tmp/title.png --json
            """
        }
    }

    private var starterPrompt: String {
        """
        本机装了 FontDock（macOS 本地字体库 + 命令行）。需要选字体、排版或渲染文字时用它：
        BIN="\(AIBrief.binaryPath)"
        如果这个路径不存在，先试 command -v fontdock；都没有就问用户 FontDock.app 在哪。
        "$BIN" --cli list --json
        先 list 确认字体名和字重，再用 --cli path / --cli render / --cli coverage / --cli license。
        完整用法：运行 "$BIN" --cli skill，或看 SKILL.md。
        用之前先查许可；渲染后检查 missingGlyphs / fallbackGlyphs。
        """
    }

    private func copy(_ text: String, label: String) {
        AIBrief.copy(text)
        copied = label
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if copied == label { copied = nil }
        }
    }

    private func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private func relative(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
