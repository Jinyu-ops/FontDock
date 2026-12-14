import Foundation
import CoreText

/// 导入体检：文件能不能用、字够不够、字形全不全。
/// 只回答「能不能放心用」，不评价风格——风格靠 tags / usageHint / 缩略图。
struct QualityCheck: Codable, Hashable {
    let id: String
    let level: String      // ok / warn / bad
    let summary: String
}

struct FontQuality: Codable, Hashable {
    var tier: String       // ok / warn / bad
    var summary: String
    var checks: [QualityCheck]
    /// 常用字里缺的字样本（最多 6 个），给人看「缺哪几个字」；旧库没有这个字段。
    var missingSample: [String]? = nil
    /// 常用字里一共缺多少个字（不止样本）。旧库没有这个字段。
    var missingCount: Int? = nil
}

enum FontAuditor {
    private static let levelOrder = ["ok": 0, "warn": 1, "bad": 2]

    /// 对单个字体文件做体检；解析不了返回 nil（调用方按损坏处理）。
    static func audit(path: String, data: Data? = nil, faceIndex: Int = 0) -> FontQuality? {
        let url = URL(fileURLWithPath: path)
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              faceIndex >= 0, faceIndex < descriptors.count else { return nil }
        let font = CTFontCreateWithFontDescriptor(descriptors[faceIndex], 1000, nil)
        let fontData = data ?? (try? Data(contentsOf: url))
        let openType = fontData.flatMap { OpenTypeParser.parse(data: $0) }
        return audit(font: font, data: fontData, openType: openType)
    }

    /// 复用已创建的 CTFont / Data / OpenTypeInfo，避免重复读盘和解析。
    static func audit(font: CTFont, data: Data?, openType: OpenTypeInfo?) -> FontQuality {
        let fontData = data
        let bytes = fontData?.count ?? 0

        var checks: [QualityCheck] = []
        var worst = "ok"
        var missingSample: [String] = []
        var missingCount: Int? = nil
        func add(_ id: String, _ level: String, _ summary: String) {
            checks.append(QualityCheck(id: id, level: level, summary: summary))
            if (levelOrder[level] ?? 0) > (levelOrder[worst] ?? 0) { worst = level }
        }

        // A. 文件健康
        // TTC（字体集合，如 macOS 自带的中文字体）不是单 sfnt，OpenTypeParser 读不出表结构，
        // 但 CoreText 能正常加载——不能当成损坏。
        let header = fontData.map { Array($0.prefix(4)) } ?? []
        let isCollection = header == [0x74, 0x74, 0x63, 0x66] // "ttcf"
        if bytes < 10_000 {
            add("health", "bad", "文件只有 \(bytes) 字节，可能是子集或没下载完整")
        } else if openType == nil && !isCollection {
            add("health", "bad", "读不出字体表结构，文件可能损坏")
        } else if isCollection {
            add("health", "ok", "字体集合（TTC），文件结构完整（\(max(1, bytes / 1024)) KB）")
        } else {
            add("health", "ok", "文件结构完整（\(max(1, bytes / 1024)) KB）")
        }

        // B. 字符覆盖
        let cjk = coveredCount(font, Gb2312.level1)
        let cjk2 = coveredCount(font, Gb2312.level2)
        let latin = coveredCount(font, Gb2312.basicLatin)
        let isCJK = cjk >= Gb2312.level1.count / 10

        if isCJK {
            let pct1 = Double(cjk) / Double(Gb2312.level1.count) * 100
            let pct2 = Double(cjk2) / Double(Gb2312.level2.count) * 100
            if pct1 >= 99 {
                add("coverage", "ok", String(format: "常用字覆盖 %.1f%%，生僻字 %.0f%%", pct1, pct2))
            } else if pct1 >= 90 {
                missingSample = missingChars(font, Gb2312.level1)
                missingCount = Gb2312.level1.count - cjk
                add("coverage", "warn",
                    String(format: "常用字覆盖 %.1f%%（缺 %d 字），生僻字 %.0f%%",
                           pct1, Gb2312.level1.count - cjk, pct2))
            } else {
                missingSample = missingChars(font, Gb2312.level1)
                missingCount = Gb2312.level1.count - cjk
                add("coverage", "bad", String(format: "常用字只覆盖 %.1f%%，大段中文会掉字", pct1))
            }
        } else {
            add("coverage", "ok", "西文字体：基本拉丁 \(latin)/95")
        }

        // C. 字形完整性
        let glyphs = CTFontGetGlyphCount(font)
        if glyphs < 50 {
            add("glyphs", "bad", "只有 \(glyphs) 个字形，几乎不可用")
        } else {
            add("glyphs", "ok", "\(glyphs) 个字形")
        }

        // 汇总：一句话说清能不能用
        let tier: String
        let summary: String
        switch worst {
        case "bad":
            tier = "bad"
            summary = "不建议使用：" + (checks.first { $0.level == "bad" }?.summary ?? "文件或覆盖有问题")
        case "warn":
            tier = "warn"
            summary = checks.first { $0.level == "warn" }?.summary ?? "有需要注意的地方"
        default:
            tier = "ok"
            summary = isCJK ? "可用：中文覆盖完整" : "可用：西文字体"
        }
        return FontQuality(tier: tier, summary: summary, checks: checks, missingSample: missingSample, missingCount: missingCount)
    }

    /// 找出常用字里缺的字（去重后取前 limit 个），给结果卡显示「缺 3 字：盒、鑫、茶」。
    private static func missingChars(_ font: CTFont, _ text: String, limit: Int = 6) -> [String] {
        let units = Array(text.utf16)
        var out: [String] = []
        var seen = Set<String>()
        var i = 0
        let chunk = 512
        while i < units.count && out.count < limit {
            let end = min(i + chunk, units.count)
            let slice = Array(units[i..<end])
            var glyphs = [CGGlyph](repeating: 0, count: slice.count)
            _ = CTFontGetGlyphsForCharacters(font, slice, &glyphs, slice.count)
            for (k, glyph) in glyphs.enumerated() where glyph == 0 && out.count < limit {
                guard let scalar = UnicodeScalar(slice[k]) else { continue }
                let ch = String(Character(scalar))
                if seen.insert(ch).inserted { out.append(ch) }
            }
            i = end
        }
        return out
    }

    /// 批量查覆盖：按 UTF-16 拆块调 CoreText，比逐字符快一个量级。
    /// 返回值来自 glyph id 是否为 0；CTFontGetGlyphsForCharacters 的布尔值
    /// 只表示「是否全部命中」，部分命中时仍会填充数组，所以只看数组。
    private static func coveredCount(_ font: CTFont, _ text: String) -> Int {
        let units = Array(text.utf16)
        var covered = 0
        var i = 0
        let chunk = 512
        while i < units.count {
            let end = min(i + chunk, units.count)
            let slice = Array(units[i..<end])
            var glyphs = [CGGlyph](repeating: 0, count: slice.count)
            _ = CTFontGetGlyphsForCharacters(font, slice, &glyphs, slice.count)
            covered += glyphs.filter { $0 != 0 }.count
            i = end
        }
        return covered
    }
}
