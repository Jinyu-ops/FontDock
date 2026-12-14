import Foundation
import CoreText
import CryptoKit
import Combine
import Darwin

// MARK: - 错误

enum FontDockError: Error {
    case noImportableFonts
    case copyFailed(file: String, reason: String)
    case unreadableFont(file: String)
    case registerFailed(family: String, files: [String])
    case archiveFailed(file: String, reason: String)
    case dataVersionTooNew(Int)
    case libraryCorrupted(String)
    case noLibrary(String)
}

// MARK: - 配置 / 设置

struct AppConfig {
    var supportFolderName = "FontDock"
    var currentDataVersion = 1
}

struct Settings: Codable {
    var libraryPath: String
    var mountedPaths: [String]
    var closePopoverUnloads: Bool
    var sampleText: String
    var allowAIRead: Bool
    var allowAIRender: Bool
    var allowAIImport: Bool
    var allowAIActivate: Bool
    /// 用户手工拖过的浮窗高度；nil 表示按内容自动取高。
    var popoverHeight: CGFloat?
    /// 是否完成过首次引导。
    var onboarded: Bool
    /// 界面语言；nil = 跟随系统。
    var language: String?

    init(
        libraryPath: String,
        mountedPaths: [String] = [],
        closePopoverUnloads: Bool = false,
        sampleText: String = "",
        allowAIRead: Bool = true,
        allowAIRender: Bool = true,
        allowAIImport: Bool = false,
        allowAIActivate: Bool = false,
        popoverHeight: CGFloat? = nil,
        onboarded: Bool = false,
        language: String? = nil
    ) {
        self.libraryPath = libraryPath
        self.mountedPaths = mountedPaths
        self.closePopoverUnloads = closePopoverUnloads
        self.sampleText = sampleText
        self.allowAIRead = allowAIRead
        self.allowAIRender = allowAIRender
        self.allowAIImport = allowAIImport
        self.allowAIActivate = allowAIActivate
        self.popoverHeight = popoverHeight
        self.onboarded = onboarded
        self.language = language
    }

    private enum CodingKeys: String, CodingKey {
        case libraryPath, mountedPaths, closePopoverUnloads, sampleText
        case allowAIRead, allowAIRender, allowAIImport, allowAIActivate
        case popoverHeight, onboarded, language
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        libraryPath = try container.decode(String.self, forKey: .libraryPath)
        mountedPaths = try container.decodeIfPresent([String].self, forKey: .mountedPaths) ?? []
        closePopoverUnloads = try container.decodeIfPresent(Bool.self, forKey: .closePopoverUnloads) ?? false
        sampleText = try container.decodeIfPresent(String.self, forKey: .sampleText) ?? ""
        allowAIRead = try container.decodeIfPresent(Bool.self, forKey: .allowAIRead) ?? true
        allowAIRender = try container.decodeIfPresent(Bool.self, forKey: .allowAIRender) ?? true
        allowAIImport = try container.decodeIfPresent(Bool.self, forKey: .allowAIImport) ?? false
        allowAIActivate = try container.decodeIfPresent(Bool.self, forKey: .allowAIActivate) ?? false
        popoverHeight = try container.decodeIfPresent(CGFloat.self, forKey: .popoverHeight)
        onboarded = try container.decodeIfPresent(Bool.self, forKey: .onboarded) ?? true
        language = try container.decodeIfPresent(String.self, forKey: .language)
    }
}

struct ImportSummary: Identifiable {
    let id = UUID()
    var imported = 0
    var failures: [FontDockError] = []
    /// 这次导入进来的 family 名（用于结果页「另外 N 个已放进字体库」）。
    var addedFamilies: [String] = []
    /// 体检有问题的字体，最多 5 条——结果页只展开需要人看一眼的。
    var issues: [ImportIssue] = []
}

/// 导入结果里「需要人看一眼」的那一条。
struct ImportIssue {
    let family: String
    let tier: String        // warn / bad
    let summary: String
    let license: String     // 商用结论一句话
    /// 常用字里缺的样本（最多 6 个），结果卡显示「缺 3 字：盒、鑫、茶」。
    var missingSample: [String] = []
    /// 一共缺多少个常用字。
    var missingTotal: Int = 0
}

// MARK: - 模型

struct FontFile: Codable, Identifiable, Hashable {
    /// 同一 TTC 文件里可能有多个 face：用 path#faceIndex 区分。
    var id: String { faceIndex.map { "\(path)#\($0)" } ?? path }
    let path: String
    let family: String
    let style: String
    let postScriptName: String
    let faceCount: Int
    /// 在 TTC 集合里的 index；单个字体文件为 nil。
    var faceIndex: Int? = nil
    var localizedName: String? = nil
    var languages: [String]? = nil
    var primaryLanguage: String? = nil
    var category: String? = nil
    var weight: Int? = nil
    var width: Int? = nil
    var isVariable: Bool? = nil
    var embeddingType: Int? = nil
    var glyphCount: Int? = nil
    var foundry: String? = nil
    var designer: String? = nil
    var licenseKind: String? = nil
    var licenseName: String? = nil
    var licenseURL: String? = nil
    /// 许可识别置信度（high/medium/low），license 字段来自 name 表还是推断。
    var licenseConfidence: String? = nil
    var copyright: String? = nil
    var sourceID: String? = nil
    /// 文件内容的 SHA-256；用于检测同一路径文件被替换。
    var sha256: String? = nil
    /// 文件大小与修改时间：扫描时没变化就复用已有记录，避免重复读盘解析。
    var fileSize: Int? = nil
    var modifiedAt: Double? = nil
    var missing: Bool? = nil
    /// 导入体检结论（文件健康 / 字符覆盖 / 字形数）；旧库缺省为 nil。
    var quality: FontQuality? = nil
    /// 风格识别结果（geometric / rounded / condensed …）；旧库缺省为 nil。
    var styles: [String]? = nil
    /// 风格识别置信度（high / medium / low）。
    var styleConfidence: String? = nil
}

struct FontFamily: Codable, Identifiable, Hashable {
    var id: String { name }
    let name: String
    var files: [FontFile]
    var active: Bool
    /// 语义标签（气质/用途），人可编辑、AI 可读可筛；旧 library.json 缺省为 nil。
    var tags: [String]? = nil
    /// 面向 AI 的使用说明（人可编辑）：适合什么、注意什么。
    var usageHint: String? = nil
    /// 显示名：用户改得更顺口的名字；只影响界面与输出，不改字体文件里的家族名。
    var displayName: String? = nil
    /// 类别覆盖：字体文件判断错了人可改；筛选、CLI / MCP 输出优先用它。
    var categoryOverride: String? = nil
    /// 商用结论覆盖：allowed / denied / unknown；人纠正 AI 的启发式判断。
    var licenseOverride: String? = nil
    /// 许可备注：为什么这么判断、出处。
    var licenseNote: String? = nil
    /// 自动识别的风格标签。
    var styles: [String]? = nil
    /// 人工改过的风格标签；非 nil 时覆盖自动识别。
    var styleOverride: [String]? = nil
    /// 自动识别的置信度。
    var styleConfidence: String? = nil

    var tagList: [String] { tags ?? [] }

