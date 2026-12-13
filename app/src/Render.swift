import Foundation
import CoreText
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct RenderResult {
    let path: String
    let width: Int
    let height: Int
    let format: String
    let family: String
    let weight: Int
    let style: String
    let variable: Bool
    let missingGlyphs: [String]
    /// 目标字体没有、渲染时由系统 fallback 补上的字符。
    let fallbackGlyphs: [String]
}

enum RenderError: LocalizedError {
    case emptyText
    case unreadableFont(String)
    case invalidColor(String)
    case invalidFormat(String)
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .emptyText:
            return "text is empty"
        case .unreadableFont(let path):
            return "cannot read font: \(path)"
        case .invalidColor(let value):
            return "invalid color: \(value)"
        case .invalidFormat(let format):
            return "unsupported format: \(format) (use png or pdf)"
        case .writeFailed(let message):
            return "write failed: \(message)"
        }
    }
}

enum TextRenderer {
    static func render(
        file: FontFile,
        text: String,
        fontSize: CGFloat,
        weight: Int?,
        scale: CGFloat,
        padding: CGFloat,
        colorHex: String,
        backgroundHex: String,
        format: String,
        output: URL
    ) throws -> RenderResult {
        guard !text.isEmpty else { throw RenderError.emptyText }
        guard let color = parseColor(colorHex) else { throw RenderError.invalidColor(colorHex) }
        let background = parseColor(backgroundHex)

        let effectiveWeight = file.isVariable == true
            ? (weight ?? file.weight ?? 400)
            : (file.weight ?? 400)
        let font = try makeFont(
            file: file,
            weight: file.isVariable == true ? weight : nil,
            size: fontSize
        )

        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let framesetter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)

