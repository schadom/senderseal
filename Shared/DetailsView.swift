import SwiftUI
import SenderSealCore

/// The panel shown when the user clicks "Details" on the banner. Also used as live preview in the app.
struct DetailsView: View {
    let report: AuthReport?

    var body: some View {
        if let report {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: report.verdict.symbol)
                        .font(.title2)
                        .foregroundStyle(report.verdict.color)
                    Text(report.headline)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 6) {
                    if let spf = report.spf {
                        row("SPF", status: spf.status, detail: [
                            spf.domain.map { "smtp.mailfrom=\($0)" },
                            spf.status == .pass ? (spf.aligned ? "aligned" : "not aligned") : nil,
                        ])
                    } else {
                        missing("SPF")
                    }

                    if report.dkim.isEmpty {
                        missing("DKIM")
                    }
                    ForEach(Array(report.dkim.enumerated()), id: \.offset) { index, dkim in
                        row(index == 0 ? "DKIM" : "", status: dkim.status, detail: [
                            dkim.domain.map { "d=\($0)" },
                            dkim.selector.map { "s=\($0)" },
                            dkim.status == .pass ? (dkim.aligned ? "aligned" : "not aligned") : nil,
                        ])
                    }

                    if let dmarc = report.dmarc {
                        row("DMARC", status: dmarc.status, detail: [
                            dmarc.policy.map { "p=\($0)" },
                            dmarc.headerFrom.map { "header.from=\($0)" },
                        ])
                    } else {
                        missing("DMARC")
                    }

                    if let arc = report.arc {
                        GridRow {
                            label("ARC")
                            Text(arc).foregroundStyle(.secondary)
                        }
                    }

                    Divider().gridCellColumns(2)

                    GridRow {
                        label("Checked by")
                        HStack(spacing: 4) {
                            Text(report.authservID ?? "–")
                            if report.authservID != nil {
                                Text(report.fromTrustedServer ? "(trusted)" : "(not configured as trusted)")
                                    .foregroundStyle(report.fromTrustedServer ? Color.secondary : Color.orange)
                            }
                        }
                    }
                }
                .font(.callout)
            }
            .padding(16)
            .frame(minWidth: 380, alignment: .leading)
        } else {
            Text("No details available.")
                .foregroundStyle(.secondary)
                .padding(16)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
    }

    private func row(_ name: String, status: CheckStatus, detail: [String?]) -> some View {
        GridRow {
            label(name)
            HStack(spacing: 6) {
                Text(status.rawValue)
                    .fontWeight(.medium)
                    .foregroundStyle(status.color)
                Text(detail.compactMap { $0 }.joined(separator: " · "))
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
            }
        }
    }

    private func missing(_ name: String) -> some View {
        GridRow {
            label(name)
            Text("no result").foregroundStyle(.tertiary)
        }
    }
}

extension Verdict {
    var symbol: String {
        switch self {
        case .verified: "checkmark.shield"
        case .weak: "exclamationmark.shield"
        case .failed: "xmark.shield"
        case .unknown: "questionmark.circle"
        }
    }

    var color: Color {
        switch self {
        case .verified: .green
        case .weak: .orange
        case .failed: .red
        case .unknown: .secondary
        }
    }

    /// Mail's banner is plain text, so the status is carried by a leading glyph.
    var bannerGlyph: String {
        switch self {
        case .verified: "✓"
        case .weak: "⚠\u{FE0E}"
        case .failed: "✕"
        case .unknown: "?"
        }
    }
}

extension CheckStatus {
    var color: Color {
        switch self {
        case .pass: .green
        case .fail, .permerror: .red
        case .softfail, .temperror, .policy: .orange
        case .neutral, .none, .other: .secondary
        }
    }
}
