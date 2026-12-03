//
//  AgencyScorecardSection.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The agency's track record on its own page: how fast it answers, how
//  often it meets the deadline, how often it denies, what it usually
//  charges and which exemptions it cites. The figures are the reporting
//  service's scorecard, so they match Statistics and the By Agency
//  reports; nothing is counted here. A one-line version sits under the
//  agency picker when a request is being written.
//

import SwiftUI

struct AgencyScorecardSection: View {
    @Environment(AppEnvironment.self) private var environment

    let agency: Agency

    /// Exemptions listed before the rest are summed up in a line.
    private static let exemptionLimit = 5
    private static let columns = [GridItem(.adaptive(minimum: 150), spacing: 16, alignment: .topLeading)]

    var body: some View {
        let card = environment.reporting.scorecard(for: agency)
        if card.hasHistory {
            Section {
                LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 14) {
                    AgencyScorecardFigure(
                        title: "First Response", systemImage: "envelope.open",
                        value: card.medianDaysToFirstResponse.map(AgencyScorecard.daysText) ?? "—",
                        detail: card.answeredCount > 0 ? "Median of \(card.answeredCount) answered" : "No answers yet"
                    )
                    AgencyScorecardFigure(
                        title: "Deadlines Kept", systemImage: "checkmark.seal",
                        value: card.onTimeRate.map(AgencyScorecard.percentText) ?? "—",
                        detail: Self.deadlineDetail(card)
                    )
                    AgencyScorecardFigure(
                        title: "Denied", systemImage: "xmark.seal",
                        value: card.denialRate.map(AgencyScorecard.percentText) ?? "—",
                        detail: card.decidedCount > 0 ? "Of \(card.decidedCount) decided" : "None decided yet"
                    )
                    AgencyScorecardFigure(
                        title: "Typical Fee", systemImage: "dollarsign.circle",
                        value: card.typicalFee.map(ReportFormat.money) ?? "—",
                        detail: card.feeCount > 0 ? "Median of \(card.feeCount) charged" : "No fees charged"
                    )
                }
                .padding(.vertical, 4)

                if !card.exemptions.isEmpty {
                    exemptions(card.exemptions)
                }
            } header: {
                Text("Track Record")
            } footer: {
                Text(Self.footnote(card))
            }
        }
    }

    private func exemptions(_ rows: [ReportStatistics.ExemptionRow]) -> some View {
        let shown = Array(rows.prefix(Self.exemptionLimit))
        let hidden = rows.count - shown.count
        return VStack(alignment: .leading, spacing: 6) {
            Text("Usual Exemptions")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            ReportBarChart(rows: shown.map { row in
                ReportBarRow(
                    id: row.id, label: row.name, value: Double(row.claims),
                    color: .accentColor, valueText: "\(row.claims)"
                )
            })
            if hidden > 0 {
                Text("And \(hidden) more cited less often.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    static func deadlineDetail(_ card: AgencyScorecard) -> String {
        guard card.measuredDeadlines > 0 else { return "Nothing due yet" }
        let measured = "Of \(card.measuredDeadlines) measured"
        return card.overdueCount > 0 ? "\(measured), \(card.overdueCount) overdue now" : measured
    }

    static func footnote(_ card: AgencyScorecard) -> String {
        let filed = "\(card.filedCount) request\(card.filedCount == 1 ? "" : "s") filed"
        let open = card.openCount > 0 ? ", \(card.openCount) still open" : ""
        return "From \(filed) with this agency\(open). Archived requests aren't counted."
    }
}

/// One figure of the scorecard: what it is, the number, and how many
/// requests it rests on.
private struct AgencyScorecardFigure: View {
    let title: String
    let systemImage: String
    let value: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(title, systemImage: systemImage)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value == "—" ? detail : "\(value). \(detail)")
    }
}

/// The scorecard in a line, for the moment of choosing an agency. Shows
/// nothing until the agency has answered a request.
struct AgencyTrackRecordHint: View {
    @Environment(AppEnvironment.self) private var environment

    let agency: Agency

    var body: some View {
        if let summary = environment.reporting.scorecard(for: agency).summary {
            Label(summary, systemImage: "chart.bar.xaxis")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("This agency's track record: \(summary)")
        }
    }
}
