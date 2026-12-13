import AppKit
import SwiftUI

/// 自绘菜单栏浮窗：圆角 + 指向图标的三角，颜色与内容完全一致。
final class PopoverPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// 浮窗底板：先画一个和内容同色的圆角矩形，再在顶部画三角。
final class PopoverChromeView: NSView {
    var arrowX: CGFloat = 0
    var cornerRadius: CGFloat = 12
    var arrowHeight: CGFloat = 10
    var arrowWidth: CGFloat = 18

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let body = NSRect(
            x: 0,
            y: arrowHeight,
            width: bounds.width,
            height: bounds.height - arrowHeight
        )
        let path = NSBezierPath(roundedRect: body, xRadius: cornerRadius, yRadius: cornerRadius)

        let center = min(
            max(arrowX, cornerRadius + arrowWidth / 2),
            bounds.width - cornerRadius - arrowWidth / 2
        )
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: center - arrowWidth / 2, y: arrowHeight + 1))
        arrow.line(to: NSPoint(x: center, y: 0))
        arrow.line(to: NSPoint(x: center + arrowWidth / 2, y: arrowHeight + 1))
        arrow.close()

        // 用当前外观解析 paper 色，深浅切换后重绘即可
        Theme.nsPaper.setFill()
        path.fill()
        arrow.fill()
    }
}
