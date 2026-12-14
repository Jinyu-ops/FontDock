import Foundation
import AppKit
import CryptoKit
import ImageIO
import CoreText

/// 行预览位图缓存：内存 + 磁盘。
///
/// 磁盘放在字体库根目录的 `.fontdock-cache/rows/`（用户指定）；
/// 库目录不可写时回退到 `~/Library/Caches/FontDock/rows/`。
/// 缓存 key 含字体路径、face、文件修改时间、文字、字号、颜色、行尺寸——
/// 任何一项变了就换 key，换字体文件不会显示旧图。
final class ThumbnailCache {
    static let shared = ThumbnailCache()

    private let memory = NSCache<NSString, CGImage>()
    private var rowsDirectory: URL?
    private let lock = NSLock()
    /// path -> 字体文件 mtime；避免每次 draw 都 stat（字体库在 U 盘 ExFAT 上时尤其慢）。
    private var mtimeByPath: [String: TimeInterval] = [:]
    /// "path#face#size" -> CTFont；避免每帧重建字体描述符。
    private var fontCache: [String: CTFont] = [:]

    private init() {
        memory.countLimit = 500
        memory.totalCostLimit = 64 * 1024 * 1024
    }

    /// 绑定当前字体库；App 启动、换库时调用。
    func configure(libraryRoot: URL) {
        invalidateMetadata()
        let preferred = libraryRoot.appendingPathComponent(".fontdock-cache/rows", isDirectory: true)
        if (try? FileManager.default.createDirectory(at: preferred, withIntermediateDirectories: true)) != nil {
            rowsDirectory = preferred
            return
        }
        let fallback = FileManager.default
            .urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FontDock/rows", isDirectory: true)
        try? FileManager.default.createDirectory(at: fallback, withIntermediateDirectories: true)
        rowsDirectory = fallback
    }

    var directory: URL? { rowsDirectory }

    func key(
        path: String,
        faceIndex: Int,
        text: String,
        fontSize: CGFloat,
        color: NSColor,
        width: CGFloat,
        height: CGFloat
    ) -> String {
        let srgb = color.usingColorSpace(.sRGB)
        let colorPart = srgb.map {
            String(format: "%.3f,%.3f,%.3f,%.3f",
                   $0.redComponent, $0.greenComponent, $0.blueComponent, $0.alphaComponent)
        } ?? "?"
        // 字体文件被替换时（mtime 变），旧缓存自动失效。
        let mtime = modificationTime(for: path)
        let seed = "\(path)#\(faceIndex)|\(Int(mtime))|\(text)|\(Int(fontSize))|\(colorPart)|\(Int(width))x\(Int(height))"
        let hash = SHA256.hash(data: Data(seed.utf8)).map { String(format: "%02x", $0) }.joined()
        return String(hash.prefix(32))
    }

    private func modificationTime(for path: String) -> TimeInterval {
        lock.lock()
        if let cached = mtimeByPath[path] {
            lock.unlock()
            return cached
        }
        lock.unlock()
        let value = (try? FileManager.default
            .attributesOfItem(atPath: path)[.modificationDate] as? Date)?
            .timeIntervalSince1970 ?? 0
        lock.lock()
        mtimeByPath[path] = value
        lock.unlock()
        return value
    }

    /// 字体扫描/导入后调用：清掉 mtime 与字体缓存，避免替换字体文件后继续用旧 key / 旧字形。
    func invalidateMetadata() {
        lock.lock()
        mtimeByPath.removeAll()
        fontCache.removeAll()
        lock.unlock()
        memory.removeAllObjects()
    }

    /// 取注册行预览用的 CTFont；按 path/face/字号缓存。
    func font(path: String, faceIndex: Int, fontSize: CGFloat) -> CTFont? {
        guard !path.isEmpty else { return nil }
        let sizeKey = Int((fontSize * 100).rounded())
        let key = "\(path)#\(faceIndex)#\(sizeKey)"
        lock.lock()
        if let cached = fontCache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(
            URL(fileURLWithPath: path) as CFURL
        ) as? [CTFontDescriptor], !descriptors.isEmpty else { return nil }
        let index = faceIndex >= 0 && faceIndex < descriptors.count ? faceIndex : 0
        let font = CTFontCreateWithFontDescriptor(descriptors[index], fontSize, nil)
        lock.lock()
        fontCache[key] = font
        lock.unlock()
        return font
    }

    func image(for key: String) -> CGImage? {
        if let cached = memory.object(forKey: key as NSString) { return cached }
        guard let directory = rowsDirectory else { return nil }
        let url = directory.appendingPathComponent(key + ".png")
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        memory.setObject(image, forKey: key as NSString, cost: image.width * image.height * 4)
        return image
    }

    func store(_ image: CGImage, for key: String) {
        memory.setObject(image, forKey: key as NSString, cost: image.width * image.height * 4)
        guard let directory = rowsDirectory else { return }
        let url = directory.appendingPathComponent(key + ".png")
        // 编码、写盘放后台：滚动时不能卡在 PNG 压缩上。
        DispatchQueue.global(qos: .utility).async {
            guard let destination = CGImageDestinationCreateWithURL(
                url as CFURL, "public.png" as CFString, 1, nil
            ) else { return }
            CGImageDestinationAddImage(destination, image, nil)
            CGImageDestinationFinalize(destination)
        }
    }

    /// 磁盘缓存总字节数（同步遍历，设置页用）。
    func diskSize() -> Int64 {
        guard let directory = rowsDirectory,
              let enumerator = FileManager.default.enumerator(
                at: directory, includingPropertiesForKeys: [.fileSizeKey]
              ) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    /// 清空磁盘与内存缓存。
    func clear() {
        memory.removeAllObjects()
        lock.lock()
        mtimeByPath.removeAll()
        fontCache.removeAll()
        lock.unlock()
        guard let directory = rowsDirectory,
              let items = try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: nil
              ) else { return }
        for item in items { try? FileManager.default.removeItem(at: item) }
    }
}
