import Foundation
import CoreText
import AppKit

enum FontCLI {
    static func run(_ arguments: [String]) -> Int32 {
        guard let command = arguments.first else {
            usage()
            return 1
        }

        var options: [String: String] = [:]
        var flags = Set<String>()
        var positional: [String] = []
        var index = 1

        while index < arguments.count {
            let argument = arguments[index]
            if argument.hasPrefix("--") {
                let key = String(argument.dropFirst(2))
                if ["json", "all", "active", "force"].contains(key) {
                    flags.insert(key)
                    index += 1
                } else if index + 1 < arguments.count {
                    options[key] = arguments[index + 1]
                    index += 2
                } else {
                    fputs("missing value for \(argument)\n", stderr)
                    return 1
                }
            } else {
                positional.append(argument)
                index += 1
            }
        }

        let store: FontStore
        if let root = options["data-root"] {
            store = FontStore(root: URL(fileURLWithPath: root))
        } else if let library = options["library"] {
            store = FontStore(libraryOverride: URL(fileURLWithPath: library))
        } else {
            store = FontStore()
        }

        // AI 门禁：权限、App 运行、字体激活。三条都过才执行。
        if let blocked = gate(command: command, store: store, flags: flags) {
            return blocked
        }

        switch command {
        case "list":
            return list(store: store, options: options, flags: flags)
        case "path":
            return path(store: store, options: options, positional: positional, flags: flags)
        case "export":
            return export(store: store, options: options, positional: positional, flags: flags)
        case "activate":
            return activate(store: store, options: options, positional: positional, flags: flags)
        case "deactivate":
            return deactivate(store: store, options: options, positional: positional, flags: flags)
        case "status":
            return status(store: store, flags: flags)
        case "render":
            return render(store: store, options: options, positional: positional, flags: flags)
        case "preview":
            return preview(store: store, options: options, positional: positional, flags: flags)
        case "audit":
            return audit(store: store, flags: flags)
        case "coverage":
            return coverage(store: store, options: options, positional: positional, flags: flags)
        case "license":
            return license(store: store, options: options, positional: positional, flags: flags)
        case "import":
            return importFonts(store: store, positional: positional, flags: flags)
        case "manifest":
            return manifest(flags: flags)
        case "tag":
            return tag(store: store, options: options, positional: positional, flags: flags)
        case "recommend":
            return recommend(store: store, options: options, flags: flags)
        case "hint":
            return hint(store: store, options: options, positional: positional, flags: flags)
        case "skill":
            print(fontdockSkillText())
            return 0
        default:
            usage()
            return 1
        }
    }

    // MARK: - Commands

    private static func list(store: FontStore, options: [String: String], flags: Set<String>) -> Int32 {
        var families = store.families

        if let query = options["search"], !query.isEmpty {
            families = families.filter {
                $0.name.localizedCaseInsensitiveContains(query) ||
                ($0.localizedName?.localizedCaseInsensitiveContains(query) ?? false)
            }
        }
        if let language = options["lang"] {
            families = families.filter { $0.primaryLanguage == language }
        }
        if let category = options["category"] {
            families = families.filter { ($0.effectiveCategory ?? "") == category }
        }
        if let tag = options["tag"] {
            families = families.filter { $0.tagList.contains(tag) }
        }
        if flags.contains("active") {
            families = families.filter { $0.active }
        }

        if flags.contains("json") {
            let payload = families.map { familyJSON($0) }
            printJSON(payload)
        } else {
            for family in families {
                let file = family.representativeFile
                let license = licenseLabel(file)
                let active = family.active ? "active" : "inactive"
                print("\(family.name)\t\(family.weights.map(String.init).joined(separator: ","))\t\(license)\t\(active)\t\(file?.path ?? "")")
            }
        }
        return 0
    }

