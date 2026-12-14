import SwiftUI
import AppKit

enum Theme {
    // 跟随系统外观：用动态 NSColor，SwiftUI 的 Color(nsColor:) 会随外观自动解析，
    // 不需要再用 .id(colorScheme) 把整棵视图树销毁重建（那样会丢筛选/选中状态，也放大重绘开销）。
    private static func dynamic(_ light: NSColor, _ dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }
    }

    static let nsPaper = dynamic(
        NSColor(srgbRed: 247 / 255, green: 244 / 255, blue: 237 / 255, alpha: 1),
        NSColor(srgbRed: 12 / 255, green: 14 / 255, blue: 17 / 255, alpha: 1)
    )
    static let nsPaper2 = dynamic(
        NSColor(srgbRed: 239 / 255, green: 236 / 255, blue: 228 / 255, alpha: 1),
        NSColor(srgbRed: 18 / 255, green: 21 / 255, blue: 26 / 255, alpha: 1)
    )
    static let nsPanel = dynamic(
        NSColor(srgbRed: 251 / 255, green: 249 / 255, blue: 244 / 255, alpha: 1),
        NSColor(srgbRed: 15 / 255, green: 18 / 255, blue: 22 / 255, alpha: 1)
    )
    static let nsInk = dynamic(
        NSColor(srgbRed: 23 / 255, green: 21 / 255, blue: 18 / 255, alpha: 1),
        NSColor(srgbRed: 242 / 255, green: 237 / 255, blue: 227 / 255, alpha: 1)
    )
    static let nsMuted = dynamic(
        NSColor(srgbRed: 119 / 255, green: 112 / 255, blue: 102 / 255, alpha: 1),
        NSColor(srgbRed: 140 / 255, green: 139 / 255, blue: 134 / 255, alpha: 1)
    )
    static let nsHairline = dynamic(
        NSColor(srgbRed: 23 / 255, green: 21 / 255, blue: 18 / 255, alpha: 0.09),
        NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.085)
    )
    static let nsAccent = dynamic(
        NSColor(srgbRed: 201 / 255, green: 72 / 255, blue: 44 / 255, alpha: 1),
        NSColor(srgbRed: 255 / 255, green: 107 / 255, blue: 67 / 255, alpha: 1)
    )
    static let nsAccent2 = dynamic(
        NSColor(srgbRed: 217 / 255, green: 129 / 255, blue: 85 / 255, alpha: 1),
        NSColor(srgbRed: 255 / 255, green: 176 / 255, blue: 120 / 255, alpha: 1)
    )
    static let nsGood = dynamic(
        NSColor(srgbRed: 31 / 255, green: 138 / 255, blue: 85 / 255, alpha: 1),
        NSColor(srgbRed: 143 / 255, green: 227 / 255, blue: 176 / 255, alpha: 1)
    )
    static let nsWarn = dynamic(
        NSColor(srgbRed: 154 / 255, green: 106 / 255, blue: 18 / 255, alpha: 1),
        NSColor(srgbRed: 240 / 255, green: 198 / 255, blue: 116 / 255, alpha: 1)
    )

    static var paper: Color { Color(nsColor: nsPaper) }
    static var paper2: Color { Color(nsColor: nsPaper2) }
    static var panel: Color { Color(nsColor: nsPanel) }
    static var ink: Color { Color(nsColor: nsInk) }
    static var muted: Color { Color(nsColor: nsMuted) }
    static var hairline: Color { Color(nsColor: nsHairline) }
    static var accent: Color { Color(nsColor: nsAccent) }
    static var accent2: Color { Color(nsColor: nsAccent2) }
    static var good: Color { Color(nsColor: nsGood) }
    static var warn: Color { Color(nsColor: nsWarn) }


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

/// 页面内容卡片：浅玻璃底 + 细描边，用来承载设置 / AI 接入的分组内容。
struct FeatureCard<Content: View>: View {
    let padding: CGFloat
    private let content: () -> Content

    init(padding: CGFloat = 18, @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 16).fill(Theme.ink.opacity(0.028))
                    RoundedRectangle(cornerRadius: 16).fill(
                        LinearGradient(
                            colors: [Theme.ink.opacity(0.035), Color.clear],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
            )
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.hairline, lineWidth: 1))
    }
}

struct SpecimenSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            Capsule()
                .fill(isOn ? AnyShapeStyle(LinearGradient(
                    colors: [Theme.accent, Theme.accent2],
                    startPoint: .top,
                    endPoint: .bottom
                )) : AnyShapeStyle(Color.clear))
                .overlay(
                    Capsule()
                        .stroke(isOn ? Color.white.opacity(0.16) : Theme.hairline, lineWidth: 1)
                )
                .frame(width: 36, height: 20)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle()
                        .fill(isOn ? Color(red: 1, green: 0.97, blue: 0.93) : Theme.muted.opacity(0.65))
                        .frame(width: 14, height: 14)
                        .padding(3)
                }
                .shadow(color: isOn ? Theme.accent.opacity(0.35) : .clear, radius: 8)
                // 外扩点击热区，视觉开关本体不变。
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
