import Foundation

/// 界面文案：跟随系统首选语言，中文（zh）用中文，其余用英文。
/// CLI / MCP 的 JSON 输出保持英文，不受这里影响。
enum L10n {
    static var isChinese: Bool {
        // --lang zh / --lang en 可覆盖系统语言（调试或手动指定）。
        if let index = CommandLine.arguments.firstIndex(of: "--lang"),
           index + 1 < CommandLine.arguments.count {
            return CommandLine.arguments[index + 1].lowercased().hasPrefix("zh")
        }
        return Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") ?? false
    }

    static func t(_ zh: String, _ en: String) -> String {
        isChinese ? zh : en
    }
}

/// 短写法，界面上直接用：Text(L("导入", "Import"))
func L(_ zh: String, _ en: String) -> String {
    L10n.t(zh, en)
}