    private static func path(
        store: FontStore,
        options: [String: String],
        positional: [String],
        flags: Set<String>
    ) -> Int32 {
        guard let name = options["family"] ?? positional.first,
              let family = resolveFamily(name, store: store) else {
            fputs("family not found\n", stderr)
            return 2
        }

        if let blocked = requireActive(family, flags: flags) { return blocked }

        let weight = options["weight"].flatMap(Int.init)
        let style = options["style"]
        var files = family.files
        if let style {
            files = files.filter { $0.style.localizedCaseInsensitiveContains(style) }
        }
        guard let file = bestFile(files, weight: weight) else {
            fputs("font file not found for requested weight/style\n", stderr)
            return 2
        }

        if flags.contains("json") {
            printJSON([
                "family": family.name,
                "localizedName": family.localizedName ?? "",
                "path": file.path,
                "weight": file.weight ?? 400,
                "style": file.style,
                "postScriptName": file.postScriptName,
                "license": licenseLabel(file),
                "copyright": file.copyright ?? ""
            ])
        } else {
            print(file.path)
        }
        return 0
    }

    private static func export(
        store: FontStore,
        options: [String: String],
        positional: [String],
        flags: Set<String>
    ) -> Int32 {
        guard let name = options["family"] ?? positional.first,
              let family = resolveFamily(name, store: store) else {
            fputs("family not found\n", stderr)
            return 2
        }
        if let blocked = requireActive(family, flags: flags) { return blocked }
        guard let destinationPath = options["to"] else {
            fputs("missing --to <directory>\n", stderr)
            return 1
        }

        let destination = URL(fileURLWithPath: destinationPath, isDirectory: true)
        try? FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let weight = options["weight"].flatMap(Int.init)
        let style = options["style"]
        var files = family.files
        if let style {
            files = files.filter { $0.style.localizedCaseInsensitiveContains(style) }
        }
        if let weight {
            if let exact = files.first(where: { $0.weight == weight }) {
                files = [exact]
            } else if let nearest = bestFile(files, weight: weight) {
                files = [nearest]
            }
        }

        var exported: [String] = []
        for file in files.sorted(by: { ($0.weight ?? 400) < ($1.weight ?? 400) }) {
            let source = URL(fileURLWithPath: file.path)
            let base = "\(family.name)-\(file.weight ?? 400)-\(file.style)"
                .replacingOccurrences(of: " ", with: "-")
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
            let target = destination
                .appendingPathComponent(base)
                .appendingPathExtension(source.pathExtension)
            do {
                if FileManager.default.fileExists(atPath: target.path) {
                    try FileManager.default.removeItem(at: target)
                }
                try FileManager.default.copyItem(at: source, to: target)
                exported.append(target.path)
            } catch {
                fputs("export failed: \(source.lastPathComponent): \(error.localizedDescription)\n", stderr)
            }
        }

        if flags.contains("json") {
            printJSON(["family": family.name, "exported": exported])
        } else {
            for path in exported { print(path) }
        }
        return exported.isEmpty ? 2 : 0
    }

    private static func activate(
        store: FontStore,
        options: [String: String],
        positional: [String],
        flags: Set<String>
    ) -> Int32 {
        guard let name = options["family"] ?? positional.first,
              let family = resolveFamily(name, store: store) else {
            fputs("family not found\n", stderr)
            return 2
        }

        let weight = options["weight"].flatMap(Int.init)
        var files = family.files
        if let weight {
            if let exact = files.first(where: { $0.weight == weight }) {
                files = [exact]
            } else if let nearest = bestFile(files, weight: weight) {
                files = [nearest]
            }
        }

        var activated: [String] = []
        for file in files {
            if register(file.path) {
                activated.append(file.path)
            }
        }
        appendJournal(activated, store: store)

        if flags.contains("json") {
            printJSON(["family": family.name, "activated": activated])
        } else {
            for path in activated { print(path) }
        }
        return activated.isEmpty ? 2 : 0
    }

