import SwiftUI
import AppKit
import CoreText

/// 用字体文件本身渲染一行文字；不需要先把字体注册到系统。
struct SpecimenTextView: NSViewRepresentable {
    var filePath: String
    var faceIndex: Int = 0
    var text: String
    var fontSize: CGFloat
    var color: NSColor

    func makeNSView(context: Context) -> SpecimenLineView {
        let view = SpecimenLineView()
        view.filePath = filePath
        view.faceIndex = faceIndex
        view.text = text
        view.fontSize = fontSize
        view.color = color
        return view
    }

    func updateNSView(_ nsView: SpecimenLineView, context: Context) {
        nsView.filePath = filePath
        nsView.faceIndex = faceIndex
        nsView.text = text
        nsView.fontSize = fontSize
        nsView.color = color
        nsView.needsDisplay = true
    }
}

final class SpecimenLineView: NSView {
    var filePath = "" { didSet { needsDisplay = true } }
    /// TTC 集合里的 face index。
    var faceIndex = 0 { didSet { needsDisplay = true } }
    var text = "" { didSet { needsDisplay = true } }
    var fontSize: CGFloat = 13 { didSet { needsDisplay = true } }
    var color: NSColor = .labelColor { didSet { needsDisplay = true } }

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, !text.isEmpty else { return }

        let font: CTFont
        if let descriptor = fontDescriptor() {
            font = CTFontCreateWithFontDescriptor(descriptor, fontSize, nil)
        } else {
            font = CTFontCreateWithName("Helvetica" as CFString, fontSize, nil)
        }

        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let line = CTLineCreateWithAttributedString(attributed as CFAttributedString)

        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))

        let finalLine: CTLine
        if width > bounds.width {
            let ellipsis = CTLineCreateWithAttributedString(
                NSAttributedString(string: "…", attributes: attributes) as CFAttributedString
            )
            finalLine = CTLineCreateTruncatedLine(
                line,
                Double(bounds.width),
                .end,
                ellipsis
            ) ?? line
        } else {
            finalLine = line
        }

        let top = max(0, (bounds.height - (ascent + descent)) / 2)
        context.textPosition = CGPoint(x: 0, y: bounds.height - top - ascent)
        CTLineDraw(finalLine, context)
    }

    private func fontDescriptor() -> CTFontDescriptor? {
        guard !filePath.isEmpty else { return nil }
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(
            URL(fileURLWithPath: filePath) as CFURL
        ) as? [CTFontDescriptor] else {
            return nil
        }
        guard faceIndex >= 0, faceIndex < descriptors.count else { return descriptors.first }
        return descriptors[faceIndex]
    }
}
