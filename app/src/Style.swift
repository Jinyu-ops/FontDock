import Foundation
import CoreText
import CoreGraphics

/// 风格标签目录。
///
/// 实测本机 74 个字体后决定：只自动识别「名字里写明的」+「能量出来的」，
/// 其余留给人工。理由：
/// - PANOSE 的 bProportion 只有 1/74 填了值、bContrast 10/74、name 里 geometric 命中 0；
/// - 字形几何分析在本机字体上不稳定（CoreText 路径数不出双层 a 的两个洞，
///   双层 a 与单层 a 都返回 1 个洞），靠它判「几何」会乱标。
enum FontStyleTag {
    /// 自动识别能出的标签。
    static let automatic = ["geometric", "humanist", "condensed", "extended", "black", "rounded", "slab", "didone"]
    /// 只能人工打的标签：这是感受，不是几何特征。
    static let manualOnly = ["retro", "funny", "tech", "elegant"]
    static let all = automatic + manualOnly

    static func label(_ code: String) -> String {
        switch code {
        case "geometric": return L("几何", "Geometric")
        case "humanist": return L("人文", "Humanist")
        case "condensed": return L("窄体", "Condensed")
        case "extended": return L("宽体", "Extended")
        case "black": return L("粗黑", "Black")
        case "rounded": return L("圆体", "Rounded")
        case "slab": return L("粗衬线", "Slab")
        case "didone": return L("现代衬线", "Didone")
        case "retro": return L("复古", "Retro")
        case "funny": return L("卡通", "Funny")
        case "tech": return L("科技", "Tech")
        case "elegant": return L("优雅", "Elegant")
        default: return code
        }
    }
}

enum StyleDetector {
    /// 读字体名字与字形测量判断风格；返回标签与置信度（high / medium / low）。
    static func detect(path: String, faceIndex: Int = 0) -> (tags: [String], confidence: String) {
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(
            URL(fileURLWithPath: path) as CFURL
        ) as? [CTFontDescriptor],
        !descriptors.isEmpty else {
            return ([], "low")
        }
        let descriptor = (faceIndex >= 0 && faceIndex < descriptors.count) ? descriptors[faceIndex] : descriptors[0]
        let font = CTFontCreateWithFontDescriptor(descriptor, 1000, nil)
        return detect(font: font)
    }

    /// 复用已经创建好的 CTFont（1000pt）做风格判断。
    static func detect(font: CTFont) -> (tags: [String], confidence: String) {
        // 名字：family + full name + style，全部小写。
        let familyName = (CTFontCopyName(font, kCTFontFamilyNameKey) as String? ?? "")
        let fullName = (CTFontCopyName(font, kCTFontFullNameKey) as String? ?? "")
        let styleName = (CTFontCopyName(font, kCTFontStyleNameKey) as String? ?? "")
        let text = "\(familyName) \(fullName) \(styleName)".lowercased()

        var tags: [String] = []
        var fromName = Set<String>()
        var fromMeasure = Set<String>()

        func mark(_ tag: String, byName: Bool) {
            if byName { fromName.insert(tag) } else { fromMeasure.insert(tag) }
            if !tags.contains(tag) { tags.append(tag) }
        }

        // 1. 名字里写明的。
        if text.contains("rounded") || text.contains("maru") || text.contains("丸") {
            mark("rounded", byName: true)
        }
        if text.contains("slab") {
            mark("slab", byName: true)
        }
        if text.contains("didone") || text.contains("didot") || text.contains("bodoni") {
            mark("didone", byName: true)
        }
        if text.contains("geometric") || text.contains("futura")
            || text.contains("century gothic") || text.contains("avant garde") {
            mark("geometric", byName: true)
        }
        if text.contains("humanist") || text.contains("gill sans") {
            mark("humanist", byName: true)
        }
        if text.contains("condensed") || text.contains("narrow") || text.contains("compressed") {
            mark("condensed", byName: true)
        }
        if text.contains("extended") || text.contains("expanded") {
            mark("extended", byName: true)
        }

        // 2. 能量出来的：H 的宽高比、竖笔画厚度。
        let capHeight = CTFontGetCapHeight(font)
        if let hBox = glyphBox(font, "H"), hBox.height > 0 {
            let hRatio = hBox.width / hBox.height
            if hRatio < 0.62 {
                mark("condensed", byName: false)
            }
            if let lBox = glyphBox(font, "l") {
                let strokeRatio = lBox.width / hBox.height
                // 只抓「设计上就超粗」的展示字体；Bold 字重通常 0.3 上下，不触发。
                if strokeRatio > 0.5 {
                    mark("black", byName: false)
                }
            }
        }
        _ = capHeight

        // 去重后按固定顺序排。
        var seen = Set<String>()
        let cleaned = FontStyleTag.automatic.filter { tag in
            tags.contains(tag) && seen.insert(tag).inserted
        } + tags.filter { !FontStyleTag.automatic.contains($0) && seen.insert($0).inserted }

        let hitCount = fromName.union(fromMeasure).count
        let confidence: String
        if !fromName.isDisjoint(with: fromMeasure) {
            confidence = "high"
        } else if hitCount >= 2 {
            confidence = "high"
        } else if hitCount == 1 {
            confidence = "medium"
        } else {
            confidence = "low"
        }
        return (cleaned, confidence)
    }

    private static func glyphBox(_ font: CTFont, _ character: Character) -> CGRect? {
        var glyph = CGGlyph(0)
        let scalars = Array(String(character).utf16)
        guard CTFontGetGlyphsForCharacters(font, scalars, &glyph, 1), glyph != 0,
              let path = CTFontCreatePathForGlyph(font, glyph, nil) else { return nil }
        let box = path.boundingBoxOfPath
        return (box.width > 0 && box.height > 0) ? box : nil
    }
}