    private static func deactivate(
        store: FontStore,
        options: [String: String],
        positional: [String],
        flags: Set<String>
    ) -> Int32 {
        var targets: [String] = []

        if let name = options["family"] ?? positional.first,
           let family = resolveFamily(name, store: store) {
            targets = family.files.map(\.path)
        } else {
            targets = readJournal(store: store)
        }

        var deactivated: [String] = []
        for path in targets {
            if unregister(path) {
                deactivated.append(path)
            }
        }
        removeFromJournal(deactivated, store: store)

        if flags.contains("json") {
            printJSON(["deactivated": deactivated])
        } else {
            for path in deactivated { print(path) }
        }
        return 0
    }

    // MARK: - AI commands

    private static func status(store: FontStore, flags: Set<String>) -> Int32 {
        let json = flags.contains("json")
        // 用实例锁判断 App 是否在运行：NSRunningApplication 会把 CLI 自己也算进去。
        let running = AIGate.appIsRunning(dataRoot: store.dataRoot)

        let payload: [String: Any] = [
            "schemaVersion": 1,
            "appVersion": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev",
            "libraryPath": store.libraryRoot.path,
            "families": store.families.count,
            "activeFamilies": store.activeCount,
            "mountedPaths": store.settings.mountedPaths,
            "appRunning": running
        ]

        if json {
            printJSON(payload)
        } else {
            print("library: \(store.libraryRoot.path)")
            print("families: \(store.families.count)")
            print("active: \(store.activeCount)")
            print("app running: \(running ? "yes" : "no")")
        }
        return 0
    }

    private static func render(
        store: FontStore,
        options: [String: String],
        positional: [String],
        flags: Set<String>
    ) -> Int32 {
        let json = flags.contains("json")
        guard let name = options["family"] ?? positional.first else {
            return fail("missing --family", json: json)
        }
        guard let family = resolveFamily(name, store: store) else {
            return fail("family not found: \(name)", json: json)
        }
        if let blocked = requireActive(family, flags: flags) { return blocked }
        guard let text = options["text"], !text.isEmpty else {
            return fail("missing --text", json: json)
        }

        let weight = options["weight"].flatMap(Int.init)
        guard let file = selectedFile(family, weight: weight, style: options["style"]) else {
            return fail("font file not found for requested weight/style", json: json)
        }

        let format = (options["format"] ?? "png").lowercased()
        let size = CGFloat(Double(options["size"] ?? "") ?? 64)
        let scale = CGFloat(Double(options["scale"] ?? "") ?? 2)
        let padding = CGFloat(Double(options["padding"] ?? "") ?? 24)
        let output = URL(fileURLWithPath: options["out"] ?? "fontdock-render.\(format)")

        do {
            let result = try TextRenderer.render(
                file: file,
                text: text,
                fontSize: size,
                weight: weight,
                scale: scale,
                padding: padding,
                colorHex: options["color"] ?? "#111111",
                backgroundHex: options["background"] ?? "transparent",
                format: format,
                output: output
            )

            if json {
                printJSON([
                    "ok": true,
                    "path": result.path,
                    "width": result.width,
                    "height": result.height,
                    "format": result.format,
                    "family": result.family,
                    "weight": result.weight,
                    "style": result.style,
                    "variable": result.variable,
                    "missingGlyphs": result.missingGlyphs,
                    "fallbackGlyphs": result.fallbackGlyphs
                ])
            } else {
                print(result.path)
            }
            return 0
        } catch {
            return fail(error.localizedDescription, json: json)
        }
    }

