import Foundation
import AppKit
import CoreText
import Darwin

private enum MCPError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let value): return value
        }
    }
}

private final class MCPContext {
    private let root: URL?
    private var store: FontStore
    private var libraryStamp: Date?
    private var settingsStamp: Date?
    var clientName = "unknown"

    init(root: URL?) {
        self.root = root
        self.store = root.map { FontStore(root: $0) } ?? FontStore()
        self.libraryStamp = Self.stamp(named: "library.json", for: store)
        self.settingsStamp = Self.stamp(named: "settings.json", for: store)
    }

    func current() -> FontStore {
        let libraryNow = Self.stamp(named: "library.json", for: store)
        let settingsNow = Self.stamp(named: "settings.json", for: store)
        if libraryNow != libraryStamp || settingsNow != settingsStamp {
            store = root.map { FontStore(root: $0) } ?? FontStore()
            libraryStamp = libraryNow
            settingsStamp = settingsNow
        }
        return store
    }

    private static func stamp(named name: String, for store: FontStore) -> Date? {
        let url = store.dataRoot.appendingPathComponent(name)
        return (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate]) as? Date
    }
}

enum MCP {
    /// 当前暴露的工具数量（界面展示用，避免手写数字过期）。
    static var toolCount: Int { toolDefinitions().count }

