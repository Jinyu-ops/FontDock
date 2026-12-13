import Foundation

struct ScannedFont: Identifiable {
    let id: String
    let path: String
    let family: String
    let style: String
    let weight: Int
    let language: String
    let isSystem: Bool
    var selected: Bool
}

/// 扫描本机常见字体位置，给首次引导的「选择入库」清单用。
enum FontScanner {
    static func scan(limit: Int = 500, progress: @escaping (Int) -> Void) -> [ScannedFont] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        var roots: [(URL, Bool)] = [
            (home.appendingPathComponent("Library/Fonts", isDirectory: true), false),
            (URL(fileURLWithPath: "/Library/Fonts", isDirectory: true), false),
            (URL(fileURLWithPath: "/System/Library/Fonts", isDirectory: true), true),
            (home.appendingPathComponent("Documents", isDirectory: true), false),
            (home.appendingPathComponent("Desktop", isDirectory: true), false),
            (home.appendingPathComponent("Downloads", isDirectory: true), false)
        ]

        var files: [(URL, Bool)] = []
        for (root, isSystem) in roots {
            guard fm.fileExists(atPath: root.path) else { continue }
            files.append(contentsOf: collectFontFiles(in: root, isSystem: isSystem, depth: 0, maxDepth: 4, limit: limit))
            progress(files.count)
            if files.count >= limit { break }
        }

        var results: [ScannedFont] = []
        var seenPaths = Set<String>()
        for (url, isSystem) in files.prefix(limit) {
            let path = url.standardizedFileURL.path
            if seenPaths.contains(path) { continue }
            seenPaths.insert(path)
            guard let metadata = FontFileParser.metadata(at: path) else { continue }
            results.append(ScannedFont(
                id: path,
                path: path,
                family: metadata.family,
                style: metadata.style,
                weight: metadata.weight,
                language: metadata.primaryLanguage,
                isSystem: isSystem,
                selected: !isSystem
            ))
            if results.count % 20 == 0 {
                progress(results.count)
            }
        }
        progress(results.count)
        return results.sorted {
            $0.family.localizedCaseInsensitiveCompare($1.family) == .orderedAscending
        }
    }

    private static func collectFontFiles(
        in directory: URL,
        isSystem: Bool,
        depth: Int,
        maxDepth: Int,
        limit: Int
    ) -> [(URL, Bool)] {
        guard depth <= maxDepth else { return [] }
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var result: [(URL, Bool)] = []
        for entry in entries {
            let isDirectory = (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDirectory {
                if entry.path.contains(".app") { continue }
                result.append(contentsOf: collectFontFiles(
                    in: entry, isSystem: isSystem, depth: depth + 1, maxDepth: maxDepth, limit: limit
                ))
            } else if ["ttf", "otf", "ttc", "otc"].contains(entry.pathExtension.lowercased()) {
                result.append((entry, isSystem))
            }
            if result.count >= limit { break }
        }
        return result
    }
}