    /// 缩略图：用固定样本渲染一个 family 的字形，给 AI / 人快速看「长什么样」。
    /// 不给 --text 时用 "AaBbCc 0123"；中文样本要调用方自己传，
    /// 免得系统 fallback 的中文混进缩略图，让人误判这个字体含中文。
    private static func preview(
        store: FontStore,
        options: [String: String],
        positional: [String],
        flags: Set<String>
    ) -> Int32 {
        let json = flags.contains("json")
        guard let name = options["family"] ?? positional.first else {
            return fail("missing --family", json: json)
        }
        guard let family = resolveFamily(name, store: store) else {
            return fail("family not found: \(name)", json: json)
        }
        if let blocked = requireActive(family, flags: flags) { return blocked }
        let weight = options["weight"].flatMap(Int.init)
        guard let file = selectedFile(family, weight: weight, style: options["style"]) else {
            return fail("font file not found for requested weight/style", json: json)
        }

        let text = (options["text"].flatMap { $0.isEmpty ? nil : $0 }) ?? "AaBbCc 0123"
        let size = CGFloat(Double(options["size"] ?? "") ?? 48)
        let scale = CGFloat(Double(options["scale"] ?? "") ?? 2)
        let padding = CGFloat(Double(options["padding"] ?? "") ?? 16)
        let safeName = family.name
            .replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        let output = URL(fileURLWithPath: options["out"] ?? "fontdock-preview-\(safeName).png")

        do {
            let result = try TextRenderer.render(
                file: file,
                text: text,
                fontSize: size,
                weight: weight,
                scale: scale,
                padding: padding,
                colorHex: options["color"] ?? "#111111",
                backgroundHex: options["background"] ?? "transparent",
                format: "png",
                output: output
            )
            if json {
                printJSON([
                    "ok": true,
                    "path": result.path,
                    "width": result.width,
                    "height": result.height,
                    "family": result.family,
                    "weight": result.weight,
                    "style": result.style,
                    "variable": result.variable,
                    "sampleText": text,
                    "missingGlyphs": result.missingGlyphs,
                    "fallbackGlyphs": result.fallbackGlyphs
                ])
            } else {
                print(result.path)
            }
            return 0
        } catch {
            return fail(error.localizedDescription, json: json)
        }
    }

    /// 重新体检整个字体库（老库升级补字段、字体文件被替换后刷新）。
    private static func audit(store: FontStore, flags: Set<String>) -> Int32 {
        let json = flags.contains("json")
        let result = store.reauditAll()
        if json {
            printJSON([
                "ok": result.failed == 0,
                "checked": result.checked,
                "failed": result.failed
            ])
        } else {
            print("audited \(result.checked) files, \(result.failed) failed")
        }
        return result.failed == 0 ? 0 : 1
    }

    private static func coverage(
        store: FontStore,
        options: [String: String],
        positional: [String],
        flags: Set<String>
    ) -> Int32 {
        let json = flags.contains("json")
        guard let name = options["family"] ?? positional.first else {
            return fail("missing --family", json: json)
        }
        guard let family = resolveFamily(name, store: store) else {
            return fail("family not found: \(name)", json: json)
        }
        if let blocked = requireActive(family, flags: flags) { return blocked }
        guard let text = options["text"], !text.isEmpty else {
            return fail("missing --text", json: json)
        }

        let weight = options["weight"].flatMap(Int.init)
        guard let file = selectedFile(family, weight: weight, style: options["style"]) else {
            return fail("font file not found", json: json)
        }

        do {
            let font = try TextRenderer.makeFont(file: file, weight: weight, size: 16)
            let missing = TextRenderer.missingGlyphs(in: text, font: font)
            let fallback = TextRenderer.fallbackGlyphs(in: text, font: font)
            let missingByGlyphID = TextRenderer.missingByGlyphID(in: text, font: font)
            let scalars = Set(text.unicodeScalars
                .filter { !CharacterSet.whitespacesAndNewlines.contains($0) }
                .map(\.value))
            let coverage = scalars.isEmpty
                ? 1.0
                : Double(scalars.count - missing.count) / Double(scalars.count)

            if json {
                printJSON([
                    "ok": true,
                    "family": family.name,
                    "weight": file.isVariable == true
                        ? (weight ?? file.weight ?? 400)
                        : (file.weight ?? 400),
                    "style": file.style,
                    "coverage": coverage,
                    "missingGlyphs": missing,
                    "missingByGlyphID": missingByGlyphID,
                    "fallbackGlyphs": fallback
                ])
            } else {
                print("\(family.name) weight \(file.weight ?? 400): \(Int(coverage * 100))% coverage")
                if !missing.isEmpty {
                    print("missing: \(missing.joined())")
                }
            }
            return 0
        } catch {
            return fail(error.localizedDescription, json: json)
        }
    }

