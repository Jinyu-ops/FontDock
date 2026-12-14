import Foundation
import Darwin

/// AI 侧统一门禁：权限、App 是否运行、字体是否激活。
/// 三条全过，AI 才能真的使用一个字体。
///
/// 为什么需要单独一层：`.session` 注册只在进程内有效，CLI / MCP 每个都是新进程，
/// UI 里的开关传不过来；所以这里把 `library.json` 里的 `active` 当作「授权意图」，
/// 由每个调用方自己检查。删掉这层，激活开关对 AI 就是摆设。
enum AIGate {
    /// App 是否在运行：看单实例锁是否被占。
    /// 不用 NSRunningApplication——CLI 自己也在 com.jinyu.fontdock 下，会把「自己」当成 App。
    static func appIsRunning(dataRoot: URL) -> Bool {
        let path = dataRoot.appendingPathComponent("instance.lock").path
        let fd = open(path, O_RDWR)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        if flock(fd, LOCK_EX | LOCK_NB) == 0 {
            _ = flock(fd, LOCK_UN)
            return false
        }
        return true
    }

    static func readBlocked(_ settings: Settings) -> String? {
        settings.allowAIRead
            ? nil
            : "AI 读取权限已关闭：打开 FontDock → 接入 AI → 打开「读取字体库」再调用。"
    }

    static func renderBlocked(_ settings: Settings) -> String? {
        settings.allowAIRender
            ? nil
            : "AI 渲染权限已关闭：打开 FontDock → 接入 AI → 打开「渲染文字」再调用。"
    }

    static func importBlocked(_ settings: Settings) -> String? {
        settings.allowAIImport
            ? nil
            : "AI 写库权限已关闭：打开 FontDock → 接入 AI → 打开「导入与修改字体库」再调用。"
    }

    static func activateBlocked(_ settings: Settings) -> String? {
        settings.allowAIActivate
            ? nil
            : "AI 激活权限已关闭：打开 FontDock → 接入 AI → 打开「激活字体」再调用。"
    }

    static func appBlocked(_ store: FontStore) -> String? {
        appIsRunning(dataRoot: store.dataRoot)
            ? nil
            : "FontDock 没在运行：字体激活只在 App 运行期间有效，先打开 FontDock 再调用。"
    }

    static func inactive(_ family: FontFamily) -> String? {
        family.active
            ? nil
            : "字体「\(family.name)」未激活：在 FontDock 里打开它的开关后重试。"
    }
}
