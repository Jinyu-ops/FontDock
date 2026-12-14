import SwiftUI

/// 导入结果卡：导入完必须给结论，不能让人自己回列表里找。
/// 只展开「需要人看一眼」的字体；没问题的合并成一句，不占地方。
struct ImportReportView: View {
    let summary: ImportSummary
    let onTryText: () -> Void
    let onClose: () -> Void

    private var okCount: Int {
        max(0, summary.imported - summary.issues.count - summary.failures.count)
    }

    private var problemCount: Int {
        summary.issues.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("导入完成", "Import complete"))
                .font(Theme.serif(26))
                .foregroundStyle(Theme.ink)

            Text(subtitle)
                .font(Theme.ui(12))
                .foregroundStyle(Theme.muted)
                .padding(.top, 6)

            HStack(alignment: .bottom, spacing: 36) {
                stat(String(okCount), label: L("可用", "Ready"), color: Color.green.opacity(0.8))
                if problemCount > 0 {
                    stat(String(problemCount), label: L("需注意", "Check"), color: Color.red.opacity(0.85))
                }
                if !summary.failures.isEmpty {
                    stat(String(summary.failures.count), label: L("失败", "Failed"), color: Color.red.opacity(0.85))
                }
            }
            .padding(.top, 22)

            if okCount > 0 {
                Text(L("检测通过的已自动激活。", "Fonts that passed are activated by default."))
                    .font(Theme.ui(10))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 8)
            }

            if !summary.issues.isEmpty {
                Rectangle().fill(Theme.hairline).frame(height: 1).padding(.top, 20)
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(summary.issues.prefix(5)), id: \.family) { issue in
                        issueRow(issue)
                    }
                }
                .padding(.top, 18)
            }

            if !summary.failures.isEmpty {
                Text(L("另有 \(summary.failures.count) 个文件没导入成功。", "\(summary.failures.count) file(s) could not be imported."))
                    .font(Theme.ui(11))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 14)
            }

            if okCount > 0 && summary.issues.isEmpty && summary.failures.isEmpty {
                Text(L("都可用，已经放进字体库并激活。", "All ready, added to the library and activated."))
                    .font(Theme.ui(12))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 16)
            }

            HStack(spacing: 10) {
                Button(L("试试我要用的字", "Try the text I need")) {
                    onTryText()
                }
                .buttonStyle(.borderedProminent)
                Button(L("知道了", "OK")) {
                    onClose()
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 26)
        }
        .padding(28)
        .frame(width: 520, alignment: .leading)
        .fixedSize(horizontal: true, vertical: true)
        .background(Theme.paper)
    }

    private var subtitle: String {
        let total = summary.imported
        if problemCount == 0 && summary.failures.isEmpty {
            return L("\(total) 个字体，都可用。", "\(total) font(s), all ready.")
        }
        return L(
            "\(total) 个字体，\(okCount) 个可用，\(problemCount + summary.failures.count) 个需要注意。",
            "\(total) font(s): \(okCount) ready, \(problemCount + summary.failures.count) need a look."
        )
    }

    private func stat(_ value: String, label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Theme.serif(34))
                .foregroundStyle(color)
            Text(label)
                .font(Theme.ui(10))
                .foregroundStyle(Theme.muted)
        }
    }

    private func issueRow(_ issue: ImportIssue) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(issue.family)
                .font(Theme.ui(13, weight: .semibold))
                .foregroundStyle(Theme.ink)
            if !issue.missingSample.isEmpty {
                let sample = issue.missingSample.joined(separator: "、")
                let total = max(issue.missingTotal, issue.missingSample.count)
                let suffix = total > issue.missingSample.count ? "…" : ""
                Text(L("缺 \(total) 字：\(sample)\(suffix)", "Missing \(total): \(sample)\(suffix)"))
                    .font(Theme.ui(11.5))
                    .foregroundStyle(Color.red.opacity(0.85))
            }
            Text(issue.summary)
                .font(Theme.ui(11.5))
                .foregroundStyle(Color.red.opacity(0.85))
            Text(issue.license)
                .font(Theme.mono(9.5))
                .foregroundStyle(Theme.muted)
        }
    }
}