    private static func license(
        store: FontStore,
        options: [String: String],
        positional: [String],
        flags: Set<String>
    ) -> Int32 {
        let json = flags.contains("json")
        guard let name = options["family"] ?? positional.first else {
            return fail("missing --family", json: json)
        }
        guard let family = resolveFamily(name, store: store),
              let file = family.representativeFile else {
            return fail("family not found: \(name)", json: json)
        }

        let payload: [String: Any] = [
            "ok": true,
            "family": family.name,
            "file": file.path,
            "license": licenseLabel(file),
            "licenseName": file.licenseName ?? "",
            "licenseURL": file.licenseURL ?? "",
            "copyright": file.copyright ?? "",
            "embeddingType": file.embeddingType ?? -1,
            "embedding": embeddingDescription(file.embeddingType),
            "confidence": file.licenseKind == nil ? "low" : "medium",
            "note": "heuristic from font metadata; not legal advice"
        ]

        if json {
            printJSON(payload)
        } else {
            print("family: \(family.name)")
            print("license: \(licenseLabel(file))")
            print("embedding: \(embeddingDescription(file.embeddingType))")
            print("copyright: \(file.copyright ?? "")")
            print("url: \(file.licenseURL ?? "")")
        }
        return 0
    }

    private static func importFonts(
        store: FontStore,
        positional: [String],
        flags: Set<String>
    ) -> Int32 {
        let json = flags.contains("json")
        guard !positional.isEmpty else {
            return fail("missing font paths or zip", json: json)
        }

        let running = !NSRunningApplication
            .runningApplications(withBundleIdentifier: "com.jinyu.fontdock")
            .isEmpty
        if running && !flags.contains("force") {
            return fail("FontDock is running; close it or pass --force", json: json)
        }

        store.importFonts(positional.map { URL(fileURLWithPath: $0) })
        let deadline = Date().addingTimeInterval(300)
        while store.isWorking && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        if json {
            printJSON([
                "ok": true,
                "imported": store.lastImport?.imported ?? 0,
                "families": store.families.count,
                "pendingFailures": store.lastImport?.failures.count ?? 0
            ])
        } else {
            print("imported: \(store.lastImport?.imported ?? 0), families: \(store.families.count)")
        }
        return 0
    }

    private static func tag(
        store: FontStore,
        options: [String: String],
        positional: [String],
        flags: Set<String>
    ) -> Int32 {
        guard let name = options["family"] ?? positional.first,
              let family = resolveFamily(name, store: store) else {
            return fail("family not found", json: flags.contains("json"))
        }

        // 不带 --tags 时只读：输出当前标签
        guard let raw = options["tags"] else {
            if flags.contains("json") {
                printJSON(["family": family.name, "tags": family.tagList])
            } else {
                print(family.tagList.joined(separator: ","))
            }
            return 0
        }

        let tags = raw
            .split(separator: ",")
            .map { String($0).trimmingCharacters(in: .whitespaces) }
        store.setTags(family.name, tags)
        let updated = store.families.first(where: { $0.name == family.name })?.tagList ?? []
        if flags.contains("json") {
            printJSON(["family": family.name, "tags": updated])
        } else {
            print("\(family.name)\t\(updated.joined(separator: ","))")
        }
        return 0
    }

