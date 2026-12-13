import Foundation
import CoreFoundation

/// 界面文案：跟随系统首选语言，支持 --lang 覆盖。
/// CLI / MCP 的 JSON 输出保持英文，不受这里影响。
enum L10n {
    static let supported = ["zh-Hans", "zh-Hant", "en", "ja", "ko", "de", "fr", "es", "pt", "ru", "it"]

    /// 设置里手选的语言；优先级高于 --lang 和系统。
    static var overrideLanguage: String?

    static var current: String {
        if let overrideLanguage, supported.contains(overrideLanguage) {
            return overrideLanguage
        }
        if let index = CommandLine.arguments.firstIndex(of: "--lang"),
           index + 1 < CommandLine.arguments.count {
            let code = CommandLine.arguments[index + 1].lowercased()
            for language in supported where code.hasPrefix(language.lowercased()) {
                return language
            }
            if code.hasPrefix("zh") {
                return code.contains("hant") || code.contains("tw") || code.contains("hk") ? "zh-Hant" : "zh-Hans"
            }
        }
        let preferred = (Locale.preferredLanguages.first ?? "en").lowercased()
        if preferred.hasPrefix("zh") {
            return preferred.contains("hant") || preferred.contains("tw") || preferred.contains("hk")
                ? "zh-Hant" : "zh-Hans"
        }
        for language in supported where language != "zh-Hans" && language != "zh-Hant" {
            if preferred.hasPrefix(language) { return language }
        }
        return "en"
    }

    static func t(_ zh: String, _ en: String) -> String {
        switch current {
        case "zh-Hans":
            return zh
        case "zh-Hant":
            return traditional(zh)
        case "en":
            return en
        default:
            return Localizations.translate(zh, to: current) ?? zh
        }
    }

    /// 简体 -> 繁体（系统 CFStringTransform，无需外部数据）。
    static func traditional(_ text: String) -> String {
        let mutable = NSMutableString(string: text) as CFMutableString
        CFStringTransform(mutable, nil, "Hans-Hant" as CFString, false)
        return mutable as String
    }
}

/// 短写法，界面上直接用：Text(L("导入", "Import"))
func L(_ zh: String, _ en: String) -> String {
    L10n.t(zh, en)
}