        var fitRange = CFRange()
        let suggested = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter,
            CFRange(location: 0, length: 0),
            nil,
            CGSize(width: 10_000, height: 10_000),
            &fitRange
        )
        let width = max(1, ceil(suggested.width)) + padding * 2
        let height = max(1, ceil(suggested.height)) + padding * 2
        let rect = CGRect(x: 0, y: 0, width: width, height: height)

        try FileManager.default.createDirectory(
            at: output.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let normalizedFormat = format.lowercased()
        switch normalizedFormat {
        case "png":
            try drawPNG(
                framesetter: framesetter,
                rect: rect,
                padding: padding,
                scale: scale,
                background: background,
                output: output
            )
        case "pdf":
            try drawPDF(
                framesetter: framesetter,
                rect: rect,
                padding: padding,
                background: background,
                output: output
            )
        default:
            throw RenderError.invalidFormat(format)
        }

        return RenderResult(
            path: output.path,
            width: Int(width),
            height: Int(height),
            format: normalizedFormat,
            family: file.family,
            weight: effectiveWeight,
            style: file.style,
            variable: file.isVariable == true,
            missingGlyphs: missingGlyphs(in: text, font: font),
            fallbackGlyphs: fallbackGlyphs(in: text, font: font)
        )
    }

    static func makeFont(file: FontFile, weight: Int?, size: CGFloat) throws -> CTFont {
        let url = URL(fileURLWithPath: file.path)
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              descriptors.count > (file.faceIndex ?? 0) else {
            throw RenderError.unreadableFont(file.path)
        }
        var descriptor = descriptors[file.faceIndex ?? 0]

        if let weight, file.isVariable == true {
            let variation: [NSNumber: NSNumber] = [
                NSNumber(value: 0x77676874): NSNumber(value: weight)
            ]
            let attributes: [CFString: Any] = [
                kCTFontVariationAttribute: variation
            ]
            descriptor = CTFontDescriptorCreateCopyWithAttributes(descriptor, attributes as CFDictionary)
        }

        return CTFontCreateWithFontDescriptor(descriptor, size, nil)
    }

    private static func drawPNG(
        framesetter: CTFramesetter,
        rect: CGRect,
        padding: CGFloat,
        scale: CGFloat,
        background: CGColor?,
        output: URL
    ) throws {
        let pixelWidth = Int(ceil(rect.width * scale))
        let pixelHeight = Int(ceil(rect.height * scale))
        guard let context = CGContext(
            data: nil,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw RenderError.writeFailed("cannot create bitmap context")
        }

        context.scaleBy(x: scale, y: scale)
        if let background {
            context.setFillColor(background)
            context.fill(rect)
        }
        drawFrame(framesetter, rect: rect, padding: padding, context: context)

        guard let image = context.makeImage() else {
            throw RenderError.writeFailed("cannot create image")
        }
        guard let destination = CGImageDestinationCreateWithURL(
            output as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw RenderError.writeFailed("cannot create PNG destination")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw RenderError.writeFailed("cannot finalize PNG")
        }
    }

    private static func drawPDF(
        framesetter: CTFramesetter,
        rect: CGRect,
        padding: CGFloat,
        background: CGColor?,
        output: URL
    ) throws {
        var mediaBox = rect
        guard let consumer = CGDataConsumer(url: output as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw RenderError.writeFailed("cannot create PDF context")
        }

        context.beginPDFPage(nil)
        if let background {
            context.setFillColor(background)
            context.fill(rect)
        }
        drawFrame(framesetter, rect: rect, padding: padding, context: context)
        context.endPDFPage()
        context.closePDF()
    }

    private static func drawFrame(
        _ framesetter: CTFramesetter,
        rect: CGRect,
        padding: CGFloat,
        context: CGContext
    ) {
        let pathRect = rect.insetBy(dx: padding, dy: padding)
        let path = CGPath(rect: pathRect, transform: nil)
        let frame = CTFramesetterCreateFrame(
            framesetter,
            CFRange(location: 0, length: 0),
            path,
            nil
        )
        CTFrameDraw(frame, context)
    }

    /// 实际渲染时被系统替代字体接管的字符（与 missingGlyphs 同源，但按渲染行为判定）。
    static func fallbackGlyphs(in text: String, font: CTFont) -> [String] {
        let cfText = text as CFString
        let baseName = CTFontCopyPostScriptName(font) as String
        var seen = Set<String>()
        var result: [String] = []
        var index = text.startIndex
        var visited = 0
        while index < text.endIndex && visited < 2_000 {
            visited += 1
            let next = text.index(after: index)
            let scalar = text[index].unicodeScalars.first?.value ?? 0
            if scalar == 10 || scalar == 13 || scalar == 9 || scalar == 32 {
                index = next
                continue
            }
            let nsRange = NSRange(index..<next, in: text)
            let used = CTFontCreateForString(font, cfText, CFRange(location: nsRange.location, length: nsRange.length))
            let usedName = CTFontCopyPostScriptName(used) as String
            if usedName != baseName {
                let char = String(text[index])
                if seen.insert(char).inserted {
                    result.append(char)
                    if result.count >= 100 { break }
                }
            }
            index = next
        }
        return result
    }

    /// cmap 声称有映射、但实际 glyph id 为 0 的字符（"有映射无字形"）。
    static func missingByGlyphID(in text: String, font: CTFont) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for scalar in text.unicodeScalars {
            if scalar.value == 10 || scalar.value == 13 || scalar.value == 9 || scalar.value == 32 { continue }
            let units = Array(String(scalar).utf16)
            var glyphs = [CGGlyph](repeating: 0, count: units.count)
            let ok = CTFontGetGlyphsForCharacters(font, units, &glyphs, units.count)
            if !ok || glyphs[0] == 0 {
                let char = String(scalar)
                if seen.insert(char).inserted {
                    result.append(char)
                    if result.count >= 100 { break }
                }
            }
        }
        return result
    }

    static func missingGlyphs(in text: String, font: CTFont) -> [String] {
        let charset = CTFontCopyCharacterSet(font)
        var seen = Set<String>()
        var missing: [String] = []

        for scalar in text.unicodeScalars {
            if scalar.value == 10 || scalar.value == 13 || scalar.value == 9 { continue }
            if CFCharacterSetIsLongCharacterMember(charset, scalar.value) { continue }
            let value = String(scalar)
            if seen.insert(value).inserted {
                missing.append(value)
                if missing.count >= 100 { break }
            }
        }
        return missing
    }

    private static func parseColor(_ value: String) -> CGColor? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty || trimmed == "transparent" || trimmed == "none" {
            return nil
        }
        var hex = trimmed
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.count == 6, let number = UInt32(hex, radix: 16) else { return nil }
        let red = CGFloat((number >> 16) & 0xFF) / 255
        let green = CGFloat((number >> 8) & 0xFF) / 255
        let blue = CGFloat(number & 0xFF) / 255
        return CGColor(
            colorSpace: CGColorSpaceCreateDeviceRGB(),
            components: [red, green, blue, 1]
        )
    }
}