    private static func hint(
        store: FontStore,
        options: [String: String],
        positional: [String],
        flags: Set<String>
    ) -> Int32 {
        guard let name = options["family"] ?? positional.first,
              let family = resolveFamily(name, store: store) else {
            return fail("family not found", json: flags.contains("json"))
        }

        guard let raw = options["text"] else {
            if flags.contains("json") {
                printJSON(["family": family.name, "usageHint": family.usageHint ?? ""])
            } else {
                print(family.usageHint ?? "")
            }
            return 0
        }

        store.setUsageHint(family.name, raw)
        let updated = store.families.first(where: { $0.name == family.name })?.usageHint ?? ""
        if flags.contains("json") {
            printJSON(["family": family.name, "usageHint": updated])
        } else {
            print(updated)
        }
        return 0
    }

    private static func recommend(
        store: FontStore,
        options: [String: String],
        flags: Set<String>
    ) -> Int32 {
        let intents = (options["intent"] ?? "")
            .split(separator: ",")
            .map(String.init)
            .filter { !$0.isEmpty }
        let limit = Int(options["limit"] ?? "") ?? 5
        let results = FontRecommender.recommend(
            families: store.families,
            intents: intents,
            text: options["text"],
            licenseFilter: options["license"]
        )

        if flags.contains("json") {
            printJSON([
                "heuristic": true,
                "count": min(results.count, limit),
                "results": FontRecommender.json(results, limit: limit)
            ])
        } else {
            for item in results.prefix(limit) {
                let score = String(format: "%.1f", item.score)
                print("\(item.family.name)\t\(score)\t\(item.reasons.joined(separator: ","))")
            }
        }
        return 0
    }

    private static func manifest(flags: Set<String>) -> Int32 {
        let payload: [String: Any] = [
            "schemaVersion": 1,
            "name": "FontDock",
            "version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev",
            "description": "Local font library with family/weight resolution, rendering, licensing and session activation.",
            "commands": [
                ["name": "list", "description": "List families with language, category, license, weights and file paths.", "args": ["--json", "--search", "--lang", "--category", "--tag", "--active"]],
                ["name": "tag", "description": "Read or set semantic tags for a family (comma separated).", "args": ["--family", "--tags", "--json"]],
                ["name": "recommend", "description": "Heuristically rank families by intent and text language (uses user tags).", "args": ["--intent", "--text", "--license", "--limit", "--json"]],
                ["name": "hint", "description": "Read or set the usage hint shown to AI for a family.", "args": ["--family", "--text", "--json"]],
                ["name": "skill", "description": "Print the built-in AI skill (markdown) so it can be saved or pasted.", "args": []],
                ["name": "path", "description": "Resolve one font file by family and optional weight/style.", "args": ["--family", "--weight", "--style", "--json"]],
                ["name": "render", "description": "Render text with a library font to PNG or PDF.", "args": ["--family", "--text", "--weight", "--style", "--size", "--scale", "--padding", "--color", "--background", "--format", "--out", "--json"]],
                ["name": "preview", "description": "Render a small sample image of a family (default 'AaBbCc 0123') so the letterforms can be seen before choosing.", "args": ["--family", "--text", "--weight", "--style", "--size", "--scale", "--padding", "--color", "--background", "--out", "--json"]],
                ["name": "audit", "description": "Re-run the import health check (file structure, CJK/Latin coverage, glyph count) for every font file.", "args": ["--json"]],
                ["name": "coverage", "description": "Check which characters a font is missing for given text.", "args": ["--family", "--text", "--weight", "--json"]],
                ["name": "license", "description": "Return license, copyright, embedding flags and confidence.", "args": ["--family", "--json"]],
                ["name": "export", "description": "Copy font files to a directory.", "args": ["--family", "--weight", "--style", "--to", "--json"]],
                ["name": "import", "description": "Import font files or a zip into the library.", "args": ["--json", "--force"]],
                ["name": "activate", "description": "Register a family for the current login session.", "args": ["--family", "--weight", "--json"]],
                ["name": "deactivate", "description": "Unregister a family or all CLI-activated fonts.", "args": ["--family", "--json"]],
                ["name": "status", "description": "Library path, family counts, active count, app running.", "args": ["--json"]]
            ]
        ]
        printJSON(payload)
        return 0
    }

