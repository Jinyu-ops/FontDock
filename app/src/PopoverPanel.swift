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

/// 浮窗底部的拖拽把手：上下拖动改变内容高度。
final class PopoverResizeHandle: NSView {
    /// 每次拖动的高度增量（正数 = 变高）
    var onDragDelta: ((CGFloat) -> Void)?

    override func mouseDragged(with event: NSEvent) {
        // deltaY 向上为正：鼠标向下拖 -> 窗口变高
        onDragDelta?(event.deltaY)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeUpDown)
    }

    override func draw(_ dirtyRect: NSRect) {
        let width: CGFloat = 36
        let height: CGFloat = 4
        let rect = NSRect(
            x: (bounds.width - width) / 2,
            y: (bounds.height - height) / 2,
            width: width,
            height: height
        )
        NSColor.secondaryLabelColor.withAlphaComponent(0.35).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2).fill()
    }
}
