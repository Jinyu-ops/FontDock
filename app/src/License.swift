import Foundation
import CoreText

enum LicenseKind: String, Codable, CaseIterable {
    case ofl
    case apache
    case mit
    case ufl
    case cc0
    case proprietary
    case unknown

    var label: String {
        switch self {
        case .ofl: return "OFL"
        case .apache: return "Apache"
        case .mit: return "MIT"
        case .ufl: return "UFL"
        case .cc0: return "CC0"
        case .proprietary: return "Proprietary"
        case .unknown: return "Unknown"
        }
    }
}

/// 许可识别置信度：high = 字体 name 表里明确写了许可；medium = 由 license URL 或版权文本推断；low = 无证据。
enum LicenseConfidence: String, Codable {
    case high
    case medium
    case low
}

struct LicenseInfo {
    var kind: LicenseKind = .unknown
    var name: String?
    var url: String?
    var copyright: String?
    var confidence: LicenseConfidence = .low
}

/// 商用结论：字体文件里通常只写「All rights reserved」，读不到「免费商用」声明。
enum CommercialUse {
    case allowed
    case denied
    case unknown
}

extension LicenseKind {
    var commercialUse: CommercialUse {
        switch self {
        case .ofl, .apache, .mit, .ufl, .cc0: return .allowed
        case .proprietary: return .denied
        case .unknown: return .unknown
        }
    }
}

/// 已知官方声明免费商用的字体家族（按家族名包含匹配）。
/// 名单外仍按字体文件里的许可文本判断。
enum KnownLicenses {
    static func commercialUse(for familyName: String) -> CommercialUse? {
        let name = familyName.lowercased()
        let freeCommercial = [
            "alibaba puhuiti", "阿里普惠体",
            "harmonyos", "honor sans",
            "misans", "oplus", "oppo sans", "vivo sans",
            "source han", "思源", "noto",
            "lxgw", "霞鹜", "smiley sans", "得意黑",
            "inter", "bungee"
        ]
        if freeCommercial.contains(where: { name.contains($0) }) {
            return .allowed
        }
        return nil
    }
}

enum LicenseInspector {
    /// 从字体文件的 name 表里读版权/许可。只做启发式识别，不替代法律审查。
    static func inspect(filePath: String) -> LicenseInfo {
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(URL(fileURLWithPath: filePath) as CFURL) as? [CTFontDescriptor],
              let descriptor = descriptors.first else {
            return LicenseInfo()
        }
        let font = CTFontCreateWithFontDescriptor(descriptor, 1000, nil)
        return inspect(font: font)
    }

    /// 复用已经创建好的 CTFont 读许可信息。
    static func inspect(font: CTFont) -> LicenseInfo {
        let copyright = copyName(font, kCTFontCopyrightNameKey)
        let license = copyName(font, kCTFontLicenseNameKey)
        let url = copyName(font, kCTFontLicenseURLNameKey)
        let (kind, confidence) = classify(license: license, copyright: copyright, url: url)
        return LicenseInfo(
            kind: kind,
            name: license,
            url: url,
            copyright: copyright,
            confidence: confidence
        )
    }

    private static func copyName(_ font: CTFont, _ key: CFString) -> String? {
        CTFontCopyName(font, key) as String?
    }

    /// 优先级：name 表许可文本（high）> license URL（medium）> 版权文本（medium）> 无（low）。
    private static func classify(license: String?, copyright: String?, url: String?) -> (LicenseKind, LicenseConfidence) {
        if let license, !license.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let kind = kindFromText(license) {
            return (kind, .high)
        }
        if let url, let kind = kindFromURL(url) {
            return (kind, .medium)
        }
        if let copyright, !copyright.isEmpty, let kind = kindFromText(copyright) {
            return (kind, .medium)
        }
        return (.unknown, .low)
    }

    static func kindFromText(_ text: String) -> LicenseKind? {
        let value = text.lowercased()
        if value.contains("open font license") || value.contains("ofl-1.1") || value.contains("ofl 1.1") {
            return .ofl
        }
        if value.contains("apache license") || value.contains("apache-2.0") {
            return .apache
        }
        if value.contains("mit license") {
            return .mit
        }
        if value.contains("ubuntu font") {
            return .ufl
        }
        if value.contains("cc0") || value.contains("creative commons zero") {
            return .cc0
        }
        if value.contains("all rights reserved") || value.contains("proprietary") {
            return .proprietary
        }
        if value.contains("free for personal use") || (value.contains("commercial") && value.contains("prohibit")) {
            return .proprietary
        }
        return nil
    }

    static func kindFromURL(_ url: String) -> LicenseKind? {
        let value = url.lowercased()
        if value.isEmpty { return nil }
        if value.contains("openfontlicense.org") || value.contains("scripts.sil.org") {
            return .ofl
        }
        if value.contains("apache.org/licenses") {
            return .apache
        }
        if value.contains("opensource.org/licenses/mit") || value.contains("choosealicense.com/licenses/mit") {
            return .mit
        }
        if value.contains("fonts.ubuntu.com") || value.contains("ubuntu.com/about/fonts") {
            return .ufl
        }
        if value.contains("creativecommons.org/publicdomain/zero") {
            return .cc0
        }
        return nil
    }
}