    private static func selectedFile(_ family: FontFamily, weight: Int?, style: String?) -> FontFile? {
        var files = family.files
        if let style {
            files = files.filter { $0.style.localizedCaseInsensitiveContains(style) }
        }
        return bestFile(files, weight: weight)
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

    private static func fail(_ message: String, json: Bool, code: Int32 = 2) -> Int32 {
        if json {
            printJSON(["ok": false, "error": message, "code": code])
        } else {
            fputs(message + "\n", stderr)
        }
        return code
    }

    /// 命令级门禁：先看权限和 App 状态；字体是否激活在解析出 family 后再查。
    /// 退出码：3 = 字体未激活，4 = AI 权限关闭，5 = App 没在运行。
    private static func gate(command: String, store: FontStore, flags: Set<String>) -> Int32? {
        let json = flags.contains("json")
        let readOnly = ["list", "path", "coverage", "license", "export", "recommend"]
        let renders = ["render", "preview"]
        let writes = ["import", "tag", "hint", "audit"]
        let activations = ["activate", "deactivate"]
        // 真正「用字体」的命令：必须 App 在运行，激活才有意义。
        let usesFont = ["path", "coverage", "export", "render", "preview"]

        var message: String?
        if readOnly.contains(command) {
            message = AIGate.readBlocked(store.settings)
        } else if renders.contains(command) {
            message = AIGate.readBlocked(store.settings) ?? AIGate.renderBlocked(store.settings)
        } else if writes.contains(command) {
            message = AIGate.importBlocked(store.settings)
        } else if activations.contains(command) {
            message = AIGate.activateBlocked(store.settings)
        }
        if let message {
            return fail(message, json: json, code: 4)
        }
        if usesFont.contains(command), let message = AIGate.appBlocked(store) {
            return fail(message, json: json, code: 5)
        }
        return nil
    }

    /// 解析出 family 后立刻检查激活状态；未激活直接拦下，不让 AI 绕过开关。
    private static func requireActive(_ family: FontFamily, flags: Set<String>) -> Int32? {
        guard let message = AIGate.inactive(family) else { return nil }
        return fail(message, json: flags.contains("json"), code: 3)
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

    private static func bestFile(_ files: [FontFile], weight: Int?) -> FontFile? {
        guard !files.isEmpty else { return nil }
        guard let weight else {
            return files.min {
                abs(($0.weight ?? 400) - 400) < abs(($1.weight ?? 400) - 400)
            } ?? files.first
        }
        return files.min {
            abs(($0.weight ?? 400) - weight) < abs(($1.weight ?? 400) - weight)
        } ?? files.first
    }

    /// 商用结论：allowed / denied / unknown。
    /// 先查已知免费商用字体名单，再按字体文件里的许可文本判断。
    private static func commercialUseLabel(_ family: FontFamily) -> String {
        // 人纠正过就听人的。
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

    private static func familyJSON(_ family: FontFamily) -> [String: Any] {
        let representative = family.representativeFile
        return [
            "family": family.name,
            "displayName": family.shownName,
            "localizedName": family.localizedName ?? "",
            "language": family.primaryLanguage,
            "category": family.effectiveCategory ?? "other",
            "license": licenseLabel(representative),
            "commercialUse": commercialUseLabel(family),
            "licenseNote": family.licenseNote ?? "",
            "copyright": representative?.copyright ?? "",
            "active": family.active,
            "weights": family.weights,
            "tags": family.tagList,
            "usageHint": family.usageHint ?? "",
            "styles": family.effectiveStyles,
            "styleConfidence": family.styleConfidence ?? "low",
            "licenseConfidence": representative?.licenseConfidence ?? "low",
            "quality": qualityJSON(representative?.quality),
            "files": family.files
                .sorted { ($0.weight ?? 400) < ($1.weight ?? 400) }
                .map { file in
                    [
                        "path": file.path,
                        "weight": file.weight ?? 400,
                        "style": file.style,
                        "postScriptName": file.postScriptName,
                        "sha256": file.sha256 ?? ""
                    ] as [String: Any]
                }
        ]
    }

    /// 体检结论给 CLI / AI 读的形态：tier + 一句总结 + 逐项检查。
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

    private static func printJSON(_ object: Any) {
        guard let data = try? JSONSerialization.data(
            withJSONObject: object,
            options: [.prettyPrinted, .sortedKeys]
        ) else {
            fputs("json serialization failed\n", stderr)
            return
        }
        print(String(data: data, encoding: .utf8) ?? "{}")
    }

    private static func register(_ path: String) -> Bool {
        var error: Unmanaged<CFError>?
        let ok = CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: path) as CFURL, .session, &error)
        if ok { return true }
        let array = CTFontManagerCopyAvailableFontURLs() as NSArray
        return array.contains { ($0 as? NSURL)?.path == path }
    }

    private static func unregister(_ path: String) -> Bool {
        var error: Unmanaged<CFError>?
        _ = CTFontManagerUnregisterFontsForURL(URL(fileURLWithPath: path) as CFURL, .session, &error)
        let array = CTFontManagerCopyAvailableFontURLs() as NSArray
        return !array.contains { ($0 as? NSURL)?.path == path }
    }

    private static func journalURL(store: FontStore) -> URL {
        store.dataRoot.appendingPathComponent("cli-activated.json")
    }

    private static func readJournal(store: FontStore) -> [String] {
        guard let data = try? Data(contentsOf: journalURL(store: store)),
              let paths = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return paths
    }

    private static func writeJournal(_ paths: [String], store: FontStore) {
        let unique = Array(Set(paths)).sorted()
        guard let data = try? JSONEncoder().encode(unique) else { return }
        try? data.write(to: journalURL(store: store), options: .atomic)
    }

    private static func appendJournal(_ paths: [String], store: FontStore) {
        writeJournal(readJournal(store: store) + paths, store: store)
    }

    private static func removeFromJournal(_ paths: [String], store: FontStore) {
        let remove = Set(paths)
        writeJournal(readJournal(store: store).filter { !remove.contains($0) }, store: store)
    }

    private static func usage() {
        print("""
        FontDock CLI

          fontdock list [--json] [--search TEXT] [--lang zh|latin] [--category sans] [--active]
          fontdock path --family NAME [--weight 400] [--style Regular] [--json]
          fontdock render --family NAME --text TEXT --out FILE [--format png|pdf] [--weight 400] [--size 64] [--json]
          fontdock coverage --family NAME --text TEXT [--weight 400] [--json]
          fontdock license --family NAME [--json]
          fontdock export --family NAME --to DIR [--weight 400] [--style Regular] [--json]
          fontdock import PATH... [--json] [--force]
          fontdock activate --family NAME [--weight 400] [--json]
          fontdock deactivate [--family NAME] [--json]
          fontdock status [--json]
          fontdock manifest

        Global: --data-root DIR | --library DIR
        Binary: FontDock.app/Contents/MacOS/FontDock --cli <command> ...
        Gate: 读取/渲染/写库/激活分别受「接入 AI」页的权限开关约束；
              用字体的命令要求 FontDock 正在运行，且字体已激活。
        Exit: 0 成功 · 2 参数/字体不存在 · 3 字体未激活 · 4 AI 权限关闭 · 5 FontDock 未运行
        """)
    }
}