    /// 实际生效的风格：人改过优先，否则用自动识别。
    var effectiveStyles: [String] {
        styleOverride ?? styles ?? []
    }

    /// 界面上显示的名字：用户改过就用改过的。
    var shownName: String {
        guard let displayName, !displayName.isEmpty else { return name }
        return displayName
    }

    /// 实际生效的类别：人改过优先。
    var effectiveCategory: String? {
        categoryOverride ?? files.first?.category
    }

    var weights: [Int] {
        Array(Set(files.compactMap { $0.weight })).sorted()
    }

    var representativeFile: FontFile? {
        files.min {
            abs(($0.weight ?? 400) - 400) < abs(($1.weight ?? 400) - 400)
        } ?? files.first
    }

    var primaryLanguage: String {
        files.first?.primaryLanguage ?? "other"
    }

    var localizedName: String? {
        files.first?.localizedName
    }
}

struct LibraryData: Codable {
    var version: Int
    var families: [FontFamily]

    init(version: Int = 1, families: [FontFamily] = []) {
        self.version = version
        self.families = families
    }

    private enum CodingKeys: String, CodingKey {
        case version, families
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        families = try container.decodeIfPresent([FontFamily].self, forKey: .families) ?? []
    }
}

struct JournalData: Codable {
    var version: Int
    var registered: [String]

    init(version: Int = 1, registered: [String] = []) {
        self.version = version
        self.registered = registered
    }

    private enum CodingKeys: String, CodingKey {
        case version, registered
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        registered = try container.decodeIfPresent([String].self, forKey: .registered) ?? []
    }
}

// MARK: - 元数据解析

struct FontMetadata {
    let family: String
    let localizedName: String?
    let style: String
    let postScriptName: String
    let faceCount: Int
    let languages: [String]
    let primaryLanguage: String
    let category: String
    let weight: Int
    let width: Int
    let isVariable: Bool
    let embeddingType: Int?
    let glyphCount: Int
    let foundry: String?
    let designer: String?
    let license: LicenseInfo
}

enum FontFileParser {
    private static let copyLock = NSLock()

