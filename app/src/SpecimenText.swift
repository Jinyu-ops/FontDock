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
        // 只在值真正变化时改 AppKit 状态；每轮无条件赋值会诱发 SwiftUI 更新重入。
        if nsView.filePath != filePath { nsView.filePath = filePath }
        if nsView.faceIndex != faceIndex { nsView.faceIndex = faceIndex }
        if nsView.text != text { nsView.text = text }
        if nsView.fontSize != fontSize { nsView.fontSize = fontSize }
        if nsView.color != color { nsView.color = color }
    }
}

final class SpecimenLineView: NSView {
    var filePath = "" { didSet { if oldValue != filePath { cachedKey = nil; needsDisplay = true } } }
    /// TTC 集合里的 face index。
    var faceIndex = 0 { didSet { if oldValue != faceIndex { cachedKey = nil; needsDisplay = true } } }
    var text = "" { didSet { if oldValue != text { cachedKey = nil; needsDisplay = true } } }
    var fontSize: CGFloat = 13 { didSet { if oldValue != fontSize { cachedKey = nil; needsDisplay = true } } }
    var color: NSColor = .labelColor { didSet { if oldValue != color { cachedKey = nil; needsDisplay = true } } }
    private var cachedKey: String?
    private var cachedKeySize: CGSize = .zero

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard !text.isEmpty, bounds.width > 1, bounds.height > 1,
              let context = NSGraphicsContext.current?.cgContext else { return }

        let key: String
        if let cachedKey, cachedKeySize == bounds.size {
            key = cachedKey
        } else {
            let computed = ThumbnailCache.shared.key(
                path: filePath,
                faceIndex: faceIndex,
                text: text,
                fontSize: fontSize,
                color: color,
                width: bounds.width,
                height: bounds.height
            )
            cachedKey = computed
            cachedKeySize = bounds.size
            key = computed
        }
        if let cached = ThumbnailCache.shared.image(for: key) {
            context.draw(cached, in: bounds)
            return
        }

        // 首次绘制：离屏画一次并缓存；之后滚动直接贴图，不再栅格化。
        let scale = window?.backingScaleFactor ?? 2
        let pixelWidth = Int(bounds.width * scale)
        let pixelHeight = Int(bounds.height * scale)
        if pixelWidth > 0, pixelHeight > 0,
           let offscreen = CGContext(
               data: nil, width: pixelWidth, height: pixelHeight,
               bitsPerComponent: 8, bytesPerRow: 0,
               space: CGColorSpaceCreateDeviceRGB(),
               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
           ) {
            offscreen.scaleBy(x: scale, y: scale)
            drawLine(in: offscreen)
            if let image = offscreen.makeImage() {
                ThumbnailCache.shared.store(image, for: key)
                context.draw(image, in: bounds)
                return
            }
        }
        drawLine(in: context)
    }

    private func drawLine(in context: CGContext) {

        let font = ThumbnailCache.shared.font(path: filePath, faceIndex: faceIndex, fontSize: fontSize)
            ?? CTFontCreateWithName("Helvetica" as CFString, fontSize, nil)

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
}
