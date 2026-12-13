import SwiftUI
import AppKit
import CoreText

struct FontPreviewView: NSViewRepresentable {
    var filePath: String
    var faceIndex: Int = 0
    var fontSize: CGFloat
    var text: String = "The quick brown fox jumps over the lazy dog\n0123456789\n字体的样子 Aa Bb Cc"

    func makeNSView(context: Context) -> FontPreviewNSView {
        let view = FontPreviewNSView()
        view.filePath = filePath
        view.faceIndex = faceIndex
        view.fontSize = fontSize
        view.text = text
        return view
    }

    func updateNSView(_ nsView: FontPreviewNSView, context: Context) {
        nsView.filePath = filePath
        nsView.faceIndex = faceIndex
        nsView.fontSize = fontSize
        nsView.text = text
        nsView.needsDisplay = true
    }
}

final class FontPreviewNSView: NSView {
    var filePath = "" { didSet { needsDisplay = true } }
    /// TTC 集合里的 face index。
    var faceIndex = 0 { didSet { needsDisplay = true } }
    var fontSize: CGFloat = 48 { didSet { needsDisplay = true } }
    var text = "" { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        context.setFillColor(NSColor.textBackgroundColor.cgColor)
        context.fill(bounds)

        guard !filePath.isEmpty,
              let descriptors = CTFontManagerCreateFontDescriptorsFromURL(URL(fileURLWithPath: filePath) as CFURL) as? [CTFontDescriptor],
              faceIndex >= 0, faceIndex < descriptors.count else {
            drawPlaceholder()
            return
        }

        let font = CTFontCreateWithFontDescriptor(descriptors[faceIndex], fontSize, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): NSColor.labelColor.cgColor
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let framesetter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
        let inset = min(24, max(8, fontSize * 0.5))
        let path = CGPath(rect: bounds.insetBy(dx: inset, dy: inset), transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), path, nil)
        CTFrameDraw(frame, context)
    }

    private func drawPlaceholder() {
        let text = "No preview"
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13),
            .foregroundColor: NSColor.secondaryLabelColor
        ]
        NSAttributedString(string: text, attributes: attributes)
            .draw(at: NSPoint(x: 24, y: bounds.height - 40))
    }
}