    static func enumerateFonts(in directory: URL) -> [URL] {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: nil
        ) else {
            return []
        }
        var urls: [URL] = []
        for case let url as URL in enumerator {
            let name = url.lastPathComponent
            // ExFAT/U 盘会生成 ._foo.ttf 这类 AppleDouble 影子文件，不能当字体读。
            if name.hasPrefix(".") { continue }
            let ext = url.pathExtension.lowercased()
            if ["ttf", "otf", "ttc", "otc"].contains(ext) {
                urls.append(url)
            }
        }
        return urls
    }

    /// 文件大小 + 修改时间：扫描时没变就复用已有记录。
    static func fileStamp(_ url: URL) -> (size: Int, mtime: Double)? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else { return nil }
        let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
        let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        return (size, mtime)
    }

    /// 复制（可选）并解析一个字体文件；TTC 集合会拆成多个 FontFile。
    static func parse(fileURL: URL, copyInto library: URL?, sourceID: String) -> [FontFile] {
        guard let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe) else { return [] }
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()

        let finalPath: String
        if let library {
            let destination = library.appendingPathComponent(String(hash.prefix(16)) + "-" + fileURL.lastPathComponent)
            copyLock.lock()
            if !FileManager.default.fileExists(atPath: destination.path) {
                do {
                    try FileManager.default.copyItem(at: fileURL, to: destination)
                } catch {
                    copyLock.unlock()
                    return []
                }
            }
            copyLock.unlock()
            finalPath = destination.path
        } else {
            finalPath = fileURL.standardizedFileURL.path
        }

        let finalURL = URL(fileURLWithPath: finalPath)
        let stamp = fileStamp(finalURL)
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(finalURL as CFURL) as? [CTFontDescriptor],
              !descriptors.isEmpty else { return [] }
        // TTC 集合里每个 face 都是可用的一款字体：全拆出来，别只取第一个。
        let faceCount = descriptors.count
        let openType = OpenTypeParser.parse(data: data)
        var out: [FontFile] = []
        for index in 0..<faceCount {
            // 一个 CTFont 同时供 metadata / 体检 / 风格 / 许可复用，避免重复创建和读盘。
            let font = CTFontCreateWithFontDescriptor(descriptors[index], 1000, nil)
            let license = LicenseInspector.inspect(font: font)
            let metadata = metadata(
                font: font,
                descriptors: descriptors,
                openType: openType,
                license: license,
                url: finalURL
            )
            let quality = FontAuditor.audit(font: font, data: data, openType: openType)
            let style = StyleDetector.detect(font: font)
            out.append(FontFile(
                path: finalPath,
                family: metadata.family,
                style: metadata.style,
                postScriptName: metadata.postScriptName,
                faceCount: metadata.faceCount,
                faceIndex: faceCount > 1 ? index : nil,
                localizedName: metadata.localizedName,
                languages: metadata.languages,
                primaryLanguage: metadata.primaryLanguage,
                category: metadata.category,
                weight: metadata.weight,
                width: metadata.width,
                isVariable: metadata.isVariable,
                embeddingType: metadata.embeddingType,
                glyphCount: metadata.glyphCount,
                foundry: metadata.foundry,
                designer: metadata.designer,
                licenseKind: metadata.license.kind.rawValue,
                licenseName: metadata.license.name,
                licenseURL: metadata.license.url,
                licenseConfidence: metadata.license.confidence.rawValue,
                copyright: metadata.license.copyright,
                sourceID: sourceID,
                sha256: hash,
                fileSize: stamp?.size,
                modifiedAt: stamp?.mtime,
                missing: false,
                quality: quality,
                styles: style.tags.isEmpty ? nil : style.tags,
                styleConfidence: style.confidence
            ))
        }
        return out
    }

    static func metadata(at path: String, data: Data? = nil, faceIndex: Int = 0) -> FontMetadata? {
        let url = URL(fileURLWithPath: path)
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              faceIndex >= 0, faceIndex < descriptors.count else {
            return nil
        }
        let font = CTFontCreateWithFontDescriptor(descriptors[faceIndex], 1000, nil)
        let fontData = data ?? (try? Data(contentsOf: url))
        let openType = fontData.flatMap { OpenTypeParser.parse(data: $0) }
        return metadata(
            font: font,
            descriptors: descriptors,
            openType: openType,
            license: LicenseInspector.inspect(font: font),
            url: url
        )
    }

    /// 复用已有 CTFont / descriptors / openType / license 生成元数据。
    static func metadata(
        font: CTFont,
        descriptors: [CTFontDescriptor],
        openType: OpenTypeInfo?,
        license: LicenseInfo,
        url: URL
    ) -> FontMetadata {
        var actualLanguage: Unmanaged<CFString>?
        let localized = CTFontCopyLocalizedName(font, kCTFontFamilyNameKey, &actualLanguage) as String?

        let family = openType?.typographicFamily
            ?? openType?.family
            ?? name(font, kCTFontFamilyNameKey)
            ?? url.deletingPathExtension().lastPathComponent
        let style = openType?.typographicSubfamily
            ?? openType?.subfamily
            ?? name(font, kCTFontStyleNameKey)
            ?? "Regular"
        let postScriptName = openType?.postScriptName
            // kCTFontNameAttribute 是 descriptor 属性，不是 name key：直接用它取会得到 nil，
            // TTC 里多个 face 就会全部退回 family 名、在 merge 时被当成同一条。
            ?? (CTFontCopyPostScriptName(font) as String?)
            ?? family
        let foundry = name(font, kCTFontManufacturerNameKey)
        let designer = name(font, kCTFontDesignerNameKey)

        let language = detectLanguage(font)
        let category = detectCategory(family: family, style: style, openType: openType)
        let detected = detectWeightWidth(style: style)
        let weight = openType?.weight ?? detected.0
        let width = openType?.width ?? detected.1
        let isVariable = openType?.hasVariableAxes ?? false
        let embeddingType = openType?.embedding
        let glyphCount = Int(CTFontGetGlyphCount(font))

        return FontMetadata(
            family: family,
            localizedName: (localized == family) ? nil : localized,
            style: style,
            postScriptName: postScriptName,
            faceCount: descriptors.count,
            languages: language.languages,
            primaryLanguage: language.primary,
            category: category,
            weight: weight,
            width: width,
            isVariable: isVariable,
            embeddingType: embeddingType,
            glyphCount: glyphCount,
            foundry: foundry,
            designer: designer,
            license: license
        )
    }

    private static func name(_ font: CTFont, _ key: CFString) -> String? {
        CTFontCopyName(font, key) as String?
    }

    private static func detectLanguage(_ font: CTFont) -> (languages: [String], primary: String) {
        let charset = CTFontCopyCharacterSet(font)

        func count(_ range: ClosedRange<UInt32>) -> Int {
            var n = 0
            for codePoint in range where CFCharacterSetIsLongCharacterMember(charset, codePoint) {
                n += 1
            }
            return n
        }

        let cjk = count(0x4E00...0x9FFF)
        let latin = count(0x0041...0x024F)
        let kana = count(0x3040...0x30FF)
        let hangul = count(0xAC00...0xD7A3)
        let cyrillic = count(0x0400...0x04FF)
        let greek = count(0x0370...0x03FF)
        let arabic = count(0x0600...0x06FF)
        let thai = count(0x0E00...0x0E7F)
        let vietnamese = count(0x1EA0...0x1EF9)

        var languages: [String] = []
        if cjk >= 1_000 { languages.append("zh") }
        if latin >= 100 { languages.append("latin") }
        if kana >= 50 { languages.append("ja") }
        if hangul >= 500 { languages.append("ko") }
        if cyrillic >= 50 { languages.append("cyrillic") }
        if greek >= 50 { languages.append("greek") }
        if arabic >= 50 { languages.append("arabic") }
        if thai >= 20 { languages.append("thai") }
        if vietnamese >= 5 { languages.append("vietnamese") }

        let primary: String
        // 日文字体（假名多）优先判 ja：否则会被 CJK 数量判成 zh/mixed。
        if kana >= 300 {
            primary = "ja"
        } else if cjk >= 3_000 && latin >= 200 {
            primary = "mixed"
        } else if cjk >= 3_000 {
            primary = "zh"
        } else if hangul >= 1_000 {
            primary = "ko"
        } else if kana >= 100 {
            primary = "ja"
        } else if latin >= 100 {
            primary = "latin"
        } else if cyrillic >= 50 {
            primary = "cyrillic"
        } else if greek >= 50 {
            primary = "greek"
        } else if arabic >= 50 {
            primary = "arabic"
        } else {
            primary = "other"
        }
        return (languages, primary)
    }

    /// 类别：先看 OS/2 的 PANOSE / sFamilyClass（字体自己声明的设计分类），
    /// 都不可靠时再用名字关键词兜底——Bodoni、Zapfino、Bungee 这类名字里不带
    /// serif/script/display 的字，靠名字永远判不对。
    private static func detectCategory(family: String, style: String, openType: OpenTypeInfo?) -> String {
        if let openType {
            switch openType.panoseFamilyType ?? 0 {
            case 3: return "script"
            case 4: return "display"
            case 5: return "other"      // 符号字体（Webdings 一类）
            case 2:
                switch openType.panoseSerifStyle ?? 0 {
                case 2...10: return "serif"
                case 11...15: return "sans"
                default: break
                }
            default: break
            }
            if let familyClass = openType.familyClass, familyClass != 0 {
                switch familyClass >> 8 {
                case 1...5: return "serif"
                case 7: return "script"
                case 8: return "sans"
                case 9, 10: return "display"
                default: break
                }
            }
        }
        let text = (family + " " + style).lowercased()
        if text.contains("mono") || text.contains("code") || text.contains("courier") {
            return "monospace"
        }
        if text.contains("script") || text.contains("hand") || text.contains("brush") || text.contains("calligraph") {
            return "script"
        }
        if text.contains("display") || text.contains("decor") || text.contains("poster") || text.contains("ornament") {
            return "display"
        }
        if text.contains("serif") || text.contains("times") || text.contains("georgia") || text.contains("song") {
            return "serif"
        }
        // 经典衬线的家族名：这些字体 OS/2 里常常没填 PANOSE（Bodoni 系列就是），
        // 名字里也不带 serif，只能按家族名认。
        for name in ["bodoni", "garamond", "baskerville", "didot", "caslon", "palatino",
                     "bookman", "century", "cochin", "hoefler", "goudy", "jenson"] where text.contains(name) {
            return "serif"
        }
        return "sans"
    }

    private static func detectWeightWidth(style: String) -> (Int, Int) {
        let text = style.lowercased()
        let weight: Int
        if text.contains("thin") { weight = 100 }
        else if text.contains("extra light") || text.contains("extralight") || text.contains("ultra light") { weight = 200 }
        else if text.contains("light") { weight = 300 }
        else if text.contains("medium") { weight = 500 }
        else if text.contains("semi bold") || text.contains("semibold") || text.contains("demi") { weight = 600 }
        else if text.contains("extra bold") || text.contains("extrabold") || text.contains("ultra bold") { weight = 800 }
        else if text.contains("black") || text.contains("heavy") { weight = 900 }
        else if text.contains("bold") { weight = 700 }
        else { weight = 400 }

        let width: Int
        if text.contains("condensed") || text.contains("narrow") { width = 3 }
        else if text.contains("expanded") || text.contains("wide") { width = 7 }
        else { width = 5 }
        return (weight, width)
    }
}

// MARK: - 核心

final class FontStore: ObservableObject {
    @Published var families: [FontFamily] = []
    @Published var settings: Settings
    @Published var search = ""
    @Published var error: FontDockError?
    @Published var lastImport: ImportSummary?
    /// 导入完成后还没给人看过的结果卡。窗口没开时也会留着，打开时补展示。
    @Published var pendingImportReport: ImportSummary?
    @Published var isWorking = false
    @Published var workProgress: Double = 0
    @Published var workLabel = ""

    /// 正在后台注册/注销的字体操作数（自测/调试用，主线程读写）。
    private(set) var pendingFontOperations = 0
    /// 激活操作串行队列：字体注册/注销可能要读 U 盘大文件，不能堵主线程。
    private let fontQueue = DispatchQueue(label: "com.jinyu.fontdock.font-registration", qos: .userInitiated)
    /// 后台队列实际注册到系统的路径（加锁读写，退出时据此可靠清理）。
    private let systemRegisteredLock = NSLock()
    private var systemRegistered = Set<String>()
    /// 每个字族的激活代次：快速连点时只采纳最后一次操作的结果。
    private var activationGenerations: [String: Int] = [:]

