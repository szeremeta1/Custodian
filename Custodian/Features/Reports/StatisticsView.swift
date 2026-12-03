//
//  StatisticsView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Statistics: the headline figures and charts for the requests in
//  scope, the way an annual FOIA report or a requester scorecard lays
//  them out. Every number comes from ReportStatistics, which uses the
//  report engine's own figures, and every card opens the report behind it.
//

import Charts
import SwiftData
import SwiftUI

struct StatisticsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState

    @Query private var allRequests: [RecordsRequest]
    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]

    @State private var filter = ReportFilter()

    private static let cardColumns = [GridItem(.adaptive(minimum: 380), spacing: 16, alignment: .top)]
    private static let tileColumns = [GridItem(.adaptive(minimum: 160), spacing: 12, alignment: .top)]

    var body: some View {
        let stats = environment.reporting.statistics(for: allRequests, filter: filter)
        let laws = ReportOptions(facts: environment.reporting.facts(for: allRequests), workspaces: [], statusCatalog: environment.statusCatalog).laws

        Group {
            if stats.isEmpty {
                ContentUnavailableView(
                    "No Statistics Yet",
                    systemImage: "chart.xyaxis.line",
                    description: Text(filter == ReportFilter()
                                      ? "Statistics appear once you add requests."
                                      : "No requests match. Try All Workspaces or All Time.")
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        headline(stats)
                        LazyVGrid(columns: Self.cardColumns, alignment: .leading, spacing: 16) {
                            cards(stats)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .navigationTitle("Statistics")
        .navigationSubtitle(ReportScopePicker.scopeName(filter, workspaces: workspaces))
        .toolbar {
            ToolbarItem {
                ReportScopePicker(filter: $filter, workspaces: workspaces)
            }
            ToolbarItem {
                Picker("Law", selection: Binding(
                    get: { filter.lawIDs.first ?? "" },
                    set: { filter.lawIDs = $0.isEmpty ? [] : [$0] }
                )) {
                    Text("All Laws").tag("")
                    if !laws.isEmpty { Divider() }
                    ForEach(laws) { law in
                        Text(law.name).tag(law.id)
                    }
                }
                .pickerStyle(.menu)
                .help("Which public-records law to count")
            }
            ToolbarItem {
                ReportPeriodPicker(range: $filter.dateRange)
            }
        }
    }

    private func open(_ id: String) {
        appState.selectedReport = .report(ReportDefinition.builtInPrefix + id)
    }

    // MARK: Headline figures

    private func headline(_ stats: ReportStatistics) -> some View {
        LazyVGrid(columns: Self.tileColumns, alignment: .leading, spacing: 12) {
            StatisticsTile(title: "Open", value: "\(stats.openCount)",
                     detail: "\(stats.filedCount) filed in all", systemImage: "tray.full") { open("open-requests") }
            StatisticsTile(title: "Overdue", value: "\(stats.overdueCount)",
                     detail: stats.oldestOverdueDays.map { "Oldest \($0) business days late" } ?? "None late",
                     systemImage: "exclamationmark.triangle",
                     tint: stats.overdueCount > 0 ? .red : nil) { open("overdue") }
            StatisticsTile(title: "Due This Week", value: "\(stats.dueThisWeekCount)",
                     detail: "\(stats.followUpsDueCount) follow-up\(stats.followUpsDueCount == 1 ? "" : "s") due",
                     systemImage: "calendar.badge.clock",
                     tint: stats.dueThisWeekCount > 0 ? .orange : nil) { open("deadline-calendar") }
            StatisticsTile(title: "Deadlines Kept", value: Self.percent(stats.onTimeRate),
                     detail: "Of \(stats.measuredDeadlines) measured", systemImage: "checkmark.seal") { open("deadline-outcomes") }
            StatisticsTile(title: "First Response", value: Self.days(stats.medianDaysToFirstResponse),
                     detail: stats.medianBusinessDaysToFirstResponse.map { "Median · \(Self.number($0)) business days" } ?? "Median",
                     systemImage: "envelope.open") { open("agency-response-times") }
            StatisticsTile(title: "To Complete", value: Self.days(stats.medianDaysToComplete),
                     detail: "Median, filed to resolved", systemImage: "flag.checkered") { open("response-time-distribution") }
            StatisticsTile(title: "Records Released", value: Self.percent(stats.releaseRate),
                     detail: "Denied \(Self.percent(stats.denialRate)) of decided", systemImage: "doc.on.doc") { open("release-rates") }
            StatisticsTile(title: "Appeals Won", value: Self.percent(stats.appealWinRate),
                     detail: "Appealed \(Self.percent(stats.appealRate)) of decided", systemImage: "building.columns") { open("appeal-outcomes") }
            StatisticsTile(title: "Fees Paid", value: ReportFormat.money(stats.fees.paid),
                     detail: stats.fees.outstanding > 0 ? "\(ReportFormat.money(stats.fees.outstanding)) outstanding" : "Nothing outstanding",
                     systemImage: "dollarsign.circle") { open("fee-ledger") }
            StatisticsTile(title: "Documents", value: "\(stats.documentCount)",
                     detail: "\(stats.emailsSent) emails sent, \(stats.emailsReceived) received", systemImage: "paperclip") { open("records-received") }
        }
    }

    // MARK: Cards

    @ViewBuilder
    private func cards(_ stats: ReportStatistics) -> some View {
        StatisticsCard(title: "Filed and Resolved", subtitle: "Last 12 months", reportID: "monthly-activity", open: open) {
            Chart {
                ForEach(stats.months) { month in
                    BarMark(x: .value("Month", month.month, unit: .month), y: .value("Requests", month.filed))
                        .foregroundStyle(by: .value("Series", "Filed"))
                        .position(by: .value("Series", "Filed"))
                    BarMark(x: .value("Month", month.month, unit: .month), y: .value("Requests", month.resolved))
                        .foregroundStyle(by: .value("Series", "Resolved"))
                        .position(by: .value("Series", "Resolved"))
                }
            }
            .chartForegroundStyleScale(["Filed": Color.blue, "Resolved": Color.green])
            .chartXAxis { AxisMarks(values: .stride(by: .month, count: 2)) { _ in AxisValueLabel(format: .dateTime.month(.abbreviated)) } }
        }

        StatisticsCard(title: "Backlog", subtitle: "Requests open at each month's end", reportID: "open-requests", open: open) {
            Chart(stats.months) { month in
                AreaMark(x: .value("Month", month.month, unit: .month), y: .value("Open", month.openAtEnd))
                    .foregroundStyle(.tint.opacity(0.15))
                LineMark(x: .value("Month", month.month, unit: .month), y: .value("Open", month.openAtEnd))
                    .foregroundStyle(.tint)
                    .symbol(.circle)
            }
            .chartXAxis { AxisMarks(values: .stride(by: .month, count: 2)) { _ in AxisValueLabel(format: .dateTime.month(.abbreviated)) } }
        }

        if !stats.outcomes.isEmpty {
            StatisticsCard(title: "Outcomes", subtitle: "Where every request stands", reportID: "outcomes", open: open) {
                SliceDonut(slices: stats.outcomes)
            }
        }

        if !stats.compliance.isEmpty {
            StatisticsCard(title: "Deadlines", subtitle: "Kept, late and missed", reportID: "deadline-outcomes", open: open) {
                SliceBars(slices: stats.compliance)
            }
        }

        if !stats.complianceByLaw.isEmpty {
            StatisticsCard(title: "Deadlines by Law", subtitle: "Share answered on time", reportID: "compliance-by-law", open: open) {
                ComplianceBars(rows: Array(stats.complianceByLaw.prefix(StatisticsCardLayout.maximumBarRows)))
            }
        }

        if stats.responseTimes.contains(where: { $0.count > 0 }) {
            StatisticsCard(title: "Time to First Response", subtitle: "Calendar days from filing", reportID: "response-time-distribution", open: open) {
                BucketColumns(buckets: stats.responseTimes, color: .blue)
            }
        }

        if stats.overdueCount > 0 {
            StatisticsCard(title: "Overdue Aging", subtitle: "Business days past due", reportID: "overdue-aging", open: open) {
                BucketColumns(buckets: stats.overdueAging, color: .red)
            }
        }

        if !stats.agencies.isEmpty {
            StatisticsCard(title: "Agency Scorecard", subtitle: "Most-requested agencies", reportID: "agency-scorecard", open: open) {
                AgencyFigureTable(rows: Array(stats.agencies.prefix(8)))
            }
        }

        if stats.fees.billed > 0 {
            StatisticsCard(title: "Fees Paid", subtitle: "By month, net of refunds", reportID: "fees-by-month", open: open) {
                Chart(stats.months) { month in
                    BarMark(x: .value("Month", month.month, unit: .month),
                            y: .value("Paid", NSDecimalNumber(decimal: month.paid).doubleValue))
                        .foregroundStyle(.green)
                }
                .chartXAxis { AxisMarks(values: .stride(by: .month, count: 2)) { _ in AxisValueLabel(format: .dateTime.month(.abbreviated)) } }
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        AxisValueLabel { if let amount = value.as(Double.self) { Text(ReportChartView.axisLabel(amount, kind: .money)) } }
                    }
                }
            }
        }

        if !stats.exemptions.isEmpty {
            StatisticsCard(title: "Exemptions Claimed", subtitle: "Most cited, and how challenges went", reportID: "exemption-frequency", open: open) {
                let rows = Array(stats.exemptions.prefix(StatisticsCardLayout.maximumBarRows))
                ReportBarChart(
                    rows: rows.map { row in
                        ReportBarRow(
                            id: row.id, label: row.id, value: Double(row.claims), color: .purple,
                            valueText: row.challenged > 0 ? "\(row.claims) · won \(row.wins) of \(row.challenged)" : "\(row.claims)"
                        )
                    },
                    rowHeight: StatisticsCardLayout.barRowHeight(rows: rows.count)
                )
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }

        if stats.methods.count > 1 {
            StatisticsCard(title: "How Requests Were Sent", subtitle: "Submission method", reportID: "by-method", open: open) {
                SliceDonut(slices: stats.methods)
            }
        }
    }

    // MARK: Formatting

    static func percent(_ value: Double?) -> String {
        value.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—"
    }

    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }

    static func days(_ value: Double?) -> String {
        value.map { "\(number($0)) days" } ?? "—"
    }
}

// MARK: - Pieces

private struct StatisticsTile: View {
    let title: String
    let value: String
    let detail: String
    let systemImage: String
    var tint: Color?
    let action: () -> Void

    init(title: String, value: String, detail: String, systemImage: String, tint: Color? = nil, action: @escaping () -> Void) {
        self.title = title
        self.value = value
        self.detail = detail
        self.systemImage = systemImage
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Label(title, systemImage: systemImage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.title.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(tint ?? .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .help("Open the report behind \(title)")
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the report behind this figure")
    }
}

/// The sizes every Statistics card shares.
private enum StatisticsCardLayout {
    static let contentHeight: CGFloat = 200
    /// Bars a card can list with a readable line each.
    static let maximumBarRows = 8

    /// The line height that fits `rows` bars, their value axis and
    /// anything else of `reserved` height in a card.
    static func barRowHeight(rows: Int, reserved: CGFloat = 0) -> CGFloat {
        let available = contentHeight - ReportChartLayout.valueAxisHeight - reserved
        return min(28, (available / CGFloat(max(rows, 1))).rounded(.down))
    }
}

private struct StatisticsCard<Content: View>: View {
    let title: String
    let subtitle: String
    let reportID: String
    let open: (String) -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Open Report", systemImage: "arrow.up.right.square") { open(reportID) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Open the full report")
            }
            content
                .frame(height: StatisticsCardLayout.contentHeight)
        }
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct SliceDonut: View {
    let slices: [ReportStatistics.Slice]

    private var colors: [Color] {
        slices.enumerated().map { index, slice in
            slice.colorHex.map { Color(hex: $0) } ?? ReportChartView.palette[index % ReportChartView.palette.count]
        }
    }

    var body: some View {
        let colors = colors
        HStack(spacing: 20) {
            Chart(Array(slices.enumerated()), id: \.element.id) { index, slice in
                SectorMark(angle: .value("Requests", slice.count), innerRadius: .ratio(0.6), angularInset: 1)
                    .foregroundStyle(colors[index])
                    .accessibilityLabel(slice.label)
                    .accessibilityValue("\(slice.count)")
            }
            .aspectRatio(1, contentMode: .fit)
            ReportChartLegend(
                points: slices.map { ReportChartPoint(id: $0.id, label: $0.label, value: Double($0.count), colorHex: $0.colorHex) },
                kind: .count,
                colors: colors
            )
        }
    }
}

private struct SliceBars: View {
    let slices: [ReportStatistics.Slice]

    var body: some View {
        ReportBarChart(
            rows: slices.map { slice in
                ReportBarRow(
                    id: slice.id, label: slice.label, value: Double(slice.count),
                    color: slice.colorHex.map { Color(hex: $0) } ?? .accentColor, valueText: "\(slice.count)"
                )
            },
            rowHeight: StatisticsCardLayout.barRowHeight(rows: slices.count)
        )
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// Deadlines kept, answered late and overdue per law, stacked, with the
/// share answered on time written after each bar.
private struct ComplianceBars: View {
    let rows: [ReportStatistics.ComplianceRow]

    private static let series: [(name: String, color: Color)] = [("On Time", .green), ("Late", .orange), ("Overdue", .red)]
    private static let legendHeight: CGFloat = 22

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                ForEach(Self.series, id: \.name) { series in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(series.color)
                            .frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                        Text(series.name)
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(height: Self.legendHeight, alignment: .top)
            ReportBarChart(
                rows: rows.map { row in
                    ReportBarRow(
                        id: row.id, label: row.label,
                        segments: [
                            .init(value: Double(row.onTime), color: Self.series[0].color),
                            .init(value: Double(row.late), color: Self.series[1].color),
                            .init(value: Double(row.overdue), color: Self.series[2].color),
                        ],
                        valueText: "\(StatisticsView.percent(row.onTimeRate)) on time"
                    )
                },
                rowHeight: StatisticsCardLayout.barRowHeight(rows: rows.count, reserved: Self.legendHeight)
            )
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct BucketColumns: View {
    let buckets: [ReportStatistics.Bucket]
    let color: Color

    var body: some View {
        ReportCategoryChart(
            points: buckets.map { ReportChartPoint(id: $0.id, label: $0.label, value: Double($0.count), colorHex: nil) },
            kind: .count,
            title: "Requests",
            colors: buckets.map { _ in color }
        )
    }
}

private struct AgencyFigureTable: View {
    let rows: [ReportStatistics.AgencyRow]

    var body: some View {
        Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 5) {
            GridRow {
                Text("Agency").gridColumnAlignment(.leading)
                Text("Requests")
                Text("Overdue")
                Text("Median Days")
                Text("On Time")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            Divider()
            ForEach(rows) { row in
                GridRow {
                    Text(row.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(row.name)
                    Text("\(row.requests)")
                    Text("\(row.overdue)")
                        .foregroundStyle(row.overdue > 0 ? .red : .secondary)
                    Text(row.medianDaysToFirstResponse.map(StatisticsView.number) ?? "—")
                    Text(StatisticsView.percent(row.onTimeRate))
                }
                .font(.callout)
                .monospacedDigit()
            }
            Spacer(minLength: 0)
        }
    }
}
