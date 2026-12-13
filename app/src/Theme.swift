import SwiftUI
import AppKit

enum Theme {
    // 跟随系统外观：深色 / 浅色两套色值，所有取色都是 computed，外观切换后重新求值。
    private static var isDark: Bool {
        NSApplication.shared.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    static var paper: Color {
        isDark
            ? Color(red: 28 / 255, green: 27 / 255, blue: 25 / 255)
            : Color(red: 246 / 255, green: 242 / 255, blue: 233 / 255)
    }

    static var paper2: Color {
        isDark
            ? Color(red: 36 / 255, green: 34 / 255, blue: 32 / 255)
            : Color(red: 239 / 255, green: 234 / 255, blue: 224 / 255)
    }

    static var ink: Color {
        isDark
            ? Color(red: 237 / 255, green: 232 / 255, blue: 222 / 255)
            : Color(red: 23 / 255, green: 21 / 255, blue: 18 / 255)
    }

    static var muted: Color {
        isDark
            ? Color(red: 154 / 255, green: 146 / 255, blue: 134 / 255)
            : Color(red: 138 / 255, green: 130 / 255, blue: 114 / 255)
    }

    static var hairline: Color {
        isDark
            ? Color.white.opacity(0.14)
            : Color(red: 23 / 255, green: 21 / 255, blue: 18 / 255).opacity(0.12)
    }

    static var accent: Color {
        isDark
            ? Color(red: 224 / 255, green: 106 / 255, blue: 78 / 255)
            : Color(red: 201 / 255, green: 72 / 255, blue: 44 / 255)
    }

    /// 给 AppKit 绘制（窗口背景、SpecimenLineView）用，按当前外观解析。
    static var nsPaper: NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 28 / 255, green: 27 / 255, blue: 25 / 255, alpha: 1)
                : NSColor(srgbRed: 246 / 255, green: 242 / 255, blue: 233 / 255, alpha: 1)
        }
    }

    static var nsInk: NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 237 / 255, green: 232 / 255, blue: 222 / 255, alpha: 1)
                : NSColor(srgbRed: 23 / 255, green: 21 / 255, blue: 18 / 255, alpha: 1)
        }
    }

    static var nsMuted: NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 154 / 255, green: 146 / 255, blue: 134 / 255, alpha: 1)
                : NSColor(srgbRed: 138 / 255, green: 130 / 255, blue: 114 / 255, alpha: 1)
        }
    }

    /// 全局字号倍率：小字号放大更多，大标题只小幅放大，避免压垮版面。
    static func scaled(_ size: CGFloat) -> CGFloat {
        size <= 12 ? size * 1.35 : size * 1.15
    }

    static func mono(_ size: CGFloat) -> Font {
        .system(size: scaled(size), design: .monospaced)
    }

    static func ui(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: scaled(size), weight: weight)
    }

    static func serif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: scaled(size), weight: weight, design: .serif)
    }
}

struct SpecimenSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            Capsule()
                .fill(isOn ? Theme.accent : Color.clear)
                .overlay(
                    Capsule()
                        .stroke(isOn ? Theme.accent : Theme.hairline, lineWidth: 1)
                )
                .frame(width: 30, height: 16)
                .overlay(
                    Circle()
                        .fill(isOn ? Color.white : Theme.muted.opacity(0.65))
                        .frame(width: 10, height: 10)
                        .offset(x: isOn ? 7 : -7)
                )
        }
        .buttonStyle(.plain)
    }
}
