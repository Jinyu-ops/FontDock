import Foundation

/// 基于用户标签、语言、许可的启发式推荐。不是模型判断，输出里必须标明 heuristic。
struct FontRecommendation {
    let family: FontFamily
    let score: Double
    let reasons: [String]
}

private func recommendationLicenseLabel(_ file: FontFile?) -> String {
    guard let file else { return "Unknown" }
    return LicenseKind(rawValue: file.licenseKind ?? "")?.label ?? "Unknown"
}

enum FontRecommender {
    /// 意图 → 可接受的标签词（用户打标签时常用的写法）。
    static func intentTags(_ intent: String) -> [String] {
        switch intent.lowercased() {
        case "display":
            return ["标题", "展示", "display", "海报", "大字", "主视觉"]
        case "body":
            return ["正文", "body", "阅读", "长文", "段落"]
        case "code":
            return ["代码", "code", "等宽", "mono", "编程"]
        case "cjk":
            return ["中文", "cjk", "汉字", "简体", "繁体"]
        case "ui":
            return ["ui", "界面", "按钮", "app", "系统"]
        default:
            return [intent]
        }
    }

    static func recommend(
        families: [FontFamily],
        intents: [String],
        text: String?,
        licenseFilter: String?
    ) -> [FontRecommendation] {
        let cleanedIntents = intents
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty }

        let textScalars = text.map { Array($0.unicodeScalars) } ?? []
        let needsCJK = textScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        let needsLatin = textScalars.contains { (0x0041...0x024F).contains($0.value) }

        var scored: [FontRecommendation] = []
        for family in families {
            let file = family.representativeFile
            let license = recommendationLicenseLabel(file)
            if let licenseFilter, !licenseFilter.isEmpty,
               license.caseInsensitiveCompare(licenseFilter) != .orderedSame {
                continue
            }

            var score = 0.0
            var reasons: [String] = []
            let tags = Set(family.tagList.map { $0.lowercased() })

            for intent in cleanedIntents {
                if let hit = intentTags(intent).first(where: { tags.contains($0.lowercased()) }) {
                    score += 2
                    reasons.append("tag:\(hit)")
                }
            }

            if needsCJK {
                if family.primaryLanguage == "zh" || family.primaryLanguage == "mixed" {
                    score += 1.5
                    reasons.append("language:\(family.primaryLanguage)")
                } else if family.primaryLanguage == "latin" {
                    score -= 1
                    reasons.append("language:no-cjk")
                }
            } else if needsLatin {
                if family.primaryLanguage == "latin" || family.primaryLanguage == "mixed" {
                    score += 0.5
                    reasons.append("language:\(family.primaryLanguage)")
                }
            }

            if ["ofl", "apache", "mit", "cc0"].contains(file?.licenseKind ?? "") {
                score += 0.5
                reasons.append("license:\(license)")
            }
            if family.active {
                score += 0.25
                reasons.append("active")
            }

            scored.append(FontRecommendation(family: family, score: score, reasons: reasons))
        }

        return scored
            .filter { $0.score > 0 }
            .sorted {
                if $0.score == $1.score {
                    return $0.family.name.localizedCaseInsensitiveCompare($1.family.name) == .orderedAscending
                }
                return $0.score > $1.score
            }
    }

    static func json(_ recommendations: [FontRecommendation], limit: Int) -> [[String: Any]] {
        recommendations.prefix(max(0, limit)).map { item in
            let family = item.family
            let file = family.representativeFile
            return [
                "family": family.name,
                "score": item.score,
                "reasons": item.reasons,
                "language": family.primaryLanguage,
                "category": file?.category ?? "other",
                "license": recommendationLicenseLabel(file),
                "licenseConfidence": file?.licenseConfidence ?? "low",
                "tags": family.tagList,
                "usageHint": family.usageHint ?? "",
                "active": family.active,
                "path": file?.path ?? ""
            ]
        }
    }
}