    /// 导入取消：主线程写、后台解析循环读。
    private let cancelLock = NSLock()
    private var cancelRequested = false

    /// 用户点了「取消导入」：让后台循环在下一个文件前停下。
    func cancelImport() {
        guard isWorking else { return }
        cancelLock.lock()
        cancelRequested = true
        cancelLock.unlock()
        workLabel = "正在停止…"
    }

    private var isCancelled: Bool {
        cancelLock.lock()
        defer { cancelLock.unlock() }
        return cancelRequested
    }

    let config: AppConfig

    private let configRoot: URL
    private let libraryURL: URL
    private let journalURL: URL
    private let settingsURL: URL
    private var registered = Set<String>()
    private var lockFD: Int32 = -1
    private var canWriteLibrary = true

    init(config: AppConfig = AppConfig(), root: URL? = nil, libraryOverride: URL? = nil) {
        self.config = config
        let base: URL
        if let root {
            base = root
        } else {
            let support = FileManager.default
                .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent(config.supportFolderName, isDirectory: true)
            let documents = FileManager.default
                .urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent(config.supportFolderName, isDirectory: true)
            if let saved = Self.savedDataRoot(supportFolderName: config.supportFolderName) {
                base = saved
            } else if FileManager.default.fileExists(atPath: support.appendingPathComponent("settings.json").path) {
                // 老用户：数据留在 Application Support
                base = support
            } else {
                // 新用户：放到 ~/Documents，用户可见、便于备份
                base = documents
            }
        }
        self.configRoot = base
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)

        let settingsURL = base.appendingPathComponent("settings.json")
        self.settingsURL = settingsURL
        self.libraryURL = base.appendingPathComponent("library.json")
        self.journalURL = base.appendingPathComponent("journal.json")
        let defaultLibrary = base.appendingPathComponent("Fonts", isDirectory: true).path
        self.settings = Self.loadSettings(from: settingsURL, defaultLibrary: defaultLibrary)
        if let libraryOverride {
            self.settings.libraryPath = libraryOverride.path
        }

