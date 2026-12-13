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
            return "Unknown"
        }
        return kind.label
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
        Button(L("复制 AI brief", "Copy AI brief")) {
            AIBrief.copy(AIBrief.briefJSON(family, weight: weight))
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
    case claude
    case cursor
    case cli

    var id: String { rawValue }
    var label: String {
        switch self {
        case .dsh: return "DSH"
        case .claude: return "Claude"
        case .cursor: return "Cursor"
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

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                header
                Rectangle().fill(Theme.hairline).frame(height: 1)
                tabBar
                stepsSection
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
            Text(L("关掉后 AI 调用会被拒绝；导入和激活不通过 MCP 暴露。", "Turning these off rejects AI calls; import and activation are not exposed over MCP."))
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
        case .claude: return L("写进 Claude Desktop 的 claude_desktop_config.json。", "Write into Claude Desktop's claude_desktop_config.json.")
        case .cursor: return L("写进项目的 .cursor/mcp.json。", "Write into your project's .cursor/mcp.json.")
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
        case .claude, .cursor:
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
        用 FontDock 的本地字体帮我做一张中文标题图。
        先调用 fontdock_list_fonts 选合适的中文字体，再用 fontdock_render_text 渲染；
        告诉我用了哪个字体、字重、许可和缺字。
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