    static func run(_ arguments: [String]) -> Int32 {
        let root: URL?
        if let index = arguments.firstIndex(of: "--data-root"),
           index + 1 < arguments.count {
            root = URL(fileURLWithPath: arguments[index + 1])
        } else {
            root = nil
        }

        let context = MCPContext(root: root)
        while let line = readLine() {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }

            guard let data = trimmed.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                sendError(nil, code: -32700, message: "parse error")
                continue
            }
            handle(object, context: context)
        }
        return 0
    }

    private static func handle(_ request: [String: Any], context: MCPContext) {
        let id = request["id"]
        guard let method = request["method"] as? String else {
            if hasID(id) { sendError(id, code: -32600, message: "invalid request") }
            return
        }

        if method.hasPrefix("notifications/") { return }

        switch method {
        case "initialize":
            let params = request["params"] as? [String: Any]
            if let client = params?["clientInfo"] as? [String: Any],
               let name = client["name"] as? String {
                context.clientName = name
            }
            let requestedVersion = params?["protocolVersion"] as? String ?? "2024-11-05"
            respond(id, result: [
                "protocolVersion": requestedVersion,
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": [
                    "name": "fontdock",
                    "version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
                ],
                "instructions": "Local font library. Call fontdock_list_fonts before resolving or rendering; never guess family names."
            ])
        case "ping":
            respond(id, result: [:])
        case "shutdown":
            respond(id, result: [:])
        case "tools/list":
            respond(id, result: ["tools": toolDefinitions()])
        case "tools/call":
            callTool(request, id: id, context: context)
        default:
            if hasID(id) {
                sendError(id, code: -32601, message: "method not found: \(method)")
            }
        }
    }

    private static func callTool(_ request: [String: Any], id: Any?, context: MCPContext) {
        guard let params = request["params"] as? [String: Any],
              let name = params["name"] as? String else {
            sendError(id, code: -32602, message: "missing tool name")
            return
        }
        let arguments = params["arguments"] as? [String: Any] ?? [:]

        do {
            let payload = try execute(name: name, arguments: arguments, context: context)
            logActivity(
                context: context,
                tool: name,
                ok: true,
                summary: summary(for: name, payload: payload),
                path: payload["path"] as? String
            )
            respond(id, result: [
                "content": [["type": "text", "text": prettyJSON(payload)]],
                "structuredContent": payload,
                "isError": false
            ])
        } catch {
            logActivity(
                context: context,
                tool: name,
                ok: false,
                summary: error.localizedDescription,
                path: nil
            )
            respond(id, result: [
                "content": [["type": "text", "text": error.localizedDescription]],
                "isError": true
            ])
        }
    }

    private static func execute(name: String, arguments: [String: Any], context: MCPContext) throws -> [String: Any] {
        let store = context.current()
        guard store.settings.allowAIRead else {
            throw MCPError.message("AI read permission is disabled in FontDock")
        }
        if (name == "fontdock_render_text" || name == "fontdock_preview_font"), !store.settings.allowAIRender {
            throw MCPError.message("AI render permission is disabled in FontDock")
        }

        switch name {
        case "fontdock_list_fonts":
            return try listFonts(arguments, context: context)
        case "fontdock_resolve_font":
            return try resolveFont(arguments, context: context)
        case "fontdock_render_text":
            return try renderText(arguments, context: context)
        case "fontdock_preview_font":
            return try previewFont(arguments, context: context)
        case "fontdock_check_coverage":
            return try checkCoverage(arguments, context: context)
        case "fontdock_get_license":
            return try getLicense(arguments, context: context)
        case "fontdock_get_status":
            return try getStatus(context: context)
        case "fontdock_recommend":
            return try recommend(arguments, context: context)
        default:
            throw MCPError.message("unknown tool: \(name)")
        }
    }

    // MARK: - Tools

    /// 用字体前检查：字体必须已激活，且 FontDock 正在运行。
    /// 关掉字体开关后，AI 的 resolve / render / preview / coverage 全部失效。
    private static func requireUsable(_ family: FontFamily, store: FontStore) throws {
        if let message = AIGate.inactive(family) { throw MCPError.message(message) }
        if let message = AIGate.appBlocked(store) { throw MCPError.message(message) }
    }

    private static func listFonts(_ arguments: [String: Any], context: MCPContext) throws -> [String: Any] {
        let store = context.current()
        var families = store.families

        if let query = string(arguments["query"]), !query.isEmpty {
            families = families.filter {
                $0.name.localizedCaseInsensitiveContains(query) ||
                ($0.localizedName?.localizedCaseInsensitiveContains(query) ?? false)
            }
        }
        if let language = string(arguments["language"]) {
            families = families.filter { $0.primaryLanguage == language }
        }
        if let category = string(arguments["category"]) {
            families = families.filter { ($0.effectiveCategory ?? "") == category }
        }
        if let license = string(arguments["license"]) {
            families = families.filter {
                commercialUseLabel($0).caseInsensitiveCompare(license) == .orderedSame
            }
        }
        if let tag = string(arguments["tag"]), !tag.isEmpty {
            families = families.filter { $0.tagList.contains(tag) }
        }
        if let active = bool(arguments["active"]) {
            families = families.filter { $0.active == active }
        }

        let items: [[String: Any]] = families.map { family in
            let file = family.representativeFile
            return [
                "familyId": family.name,
                "family": family.name,
                "displayName": family.shownName,
                "localizedName": family.localizedName ?? "",
                "language": family.primaryLanguage,
                "category": family.effectiveCategory ?? "other",
                "license": licenseLabel(file),
                "commercialUse": commercialUseLabel(family),
                "licenseNote": family.licenseNote ?? "",
                "licenseConfidence": file?.licenseConfidence ?? "low",
                "weights": family.weights,
                "tags": family.tagList,
                "usageHint": family.usageHint ?? "",
                "styles": family.effectiveStyles,
                "styleConfidence": family.styleConfidence ?? "low",
                "quality": qualityJSON(file?.quality),
                "variable": family.files.contains { $0.isVariable == true },
                "active": family.active
            ]
        }

        return ["count": items.count, "families": items]
    }

    private static func resolveFont(_ arguments: [String: Any], context: MCPContext) throws -> [String: Any] {
        let store = context.current()
        guard let name = string(arguments["family"]), !name.isEmpty else {
            throw MCPError.message("missing family")
        }
        guard let family = resolveFamily(name, store: store) else {
            throw MCPError.message("family not found: \(name)")
        }
        try requireUsable(family, store: store)

        let requestedWeight = int(arguments["weight"])
        let style = string(arguments["style"])
        guard let file = selectedFile(family, weight: requestedWeight, style: style) else {
            throw MCPError.message("font file not found for requested weight/style")
        }

        let actualWeight: Int
        if file.isVariable == true {
            actualWeight = requestedWeight ?? file.weight ?? 400
        } else {
            actualWeight = file.weight ?? 400
        }

        return [
            "familyId": family.name,
            "family": family.name,
            "faceId": file.postScriptName,
            "path": file.path,
            "requestedWeight": requestedWeight ?? 0,
            "actualWeight": actualWeight,
            "style": file.style,
            "variable": file.isVariable == true,
            "license": licenseLabel(file),
            "licenseConfidence": file.licenseConfidence ?? "low",
            "sha256": file.sha256 ?? "",
            "copyright": file.copyright ?? ""
        ]
    }

    private static func renderText(_ arguments: [String: Any], context: MCPContext) throws -> [String: Any] {
        let store = context.current()
        guard let name = string(arguments["family"]), !name.isEmpty else {
            throw MCPError.message("missing family")
        }
        guard let family = resolveFamily(name, store: store) else {
            throw MCPError.message("family not found: \(name)")
        }
        try requireUsable(family, store: store)
        guard let text = string(arguments["text"]), !text.isEmpty else {
            throw MCPError.message("missing text")
        }

        let requestedWeight = int(arguments["weight"])
        guard let file = selectedFile(family, weight: requestedWeight, style: string(arguments["style"])) else {
            throw MCPError.message("font file not found")
        }

        let format = (string(arguments["format"]) ?? "png").lowercased()
        let size = CGFloat(double(arguments["size"]) ?? 64)
        let scale = CGFloat(double(arguments["scale"]) ?? 2)
        let padding = CGFloat(double(arguments["padding"]) ?? 24)
        let color = string(arguments["color"]) ?? "#111111"
        let background = string(arguments["background"]) ?? "transparent"

        let output: URL
        if let out = string(arguments["out"]), !out.isEmpty {
            output = URL(fileURLWithPath: (out as NSString).expandingTildeInPath)
        } else {
            let directory = FileManager.default
                .urls(for: .cachesDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("FontDock/render", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            output = directory.appendingPathComponent("\(UUID().uuidString).\(format)")
        }

        let result = try TextRenderer.render(
            file: file,
            text: text,
            fontSize: size,
            weight: requestedWeight,
            scale: scale,
            padding: padding,
            colorHex: color,
            backgroundHex: background,
            format: format,
            output: output
        )

        return [
            "path": result.path,
            "width": result.width,
            "height": result.height,
            "format": result.format,
            "family": result.family,
            "faceId": file.postScriptName,
            "actualWeight": result.weight,
            "variable": result.variable,
            "missingGlyphs": result.missingGlyphs,
            "fallbackGlyphs": result.fallbackGlyphs
        ]
    }

    /// 缩略图：给一个 family 渲染小样，让 AI 在选字体前先「看」一眼字形。
    /// 默认样本是 "AaBbCc 0123"；中文样本要调用方自己传，避免 fallback 被误当成该字体的中文能力。
    private static func previewFont(_ arguments: [String: Any], context: MCPContext) throws -> [String: Any] {
        let store = context.current()
        guard let name = string(arguments["family"]), !name.isEmpty else {
            throw MCPError.message("missing family")
        }
        guard let family = resolveFamily(name, store: store) else {
            throw MCPError.message("family not found: \(name)")
        }
        try requireUsable(family, store: store)
        let requestedWeight = int(arguments["weight"])
        guard let file = selectedFile(family, weight: requestedWeight, style: string(arguments["style"])) else {
            throw MCPError.message("font file not found")
        }

        var text = string(arguments["text"]) ?? ""
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            text = "AaBbCc 0123"
        }
        let size = CGFloat(double(arguments["size"]) ?? 48)
        let scale = CGFloat(double(arguments["scale"]) ?? 2)
        let padding = CGFloat(double(arguments["padding"]) ?? 16)

        let output: URL
        if let out = string(arguments["out"]), !out.isEmpty {
            output = URL(fileURLWithPath: (out as NSString).expandingTildeInPath)
        } else {
            let directory = FileManager.default
                .urls(for: .cachesDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("FontDock/preview", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let safeName = family.name
                .replacingOccurrences(of: " ", with: "-")
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
            output = directory.appendingPathComponent("\(safeName)-\(UUID().uuidString.prefix(8)).png")
        }

        let result = try TextRenderer.render(
            file: file,
            text: text,
            fontSize: size,
            weight: requestedWeight,
            scale: scale,
            padding: padding,
            colorHex: "#111111",
            backgroundHex: "transparent",
            format: "png",
            output: output
        )

        return [
            "path": result.path,
            "width": result.width,
            "height": result.height,
            "format": result.format,
            "family": result.family,
            "faceId": file.postScriptName,
            "actualWeight": result.weight,
            "variable": result.variable,
            "sampleText": text,
            "missingGlyphs": result.missingGlyphs,
            "fallbackGlyphs": result.fallbackGlyphs
        ]
    }

    private static func checkCoverage(_ arguments: [String: Any], context: MCPContext) throws -> [String: Any] {
        let store = context.current()
        guard let name = string(arguments["family"]), !name.isEmpty else {
            throw MCPError.message("missing family")
        }
        guard let family = resolveFamily(name, store: store) else {
            throw MCPError.message("family not found: \(name)")
        }
        try requireUsable(family, store: store)
        guard let text = string(arguments["text"]), !text.isEmpty else {
            throw MCPError.message("missing text")
        }

        let requestedWeight = int(arguments["weight"])
        guard let file = selectedFile(family, weight: requestedWeight, style: string(arguments["style"])) else {
            throw MCPError.message("font file not found")
        }

        let font = try TextRenderer.makeFont(
            file: file,
            weight: file.isVariable == true ? requestedWeight : nil,
            size: 16
        )
        let missing = TextRenderer.missingGlyphs(in: text, font: font)
        let fallback = TextRenderer.fallbackGlyphs(in: text, font: font)
        let missingByGlyphID = TextRenderer.missingByGlyphID(in: text, font: font)
        let scalars = Set(text.unicodeScalars
            .filter { !CharacterSet.whitespacesAndNewlines.contains($0) }
            .map(\.value))
        let coverage = scalars.isEmpty ? 1.0 : Double(scalars.count - missing.count) / Double(scalars.count)

        return [
            "family": family.name,
            "faceId": file.postScriptName,
            "actualWeight": file.isVariable == true ? (requestedWeight ?? file.weight ?? 400) : (file.weight ?? 400),
            "coverage": coverage,
            "missingGlyphs": missing,
            "missingByGlyphID": missingByGlyphID,
            "fallbackGlyphs": fallback
        ]
    }

    private static func getLicense(_ arguments: [String: Any], context: MCPContext) throws -> [String: Any] {
        let store = context.current()
        guard let name = string(arguments["family"]), !name.isEmpty else {
            throw MCPError.message("missing family")
        }
        guard let family = resolveFamily(name, store: store),
              let file = family.representativeFile else {
            throw MCPError.message("family not found: \(name)")
        }

        return [
            "family": family.name,
            "file": file.path,
            "license": licenseLabel(file),
            "licenseName": file.licenseName ?? "",
            "licenseURL": file.licenseURL ?? "",
            "copyright": file.copyright ?? "",
            "embeddingType": file.embeddingType ?? -1,
            "embedding": embeddingDescription(file.embeddingType),
            "confidence": file.licenseConfidence ?? (file.licenseKind == nil ? "low" : "medium"),
            "note": "heuristic from font metadata; not legal advice"
        ]
    }

    private static func getStatus(context: MCPContext) throws -> [String: Any] {
        let store = context.current()
        let running = AIGate.appIsRunning(dataRoot: store.dataRoot)
        return [
            "libraryPath": store.libraryRoot.path,
            "families": store.families.count,
            "activeFamilies": store.activeCount,
            "mountedPaths": store.settings.mountedPaths,
            "appRunning": running,
            "appVersion": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        ]
    }

    private static func recommend(_ arguments: [String: Any], context: MCPContext) throws -> [String: Any] {
        let store = context.current()
        let intents = (string(arguments["intent"]) ?? "")
            .split(separator: ",")
            .map(String.init)
            .filter { !$0.isEmpty }
        let limit = int(arguments["limit"]) ?? 5
        let results = FontRecommender.recommend(
            families: store.families,
            intents: intents,
            text: string(arguments["text"]),
            licenseFilter: string(arguments["license"])
        )
        return [
            "heuristic": true,
            "count": min(results.count, limit),
            "results": FontRecommender.json(results, limit: limit)
        ]
    }

    // MARK: - Definitions

    private static func toolDefinitions() -> [[String: Any]] {
        [
            [
                "name": "fontdock_list_fonts",
                "description": "List local font families. Use before resolve/render; never guess family names.",
                "inputSchema": objectSchema(properties: [
                    "query": stringSchema("Search family name or localized name."),
                    "language": stringSchema("zh, latin, mixed, ja, ko, ..."),
                    "category": stringSchema("sans, serif, monospace, script, display, other"),
                    "license": stringSchema("OFL, Apache, MIT, UFL, CC0, Proprietary, Unknown"),
                    "tag": stringSchema("Semantic tag set by the user, e.g. 标题, 人文, 正文. Use to narrow down font choice."),
                    "active": ["type": "boolean", "description": "Only active or only inactive families."]
                ], required: [])
            ],
            [
                "name": "fontdock_resolve_font",
                "description": "Resolve a family to a concrete font file. Returns requested vs actual weight and face id.",
                "inputSchema": objectSchema(properties: [
                    "family": stringSchema("Family name from fontdock_list_fonts."),
                    "weight": ["type": "integer", "description": "Requested weight, e.g. 400 or 700."],
                    "style": stringSchema("Optional style match, e.g. Bold or Italic.")
                ], required: ["family"])
            ],
            [
                "name": "fontdock_render_text",
                "description": "Render text with a library font to PNG or PDF. Returns the output path, size and missing glyphs.",
                "inputSchema": objectSchema(properties: [
                    "family": stringSchema("Family name."),
                    "text": stringSchema("Text to render; newlines are allowed."),
                    "weight": ["type": "integer", "description": "Requested weight."],
                    "style": stringSchema("Optional style match."),
                    "size": ["type": "number", "description": "Font size in points. Default 64."],
                    "scale": ["type": "number", "description": "PNG scale factor. Default 2."],
                    "padding": ["type": "number", "description": "Padding in points. Default 24."],
                    "color": stringSchema("Text color, #RRGGBB. Default #111111."),
                    "background": stringSchema("Background color or transparent. Default transparent."),
                    "format": ["type": "string", "enum": ["png", "pdf"]],
                    "out": stringSchema("Optional output path. Defaults to a temp cache file.")
                ], required: ["family", "text"])
            ],
            [
                "name": "fontdock_preview_font",
                "description": "Render a small sample image of a family so its letterforms can be seen before choosing. Default sample is 'AaBbCc 0123'; pass text for a custom sample. Returns the image path plus any fallback glyphs.",
                "inputSchema": objectSchema(properties: [
                    "family": stringSchema("Family name from fontdock_list_fonts."),
                    "text": stringSchema("Optional sample text. Defaults to 'AaBbCc 0123'."),
                    "weight": ["type": "integer", "description": "Requested weight."],
                    "style": stringSchema("Optional style match."),
                    "size": ["type": "number", "description": "Font size in points. Default 48."],
                    "scale": ["type": "number", "description": "PNG scale factor. Default 2."],
                    "padding": ["type": "number", "description": "Padding in points. Default 16."],
                    "out": stringSchema("Optional output path. Defaults to a cache file.")
                ], required: ["family"])
            ],
            [
                "name": "fontdock_check_coverage",
                "description": "Check which characters a family is missing for a piece of text.",
                "inputSchema": objectSchema(properties: [
                    "family": stringSchema("Family name."),
                    "text": stringSchema("Text to check."),
                    "weight": ["type": "integer", "description": "Optional weight."]
                ], required: ["family", "text"])
            ],
            [
                "name": "fontdock_get_license",
                "description": "Return license, copyright, embedding flags and confidence for a family.",
                "inputSchema": objectSchema(properties: [
                    "family": stringSchema("Family name.")
                ], required: ["family"])
            ],
            [
                "name": "fontdock_recommend",
                "description": "Heuristically rank families by intent (display/body/code/cjk/ui) and text language. Uses user-defined tags; results are a starting point, not a decision.",
                "inputSchema": objectSchema(properties: [
                    "intent": stringSchema("Comma separated intents: display, body, code, cjk, ui."),
                    "text": stringSchema("Optional sample text; its script biases language matching."),
                    "license": stringSchema("Optional license filter, e.g. OFL."),
                    "limit": ["type": "integer", "description": "Max results. Default 5."]
                ], required: [])
            ],
            [
                "name": "fontdock_get_status",
                "description": "Return library path, family count, active count, and whether FontDock app is running.",
                "inputSchema": objectSchema(properties: [:], required: [])
            ]
        ]
    }

    private static func objectSchema(properties: [String: Any], required: [String]) -> [String: Any] {
        [
            "type": "object",
            "properties": properties,
            "required": required,
            "additionalProperties": false
        ]
    }

    private static func stringSchema(_ description: String) -> [String: Any] {
        ["type": "string", "description": description]
    }

    // MARK: - Activity

    /// 体检结论给 AI 读的形态：tier + 一句总结 + 逐项检查。
    private static func qualityJSON(_ quality: FontQuality?) -> [String: Any] {
        guard let quality else {
            return ["tier": "unknown", "summary": "未体检", "checks": []]
        }
        return [
            "tier": quality.tier,
            "summary": quality.summary,
            "checks": quality.checks.map {
                ["id": $0.id, "level": $0.level, "summary": $0.summary]
            }
        ]
    }

    private static func summary(for tool: String, payload: [String: Any]) -> String {
        switch tool {
        case "fontdock_list_fonts":
            return "\(payload["count"] as? Int ?? 0) families"
        case "fontdock_resolve_font":
            return "\(payload["family"] as? String ?? "") \(payload["actualWeight"] as? Int ?? 400)"
        case "fontdock_render_text":
            let width = payload["width"] as? Int ?? 0
            let height = payload["height"] as? Int ?? 0
            return "\(payload["family"] as? String ?? "") \(payload["actualWeight"] as? Int ?? 400) · \(width)×\(height)"
        case "fontdock_preview_font":
            let width = payload["width"] as? Int ?? 0
            let height = payload["height"] as? Int ?? 0
            return "\(payload["family"] as? String ?? "") · preview \(width)×\(height)"
        case "fontdock_recommend":
            return "\(payload["count"] as? Int ?? 0) candidates"
        case "fontdock_check_coverage":
            let coverage = payload["coverage"] as? Double ?? 0
            return "\(payload["family"] as? String ?? "") · \(Int(coverage * 100))%"
        case "fontdock_get_license":
            return "\(payload["family"] as? String ?? "") · \(payload["license"] as? String ?? "")"
        case "fontdock_get_status":
            return "\(payload["families"] as? Int ?? 0) families"
        default:
            return ""
        }
    }

    private static func logActivity(
        context: MCPContext,
        tool: String,
        ok: Bool,
        summary: String,
        path: String?
    ) {
        let store = context.current()
        let url = store.dataRoot.appendingPathComponent("activity.jsonl")
        let formatter = ISO8601DateFormatter()

        let row: [String: Any] = [
            "at": formatter.string(from: Date()),
            "client": context.clientName,
            "tool": tool,
            "ok": ok,
            "summary": summary,
            "path": path ?? ""
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: row, options: []) else { return }
        var line = data
        line.append(0x0A)

        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        guard let handle = FileHandle(forWritingAtPath: url.path) else { return }
        handle.seekToEndOfFile()
        handle.write(line)
        handle.closeFile()
    }

    // MARK: - Helpers

    private static func resolveFamily(_ name: String, store: FontStore) -> FontFamily? {
        if let exact = store.families.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            return exact
        }
        if let localized = store.families.first(where: {
            ($0.localizedName ?? "").caseInsensitiveCompare(name) == .orderedSame
        }) {
            return localized
        }
        return store.families.first { $0.name.localizedCaseInsensitiveContains(name) }
    }

    private static func selectedFile(_ family: FontFamily, weight: Int?, style: String?) -> FontFile? {
        var files = family.files
        if let style {
            files = files.filter { $0.style.localizedCaseInsensitiveContains(style) }
        }
        guard !files.isEmpty else { return nil }
        guard let weight else { return family.representativeFile }
        return files.min {
            abs(($0.weight ?? 400) - weight) < abs(($1.weight ?? 400) - weight)
        } ?? files.first
    }

    private static func licenseLabel(_ file: FontFile?) -> String {
        guard let raw = file?.licenseKind, let kind = LicenseKind(rawValue: raw) else {
            return "Unknown"
        }
        switch kind {
        case .proprietary: return "Proprietary"
        case .unknown: return "Unknown"
        default: return kind.label
        }
    }

    /// 商用结论：allowed / denied / unknown；人纠正过优先。
    private static func commercialUseLabel(_ family: FontFamily) -> String {
        switch family.licenseOverride {
        case "allowed": return "allowed"
        case "denied": return "denied"
        case "unknown": return "unknown"
        default: break
        }
        if let known = KnownLicenses.commercialUse(for: family.name) {
            switch known {
            case .allowed: return "allowed"
            case .denied: return "denied"
            case .unknown: return "unknown"
            }
        }
        if let raw = family.representativeFile?.licenseKind,
           let kind = LicenseKind(rawValue: raw) {
            switch kind.commercialUse {
            case .allowed: return "allowed"
            case .denied: return "denied"
            case .unknown: return "unknown"
            }
        }
        return "unknown"
    }

    private static func embeddingDescription(_ value: Int?) -> String {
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

    private static func string(_ value: Any?) -> String? {
        value as? String
    }

    private static func int(_ value: Any?) -> Int? {
        (value as? NSNumber)?.intValue
    }

    private static func double(_ value: Any?) -> Double? {
        (value as? NSNumber)?.doubleValue
    }

    private static func bool(_ value: Any?) -> Bool? {
        (value as? NSNumber)?.boolValue
    }

    private static func hasID(_ id: Any?) -> Bool {
        guard let id else { return false }
        return !(id is NSNull)
    }

    private static func respond(_ id: Any?, result: [String: Any]) {
        guard hasID(id) else { return }
        send([
            "jsonrpc": "2.0",
            "id": id!,
            "result": result
        ])
    }

    private static func sendError(_ id: Any?, code: Int, message: String) {
        guard hasID(id) else { return }
        send([
            "jsonrpc": "2.0",
            "id": id!,
            "error": ["code": code, "message": message]
        ])
    }

    private static func send(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: []) else {
            return
        }
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data([0x0A]))
        fflush(stdout)
    }

    private static func prettyJSON(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(
            withJSONObject: object,
            options: [.prettyPrinted, .sortedKeys]
        ) else {
            return "{}"
        }
        return String(data: data, encoding: .utf8) ?? "{}"
    }
}