        try? FileManager.default.createDirectory(
            at: URL(fileURLWithPath: settings.libraryPath, isDirectory: true),
            withIntermediateDirectories: true
        )
        loadLibrary()
        ThumbnailCache.shared.configure(libraryRoot: libraryRoot)
    }

    // MARK: 路径与设置

    var libraryRoot: URL {
        URL(fileURLWithPath: settings.libraryPath, isDirectory: true)
    }

    var dataRoot: URL {
        configRoot
    }

    var libraryPathDisplay: String {
        settings.libraryPath.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    /// 记账文件：Application Support 里只存一个指针，指向用户选择的数据根。
    private static var pointerURL: URL? {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FontDock", isDirectory: true)
            .appendingPathComponent("location.json")
    }

    static func savedDataRoot(supportFolderName: String) -> URL? {
        guard let url = pointerURL,
              let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: String],
              let path = object["root"] else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    static func rememberDataRoot(_ url: URL) {
        guard let pointer = pointerURL else { return }
        try? FileManager.default.createDirectory(
            at: pointer.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if let data = try? JSONSerialization.data(withJSONObject: ["root": url.standardizedFileURL.path]) {
            try? data.write(to: pointer, options: .atomic)
        }
    }

    func setOnboarded(_ value: Bool) {
        settings.onboarded = value
        saveSettings()
    }

    func setLanguage(_ language: String?) {
        guard settings.language != language else { return }
        settings.language = language
        L10n.overrideLanguage = language
        saveSettings()
        NotificationCenter.default.post(name: .fontdockLanguageChanged, object: nil)
    }

    func setLibraryPath(_ url: URL) {
        let path = url.standardizedFileURL.path
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        settings.libraryPath = path
        saveSettings()
        ThumbnailCache.shared.configure(libraryRoot: libraryRoot)
        scanAll()
    }

    func setClosePopoverUnloads(_ value: Bool) {
        settings.closePopoverUnloads = value
        saveSettings()
    }

    func setSampleText(_ text: String) {
        guard settings.sampleText != text else { return }
        settings.sampleText = text
        saveSettings()
    }

    func setAllowAIRead(_ value: Bool) {
        settings.allowAIRead = value
        saveSettings()
    }

    func setAllowAIRender(_ value: Bool) {
        settings.allowAIRender = value
        saveSettings()
    }

    func setAllowAIImport(_ value: Bool) {
        settings.allowAIImport = value
        saveSettings()
    }

    func setAllowAIActivate(_ value: Bool) {
        settings.allowAIActivate = value
        saveSettings()
    }

    func addMountedFolder(_ url: URL) {
        let path = url.standardizedFileURL.path
        guard !settings.mountedPaths.contains(path) else { return }
        settings.mountedPaths.append(path)
        saveSettings()
        scanAll()
    }

    func removeMountedFolder(_ path: String) {
        settings.mountedPaths.removeAll { $0 == path }
        for family in families {
            for file in family.files where file.sourceID == path {
                _ = unregister(path: file.path)
                registered.remove(file.path)
            }
        }
        for index in families.indices.reversed() {
            families[index].files.removeAll { $0.sourceID == path }
            if families[index].files.isEmpty {
                families.remove(at: index)
            }
        }
        writeJournal()
        saveLibrary()
        saveSettings()
    }

    func rescan() {
        scanAll(force: true)
    }

    // MARK: 单实例

    func acquireLock() -> Bool {
        let path = configRoot.appendingPathComponent("instance.lock").path
        let fd = open(path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else { return false }
        if flock(fd, LOCK_EX | LOCK_NB) != 0 {
            close(fd)
            return false
        }
        lockFD = fd
        return true
    }

    // MARK: 生命周期

    func start(scan: Bool = true) {
        let journal = readJournal()
        let stalePaths = Array(Set(journal.registered))
        let activeGroups: [(String, [String])] = families.filter { $0.active }.map { family in
            (family.name, family.files.filter { $0.missing != true }.map(\.path))
        }
        registered.removeAll()
        pendingFontOperations += 1
        fontQueue.async { [weak self] in
            guard let self else { return }
            for path in stalePaths {
                _ = self.unregister(path: path)
            }
            let allPaths = activeGroups.flatMap { Array(Set($0.1)) }
            let result = self.registerBatch(allPaths)
            let succeeded = result.ok
            var failures: [(String, [String])] = []
            for (name, rawPaths) in activeGroups {
                let failed = Array(Set(rawPaths)).filter { result.failed.contains($0) }
                if !failed.isEmpty { failures.append((name, failed)) }
            }
            DispatchQueue.main.async {
                self.registered.formUnion(succeeded)
                for (name, failed) in failures {
                    if let idx = self.families.firstIndex(where: { $0.name == name }) {
                        self.families[idx].active = false
                        self.error = .registerFailed(family: name, files: failed)
                    }
                }
                self.writeJournal()
                if !failures.isEmpty { self.persistAsync() }
                self.finishFontOperation(writeState: false)
            }
        }
        if scan {
            scanAll()
        }
    }

    func shutdown() {
        fontQueue.sync { }
        systemRegisteredLock.lock()
        let live = systemRegistered
        systemRegistered.removeAll()
        systemRegisteredLock.unlock()
        for path in live {
            _ = unregister(path: path)
        }
        registered.removeAll()
        writeJournal()
        saveLibrary()
        if settings.closePopoverUnloads {
            // 关闭面板时由 UI 调 deactivateAll；退出时总归会卸载
        }
    }

    // MARK: 开关

    var activeCount: Int {
        families.filter { $0.active }.count
    }

    var filtered: [FontFamily] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return families
            .filter { family in
                query.isEmpty ||
                family.name.localizedCaseInsensitiveContains(query) ||
                (family.localizedName?.localizedCaseInsensitiveContains(query) ?? false) ||
                family.files.contains {
                    $0.style.localizedCaseInsensitiveContains(query) ||
                    $0.postScriptName.localizedCaseInsensitiveContains(query)
                }
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func setActive(_ family: FontFamily, _ on: Bool) {
        guard let index = families.firstIndex(where: { $0.name == family.name }),
              families[index].active != on else { return }

        // 先改界面状态，点击即时反馈；注册/注销在后台串行执行，失败再回滚。
        families[index].active = on
        let name = family.name
        let uniquePaths = Array(Set(families[index].files
            .filter { $0.missing != true }
            .map(\.path)))
        if on && uniquePaths.isEmpty {
            families[index].active = false
            error = .registerFailed(family: name, files: [])
            return
        }
        let generation = (activationGenerations[name] ?? 0) + 1
        activationGenerations[name] = generation
        pendingFontOperations += 1

        fontQueue.async { [weak self] in
            guard let self else { return }
            if on {
                var succeeded: [String] = []
                var failed: [String] = []
                for path in uniquePaths {
                    if self.register(path: path) {
                        succeeded.append(path)
                    } else {
                        failed.append(path)
                    }
                }
                if !failed.isEmpty {
                    for path in succeeded { _ = self.unregister(path: path) }
                    let registrationError = FontDockError.registerFailed(family: name, files: failed)
                    DispatchQueue.main.async {
                        let isCurrent = self.activationGenerations[name] == generation
                        if isCurrent,
                           let idx = self.families.firstIndex(where: { $0.name == name }) {
                            self.families[idx].active = false
                            self.error = registrationError
                        }
                        self.finishFontOperation(writeState: isCurrent)
                    }
                    return
                }
                DispatchQueue.main.async {
                    for path in succeeded { self.registered.insert(path) }
                    let isCurrent = self.activationGenerations[name] == generation
                    self.finishFontOperation(writeState: isCurrent)
                }
            } else {
                for path in uniquePaths {
                    _ = self.unregister(path: path)
                }
                DispatchQueue.main.async {
                    for path in uniquePaths { self.registered.remove(path) }
                    let isCurrent = self.activationGenerations[name] == generation
                    self.finishFontOperation(writeState: isCurrent)
                }
            }
        }
    }

    private func finishFontOperation(writeState: Bool) {
        pendingFontOperations = max(0, pendingFontOperations - 1)
        guard writeState else { return }
        writeJournal()
        persistAsync()
    }

    /// 批量/合并后的字体注册：后台串行执行，不阻塞导入/扫描的主线程收尾。
    private func queueRegistration(_ groups: [(name: String, paths: [String])]) {
        let snapshot: [(String, [String])] = groups.compactMap { group in
            let paths = Array(Set(group.paths.filter { !$0.isEmpty }))
            return paths.isEmpty ? nil : (group.name, paths)
        }
        guard !snapshot.isEmpty else { return }
        pendingFontOperations += 1
        fontQueue.async { [weak self] in
            guard let self else { return }
            let allPaths = snapshot.flatMap { $0.1 }
            let result = self.registerBatch(allPaths)
            let succeeded = result.ok
            var failures: [(String, [String])] = []
            for (name, paths) in snapshot {
                let failed = paths.filter { result.failed.contains($0) }
                if !failed.isEmpty { failures.append((name, failed)) }
            }
            DispatchQueue.main.async {
                self.registered.formUnion(succeeded)
                for (name, failed) in failures {
                    if let idx = self.families.firstIndex(where: { $0.name == name }) {
                        self.families[idx].active = false
                        self.error = .registerFailed(family: name, files: failed)
                    }
                }
                self.writeJournal()
                self.persistAsync()
                self.finishFontOperation(writeState: false)
            }
        }
    }

    /// 抓一个快照，后台编码写盘；主线程不再等 IO。
    private func persistAsync() {
        guard canWriteLibrary else { return }
        let snapshot = LibraryData(version: config.currentDataVersion, families: families)
        let url = libraryURL
        DispatchQueue.global(qos: .utility).async {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    /// 设置语义标签（去重、去空白、保持顺序）。
    func setTags(_ familyName: String, _ tags: [String]) {
        guard let index = families.firstIndex(where: { $0.name == familyName }) else { return }
        var seen = Set<String>()
        let cleaned = tags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .filter { seen.insert($0).inserted }
        families[index].tags = cleaned.isEmpty ? nil : cleaned
        saveLibrary()
    }

    /// 设置面向 AI 的使用说明（人可编辑）。
    func setUsageHint(_ familyName: String, _ hint: String?) {
        guard let index = families.firstIndex(where: { $0.name == familyName }) else { return }
        let trimmed = (hint ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        families[index].usageHint = trimmed.isEmpty ? nil : trimmed
        saveLibrary()
    }

    /// 设置显示名（人可改）；空字符串恢复字体文件里的原名。
    func setDisplayName(_ familyName: String, _ value: String?) {
        guard let index = families.firstIndex(where: { $0.name == familyName }) else { return }
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        families[index].displayName = trimmed.isEmpty ? nil : trimmed
        saveLibrary()
    }

    /// 设置类别覆盖；传 nil 恢复按字体文件判断。
    func setCategoryOverride(_ familyName: String, _ value: String?) {
        guard let index = families.firstIndex(where: { $0.name == familyName }) else { return }
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        families[index].categoryOverride = trimmed.isEmpty ? nil : trimmed
        saveLibrary()
    }

    /// 设置商用结论覆盖（allowed / denied / unknown）与备注。
    func setLicenseOverride(_ familyName: String, _ value: String?, note: String?) {
        guard let index = families.firstIndex(where: { $0.name == familyName }) else { return }
        let kind = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        families[index].licenseOverride = kind.isEmpty ? nil : kind
        let trimmedNote = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        families[index].licenseNote = trimmedNote.isEmpty ? nil : trimmedNote
        saveLibrary()
    }

    /// 设置风格标签（人可改）；传空数组恢复自动识别。
    func setStyles(_ familyName: String, _ value: [String]?) {
        guard let index = families.firstIndex(where: { $0.name == familyName }) else { return }
        let cleaned = (value ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && FontStyleTag.all.contains($0) }
        var seen = Set<String>()
        let unique = cleaned.filter { seen.insert($0).inserted }
        families[index].styleOverride = unique.isEmpty ? nil : unique
        saveLibrary()
    }

    /// 删除一个字体家族。removeFiles=true 时只把托管库里的文件移到废纸篓
    /// （可恢复）；挂载目录 / 外部路径的文件永远不碰。
    @discardableResult
    func deleteFamily(_ familyName: String, removeFiles: Bool) -> Bool {
        guard let index = families.firstIndex(where: { $0.name == familyName }) else { return false }
        let family = families[index]
        unregister(family: family)
        families.remove(at: index)

        if removeFiles {
            let rootPath = libraryRoot.standardizedFileURL.path + "/"
            var seen = Set<String>()
            for file in family.files where file.missing != true {
                // TTC 里多个 face 共用一个文件，只处理一次。
                guard seen.insert(file.path).inserted else { continue }
                let url = URL(fileURLWithPath: file.path).standardizedFileURL
                guard url.path.hasPrefix(rootPath),
                      FileManager.default.fileExists(atPath: url.path) else { continue }
                try? FileManager.default.trashItem(at: url, resultingItemURL: nil)
            }
        }
        writeJournal()
        saveLibrary()
        return true
    }

    /// 重新审计全部字体文件，把体检结论写回索引。
    /// 用于：老库升级后补字段、字体文件被替换后刷新。
    @discardableResult
    func reauditAll() -> (checked: Int, failed: Int) {
        var checked = 0
        var failed = 0
        for familyIndex in families.indices {
            for fileIndex in families[familyIndex].files.indices {
                let file = families[familyIndex].files[fileIndex]
                guard file.missing != true else { continue }
                if let quality = FontAuditor.audit(path: file.path, faceIndex: file.faceIndex ?? 0) {
                    families[familyIndex].files[fileIndex].quality = quality
                    checked += 1
                } else {
                    failed += 1
                }
                let style = StyleDetector.detect(path: file.path, faceIndex: file.faceIndex ?? 0)
                families[familyIndex].files[fileIndex].styles = style.tags.isEmpty ? nil : style.tags
                families[familyIndex].files[fileIndex].styleConfidence = style.confidence
            }
        }
        for familyIndex in families.indices {
            if let rep = families[familyIndex].representativeFile {
                families[familyIndex].styles = rep.styles
                families[familyIndex].styleConfidence = rep.styleConfidence
            }
        }
        if checked > 0 { saveLibrary() }
        return (checked, failed)
    }

    func setActive(_ selected: [FontFamily], _ on: Bool) {
        for family in selected { setActive(family, on) }
    }

    func deactivateAll() {
        for index in families.indices where families[index].active {
            unregister(family: families[index])
            families[index].active = false
        }
        writeJournal()
        saveLibrary()
    }

    func activateAll() {
        setActive(families, true)
    }

    private func register(family: FontFamily) -> FontDockError? {
        guard !family.files.isEmpty else {
            return .registerFailed(family: family.name, files: [])
        }
        var failed: [String] = []
        for file in family.files where file.missing != true {
            // TTC 里多个 face 共用一个文件路径：同一个文件只注册一次。
            if registered.contains(file.path) { continue }
            if register(path: file.path) {
                registered.insert(file.path)
            } else {
                failed.append(file.path)
            }
        }
        return failed.isEmpty ? nil : .registerFailed(family: family.name, files: failed)
    }

    private func unregister(family: FontFamily) {
        for file in family.files {
            _ = unregister(path: file.path)
            registered.remove(file.path)
        }
    }

    @discardableResult
    private func register(path: String) -> Bool {
        let url = URL(fileURLWithPath: path)
        var error: Unmanaged<CFError>?
        if CTFontManagerRegisterFontsForURL(url as CFURL, .session, &error) {
            systemRegisteredLock.lock()
            systemRegistered.insert(path)
            systemRegisteredLock.unlock()
            return true
        }
        if isAvailable(path) {
            systemRegisteredLock.lock()
            systemRegistered.insert(path)
            systemRegisteredLock.unlock()
            return true
        }
        return false
    }

    /// 批量注册：CoreText 批量接口一次处理多个文件，比逐个注册快且不阻塞主线程。
    private func registerBatch(_ rawPaths: [String]) -> (ok: Set<String>, failed: Set<String>) {
        let unique = Array(Set(rawPaths.filter { !$0.isEmpty }))
        guard !unique.isEmpty else { return ([], []) }
        if unique.count < 4 {
            var ok = Set<String>()
            var failed = Set<String>()
            for path in unique {
                if register(path: path) { ok.insert(path) } else { failed.insert(path) }
            }
            return (ok, failed)
        }
        let urls = unique.map { URL(fileURLWithPath: $0) as CFURL } as CFArray
        let semaphore = DispatchSemaphore(value: 0)
        let lock = NSLock()
        var hasError = false
        CTFontManagerRegisterFontURLs(urls, .session, true) { errors, done in
            if let list = errors as? [Any], !list.isEmpty {
                lock.lock()
                hasError = true
                lock.unlock()
            }
            if done { semaphore.signal() }
            return true
        }
        semaphore.wait()
        if !hasError {
            systemRegisteredLock.lock()
            systemRegistered.formUnion(unique)
            systemRegisteredLock.unlock()
            return (Set(unique), [])
        }
        // 批量有错时逐个确认，区分真正不可用的路径。
        var ok = Set<String>()
        var failed = Set<String>()
        for path in unique {
            if register(path: path) { ok.insert(path) } else { failed.insert(path) }
        }
        return (ok, failed)
    }

    @discardableResult
    private func unregister(path: String) -> Bool {
        let url = URL(fileURLWithPath: path)
        var error: Unmanaged<CFError>?
        _ = CTFontManagerUnregisterFontsForURL(url as CFURL, .session, &error)
        let removed = !isAvailable(path)
        if removed {
            systemRegisteredLock.lock()
            systemRegistered.remove(path)
            systemRegisteredLock.unlock()
        }
        return removed
    }

    private func isAvailable(_ path: String) -> Bool {
        let array = CTFontManagerCopyAvailableFontURLs() as NSArray
        for item in array {
            if let url = item as? NSURL, url.path == path {
                return true
            }
        }
        return false
    }

    // MARK: 导入 / 扫描

    func importFonts(_ urls: [URL]) {
        cancelLock.lock()
        cancelRequested = false
        cancelLock.unlock()
        isWorking = true
        workProgress = 0
        workLabel = "解压 / 导入…"
        let library = libraryRoot
        let inputs = urls

        DispatchQueue.global(qos: .userInitiated).async {
            let expanded = Self.expandSources(inputs)
            let files = expanded.fonts
            var failures = expanded.failures

            guard !files.isEmpty else {
                DispatchQueue.main.async {
                    for directory in expanded.tempDirs {
                        try? FileManager.default.removeItem(at: directory)
                    }
                    self.isWorking = false
                    self.workProgress = 1
                    self.workLabel = ""
                    let summary = ImportSummary(imported: 0, failures: failures)
                    self.lastImport = summary
                    self.pendingImportReport = summary
                    self.error = failures.first ?? self.error ?? .noImportableFonts
                }
                return
            }

            DispatchQueue.main.async {
                self.workLabel = "解析 \(files.count) 个字体…"
            }

            let total = files.count
            let lock = NSLock()
            var slots = [[FontFile]](repeating: [], count: total)
            var failedFlags = [Bool](repeating: false, count: total)
            var completed = 0
            var lastReported = -1
            let step = max(1, total / 30)

            let queue = OperationQueue()
            queue.qualityOfService = .userInitiated
            queue.maxConcurrentOperationCount = max(2, min(8, ProcessInfo.processInfo.activeProcessorCount))

            for (index, url) in files.enumerated() {
                queue.addOperation { [weak self] in
                    guard let self else { return }
                    if self.isCancelled { return }
                    let faces = FontFileParser.parse(fileURL: url, copyInto: library, sourceID: "managed")
                    lock.lock()
                    if faces.isEmpty {
                        failedFlags[index] = true
                    } else {
                        slots[index] = faces
                    }
                    completed += 1
                    let current = completed
                    let shouldReport = current == total || current - lastReported >= step
                    if shouldReport { lastReported = current }
                    lock.unlock()
                    if shouldReport {
                        DispatchQueue.main.async {
                            self.workProgress = Double(current) / Double(total)
                            self.workLabel = "解析 \(current)/\(total) · \(url.lastPathComponent)"
                        }
                    }
                }
            }
            queue.waitUntilAllOperationsAreFinished()

            let parsed = slots.flatMap { $0 }
            for index in 0..<total where failedFlags[index] {
                failures.append(.unreadableFont(file: files[index].lastPathComponent))
            }

            DispatchQueue.main.async {
                for directory in expanded.tempDirs {
                    try? FileManager.default.removeItem(at: directory)
                }
                self.merge(parsed)
                self.isWorking = false
                self.workProgress = 1
                self.workLabel = ""
                self.cancelLock.lock()
                self.cancelRequested = false
                self.cancelLock.unlock()
                let summary = Self.summarize(parsed, failures: failures)
                self.lastImport = summary
                self.pendingImportReport = summary
                if parsed.isEmpty {
                    self.error = failures.first ?? .noImportableFonts
                }
            }
        }
    }

    /// 把一次导入整理成结果页要用的数据：新增了哪些 family、哪些需要人看一眼。
    private static func summarize(_ files: [FontFile], failures: [FontDockError]) -> ImportSummary {
        var summary = ImportSummary(imported: files.count, failures: failures)
        var seen = Set<String>()
        for file in files {
            if seen.insert(file.family).inserted {
                summary.addedFamilies.append(file.family)
            }
            guard let quality = file.quality, quality.tier != "ok" else { continue }
            guard !summary.issues.contains(where: { $0.family == file.family }) else { continue }
            summary.issues.append(ImportIssue(
                family: file.family,
                tier: quality.tier,
                summary: quality.summary,
                license: licenseVerdict(file.licenseKind),
                missingSample: quality.missingSample ?? [],
                missingTotal: quality.missingCount ?? (quality.missingSample?.count ?? 0)
            ))
        }
        return summary
    }

    /// 商用结论：一句话，不堆条款。
    private static func licenseVerdict(_ kind: String?) -> String {
        switch (kind ?? "").lowercased() {
        case "ofl", "apache", "mit", "ufl", "cc0":
            return "可商用"
        case "proprietary":
            return "商业授权 · 用途需核对"
        default:
            return "许可不明 · 用前要核对"
        }
    }

    func scanAll(force: Bool = false) {
        guard !isWorking else { return }
        isWorking = true
        workProgress = 0
        workLabel = force ? "重新扫描字体…" : "扫描字体…"

        let managed = libraryRoot
        let mounted = settings.mountedPaths.map { URL(fileURLWithPath: $0, isDirectory: true) }
        let sources: [(URL, String)] = [(managed, "managed")] + mounted.map { ($0, $0.path) }
        // 主线程先快照已有索引，后台按 path 对比 mtime/size，跳过没变化的字体。
        let existing = Dictionary(grouping: families.flatMap(\.files), by: \.path)

        DispatchQueue.global(qos: .userInitiated).async {
            var all: [(url: URL, sourceID: String)] = []
            var seenPaths = Set<String>()
            for (directory, sourceID) in sources {
                for url in FontFileParser.enumerateFonts(in: directory) {
                    let path = url.standardizedFileURL.path
                    // 同一个文件只扫一次；挂载目录与托管库重叠时以先出现的来源为准。
                    if seenPaths.insert(path).inserted {
                        all.append((url, sourceID))
                    }
                }
            }

            let total = all.count
            if total == 0 {
                DispatchQueue.main.async {
                    self.merge([])
                    self.markMissing()
                    self.isWorking = false
                    self.workProgress = 1
                    self.workLabel = ""
                }
                return
            }

            var results = [[FontFile]](repeating: [], count: total)
            var toParse: [(index: Int, url: URL, sourceID: String)] = []
            var completed = 0
            for (index, item) in all.enumerated() {
                let path = item.url.standardizedFileURL.path
                if !force,
                   let old = existing[path],
                   let first = old.first,
                   let oldSize = first.fileSize,
                   let oldMtime = first.modifiedAt,
                   let stamp = FontFileParser.fileStamp(item.url),
                   oldSize == stamp.size,
                   abs(oldMtime - stamp.mtime) < 0.001,
                   old.allSatisfy({ $0.quality != nil && $0.styleConfidence != nil }) {
                    results[index] = old.map { file in
                        var copy = file
                        copy.sourceID = item.sourceID
                        copy.missing = false
                        return copy
                    }
                    completed += 1
                } else {
                    toParse.append((index, item.url, item.sourceID))
                }
            }

            let lock = NSLock()
            var lastReported = -1
            let step = max(1, total / 30)
            if completed > 0 {
                DispatchQueue.main.async {
                    if self.isWorking { self.workProgress = Double(completed) / Double(total) }
                }
            }

            let queue = OperationQueue()
            queue.qualityOfService = .userInitiated
            queue.maxConcurrentOperationCount = max(2, min(8, ProcessInfo.processInfo.activeProcessorCount))
            for work in toParse {
                queue.addOperation {
                    let faces = FontFileParser.parse(fileURL: work.url, copyInto: nil, sourceID: work.sourceID)
                    lock.lock()
                    results[work.index] = faces
                    completed += 1
                    let current = completed
                    let shouldReport = current == total || current - lastReported >= step
                    if shouldReport { lastReported = current }
                    lock.unlock()
                    if shouldReport {
                        DispatchQueue.main.async {
                            if self.isWorking { self.workProgress = Double(current) / Double(total) }
                        }
                    }
                }
            }
            queue.waitUntilAllOperationsAreFinished()

            let parsed = results.flatMap { $0 }
            DispatchQueue.main.async {
                self.merge(parsed)
                self.markMissing()
                self.isWorking = false
                self.workProgress = 1
                self.workLabel = ""
            }
        }
    }

    private static func expandSources(_ urls: [URL]) -> (fonts: [URL], tempDirs: [URL], failures: [FontDockError]) {
        var files: [URL] = []
        var tempDirs: [URL] = []
        var failures: [FontDockError] = []

        for url in urls {
            let ext = url.pathExtension.lowercased()
            if ext == "zip" {
                do {
                    let directory = try unzip(url)
                    tempDirs.append(directory)
                    files.append(contentsOf: FontFileParser.enumerateFonts(in: directory))
                } catch {
                    failures.append(.archiveFailed(file: url.lastPathComponent, reason: error.localizedDescription))
                }
                continue
            }

            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue {
                files.append(contentsOf: FontFileParser.enumerateFonts(in: url))
            } else {
                if ["ttf", "otf", "ttc", "otc"].contains(url.pathExtension.lowercased()) {
                    files.append(url)
                }
            }
        }

        let unique = Array(Set(files)).sorted { $0.path < $1.path }
        return (unique, tempDirs, failures)
    }

    private static func unzip(_ url: URL) throws -> URL {
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("FontDockUnzip-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", url.path, destination.path]
        let errorPipe = Pipe()
        process.standardError = errorPipe

        do {
            try process.run()
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw NSError(domain: "FontDock", code: 1, userInfo: [
                NSLocalizedDescriptionKey: error.localizedDescription
            ])
        }

        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let data = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let message = String(data: data, encoding: .utf8) ?? "解压失败"
            try? FileManager.default.removeItem(at: destination)
            throw NSError(domain: "FontDock", code: 1, userInfo: [
                NSLocalizedDescriptionKey: message
            ])
        }
        return destination
    }

    /// 导入时自动填的语义标签：只用能确定的事实（风格 / 语言 / 可变），不猜用途。
    /// 「适合什么」不自动写 —— AI 会读它，模板套话比空值更糟。
    private func autoTags(for file: FontFile) -> [String]? {
        var tags: [String] = []
        for code in (file.styles ?? []).prefix(2) {
            tags.append(FontStyleTag.label(code))
        }
        switch file.primaryLanguage {
        case "zh": tags.append(L("中文", "Chinese"))
        case "mixed": tags.append(L("中西", "Mixed"))
        case "latin": tags.append(L("西文", "Latin"))
        case "ja": tags.append(L("日文", "Japanese"))
        case "ko": tags.append(L("韩文", "Korean"))
        case "vietnamese": tags.append(L("越南语", "Vietnamese"))
        case "cyrillic": tags.append(L("西里尔", "Cyrillic"))
        case "greek": tags.append(L("希腊", "Greek"))
        case "arabic": tags.append(L("阿拉伯", "Arabic"))
        case "thai": tags.append(L("泰文", "Thai"))
        default: break
        }
        if file.isVariable == true { tags.append(L("可变", "Variable")) }
        return tags.isEmpty ? nil : Array(tags.prefix(4))
    }

    private func merge(_ files: [FontFile]) {
        var changed = false
        var familyIndices: [String: Int] = [:]
        for (index, family) in families.enumerated() {
            familyIndices[family.name] = index
        }
        var pendingRegistration: [(name: String, paths: [String])] = []
        for file in files {
            if let familyIndex = familyIndices[file.family] {
                if let fileIndex = families[familyIndex].files.firstIndex(where: {
                    ($0.path == file.path && $0.faceIndex == file.faceIndex) ||
                    $0.postScriptName == file.postScriptName ||
                    ($0.weight == file.weight && $0.style == file.style)
                }) {
                    if families[familyIndex].files[fileIndex] != file {
                        families[familyIndex].files[fileIndex] = file
                        changed = true
                    }
                } else {
                    families[familyIndex].files.append(file)
                    changed = true
                    if families[familyIndex].active {
                        pendingRegistration.append((families[familyIndex].name, [file.path]))
                    }
                }
                if families[familyIndex].styles == nil, let styles = file.styles {
                    families[familyIndex].styles = styles
                    families[familyIndex].styleConfidence = file.styleConfidence
                    changed = true
                }
            } else {
                // 导入默认激活：只有体检没问题的字体才自动打开开关；
                // 覆盖不足 / 别用 的字体留未激活，等人看一眼。
                let healthy = file.missing != true && (file.quality?.tier ?? "ok") == "ok"
                let newIndex = families.count
                familyIndices[file.family] = newIndex
                families.append(FontFamily(
                    name: file.family,
                    files: [file],
                    active: healthy,
                    tags: autoTags(for: file),
                    styles: file.styles,
                    styleConfidence: file.styleConfidence
                ))
                if healthy {
                    pendingRegistration.append((file.family, [file.path]))
                }
                changed = true
            }
        }

        if changed {
            families.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            ThumbnailCache.shared.invalidateMetadata()
            writeJournal()
            saveLibrary()
            if !pendingRegistration.isEmpty {
                queueRegistration(pendingRegistration)
            }
        }
    }

    private func markMissing() {
        var changed = false
        for familyIndex in families.indices {
            for fileIndex in families[familyIndex].files.indices {
                let path = families[familyIndex].files[fileIndex].path
                let exists = FileManager.default.fileExists(atPath: path)
                let missing = !exists
                let wasMissing = families[familyIndex].files[fileIndex].missing == true
                if families[familyIndex].files[fileIndex].missing != missing {
                    families[familyIndex].files[fileIndex].missing = missing
                    changed = true
                }
                if !exists && !wasMissing {
                    _ = unregister(path: path)
                    registered.remove(path)
                }
            }
            if families[familyIndex].active && families[familyIndex].files.allSatisfy({ $0.missing == true }) {
                families[familyIndex].active = false
                changed = true
            }
        }
        if changed {
            writeJournal()
            saveLibrary()
        }
    }

    // MARK: 持久化

    private static func loadSettings(from url: URL, defaultLibrary: String) -> Settings {
        guard let data = try? Data(contentsOf: url),
              let settings = try? JSONDecoder().decode(Settings.self, from: data) else {
            return Settings(libraryPath: defaultLibrary)
        }
        return settings
    }

    private func saveSettings() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        try? data.write(to: settingsURL, options: .atomic)
    }

    /// 记住用户手工拖过的浮窗高度；传 nil 恢复「按内容自动」。
    func setPopoverHeight(_ height: CGFloat?) {
        guard settings.popoverHeight != height else { return }
        settings.popoverHeight = height
        saveSettings()
    }

    private func loadLibrary() {
        guard let data = try? Data(contentsOf: libraryURL) else { return }
        do {
            let library = try JSONDecoder().decode(LibraryData.self, from: data)
            guard library.version <= config.currentDataVersion else {
                error = .dataVersionTooNew(library.version)
                canWriteLibrary = false
                return
            }
            families = library.families
        } catch {
            self.error = .libraryCorrupted(error.localizedDescription)
            canWriteLibrary = false
        }
    }

    private func saveLibrary() {
        guard canWriteLibrary else { return }
        let library = LibraryData(version: config.currentDataVersion, families: families)
        guard let data = try? JSONEncoder().encode(library) else { return }
        try? data.write(to: libraryURL, options: .atomic)
    }

    private func readJournal() -> JournalData {
        guard let data = try? Data(contentsOf: journalURL),
              let journal = try? JSONDecoder().decode(JournalData.self, from: data) else {
            return JournalData()
        }
        guard journal.version <= config.currentDataVersion else {
            error = .dataVersionTooNew(journal.version)
            return JournalData()
        }
        return journal
    }

    private func writeJournal() {
        let journal = JournalData(version: config.currentDataVersion, registered: Array(registered).sorted())
        guard let data = try? JSONEncoder().encode(journal) else { return }
        try? data.write(to: journalURL, options: .atomic)
    }
}
