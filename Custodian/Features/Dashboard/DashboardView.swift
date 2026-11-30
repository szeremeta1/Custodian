//
//  DashboardView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The morning view: what's open, what's due, what's overdue, and how the
//  practice is trending — native Swift Charts over quiet stat cards.
//

import Charts
import SwiftData
import SwiftUI

struct DashboardView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState

    @Query private var requests: [RecordsRequest]
    @State private var syncError: String?
    /// Moves at midnight so "due today" and overdue counts roll over
    /// while the window stays open.
    @State private var now = Date.now

    private var metrics: DashboardMetrics {
        DashboardMetrics(
            requests: requests,
            statusCatalog: environment.statusCatalog,
            agenda: environment.agenda.agenda(for: requests, asOf: now),
            now: now
        )
    }

    var body: some View {
        let metrics = metrics

        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Stat cards
                StatTileRow {
                    StatCard(
                        title: "Open Requests",
                        value: "\(metrics.openCount)",
                        systemImage: "tray",
                        tint: .blue,
                        caption: metrics.totalCount > 0 ? "of \(metrics.totalCount) total" : nil
                    )
                    .help("Requests in any open status, from draft through awaiting response.")
                    StatCard(
                        title: "Due This Week",
                        value: "\(metrics.dueThisWeek.count)",
                        systemImage: "clock",
                        tint: .orange,
                        caption: metrics.nextDueDate.map { "Next due \($0.custodianDateText)" } ?? "Nothing due in 7 days"
                    )
                    .help("Response deadlines falling within the next 7 days.")
                    StatCard(
                        title: "Overdue",
                        value: "\(metrics.overdue.count)",
                        systemImage: "exclamationmark.circle",
                        tint: .red,
                        caption: overdueCaption(metrics)
                    )
                    .help("Requests whose response deadline has passed without a resolution. Days late are business days, the unit the statutes count in.")
                    StatCard(
                        title: "Fees",
                        value: Formatters.currencyText(metrics.feesOutstanding > 0 ? metrics.feesOutstanding : metrics.feesPaid),
                        systemImage: "dollarsign.circle",
                        tint: metrics.feesOutstanding > 0 ? .orange : .green,
                        caption: feesCaption(metrics)
                    )
                    .help(feesHelp(metrics))
                }

                StatTileRow {
                    StatCard(
                        title: "Avg. Response",
                        value: metrics.averageResponseDays.map(Self.daysText) ?? "—",
                        systemImage: "hourglass",
                        tint: .indigo,
                        caption: responseCaption(metrics)
                    )
                    .help("Calendar days from submission to completion, averaged over every completed request. Deadlines count business days; response time counts every day you waited.")
                    StatCard(
                        title: "Denial Rate",
                        value: metrics.denialRate.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—",
                        systemImage: "xmark.octagon",
                        tint: .red,
                        caption: metrics.decidedCount > 0
                            ? "\(metrics.deniedCount) of \(metrics.decidedCount) decided"
                            : "Of decided requests"
                    )
                    .help("Denials as a share of substantive outcomes: completed, no responsive records, or denied.")
                    StatCard(
                        title: "Appeal Rate",
                        value: metrics.appealRate.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—",
                        systemImage: "arrow.uturn.up",
                        tint: .pink,
                        caption: metrics.submittedCount > 0
                            ? "\(metrics.appealedCount) of \(metrics.submittedCount) submitted"
                            : "Of submitted requests"
                    )
                    .help("Requests taken to appeal or litigation, out of all submitted requests.")
                    StatCard(
                        title: "Resolved (30d)",
                        value: "\(metrics.recentlyCompleted.count)",
                        systemImage: "checkmark.seal",
                        tint: .green,
                        caption: resolvedMixCaption(metrics)
                    )
                    .help("Requests that reached a final status in the past 30 days.")
                }

                // Charts
                HStack(alignment: .top, spacing: 12) {
                    MonthlyRequestsCard(perMonth: metrics.perMonth, unsubmittedCount: metrics.unsubmittedCount)
                    StatusDonutCard(breakdown: metrics.statusBreakdown)
                    TopAgenciesCard(agencies: metrics.topAgencies, agencyCount: metrics.agencyCount)
                }
                .frame(height: 220)

                // Exemption ledger: what agencies cite, and how challenges fared.
                if !metrics.exemptionStats.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        DetailSectionHeader(title: "Exemptions Cited", systemImage: "hand.raised")
                        VStack(spacing: 0) {
                            ForEach(metrics.exemptionStats.prefix(Self.exemptionLimit)) { stat in
                                HStack {
                                    Text(stat.name)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(stat.claims)×")
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                    if let rate = stat.winRate {
                                        Text("won \(stat.wins) of \(stat.challenged) (\(rate.formatted(.percent.precision(.fractionLength(0)))))")
                                            .font(.caption)
                                            .foregroundStyle(stat.wins > 0 ? Color.green : .secondary)
                                    } else {
                                        Text("unchallenged")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                                .font(.callout)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .accessibilityElement(children: .combine)
                                if stat.id != metrics.exemptionStats.prefix(Self.exemptionLimit).last?.id
                                    || metrics.exemptionStats.count > Self.exemptionLimit {
                                    Divider()
                                }
                            }
                            if metrics.exemptionStats.count > Self.exemptionLimit {
                                TruncatedListFooter(hidden: metrics.exemptionStats.count - Self.exemptionLimit, noun: "exemption")
                            }
                        }
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }

                // Needs attention
                if !metrics.overdue.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        DetailSectionHeader(title: "Needs Attention", systemImage: "exclamationmark.circle")
                        VStack(spacing: 0) {
                            ForEach(metrics.overdue.prefix(8)) { request in
                                DashboardRequestRow(request: request, now: now)
                                if request.id != metrics.overdue.prefix(8).last?.id || metrics.overdue.count > 8 {
                                    Divider()
                                }
                            }
                            if metrics.overdue.count > 8 {
                                TruncatedListFooter(hidden: metrics.overdue.count - 8, noun: "overdue request") {
                                    showAllOverdue()
                                }
                            }
                        }
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }

                if !metrics.recentlyCompleted.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        DetailSectionHeader(title: "Recently Resolved", systemImage: "checkmark.seal")
                        VStack(spacing: 0) {
                            ForEach(metrics.recentlyCompleted.prefix(5)) { request in
                                DashboardRequestRow(request: request, now: now)
                                if request.id != metrics.recentlyCompleted.prefix(5).last?.id || metrics.recentlyCompleted.count > 5 {
                                    Divider()
                                }
                            }
                            if metrics.recentlyCompleted.count > 5 {
                                TruncatedListFooter(hidden: metrics.recentlyCompleted.count - 5, noun: "resolved request")
                            }
                        }
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }
            .padding(24)
        }
        .tracksCurrentDay($now)
        .navigationTitle("Dashboard")
        .toolbar {
            // New Request lives in the sidebar toolbar (and ⌘N); repeating
            // it here left a lone duplicate. The detail toolbar carries the
            // one dashboard action that has no other home in view.
            if environment.settings.vesperPlumbing, environment.settings.registerFileBookmark != nil {
                ToolbarItem {
                    Button {
                        syncRegister()
                    } label: {
                        Label("Sync Register", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .help(syncHelp)
                }
            }
        }
        .alert("Register Sync Failed", isPresented: Binding(
            get: { syncError != nil },
            set: { if !$0 { syncError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(syncError ?? "")
        }
    }

    private static let exemptionLimit = 8

    private func showAllOverdue() {
        appState.requestListFilter = .overdue
        appState.sidebarSelection = .allRequests
    }

    /// "1 day", "4.5 days": localized, and singular when it should be.
    static func daysText(_ days: Double) -> String {
        let number = days.formatted(.number.precision(.fractionLength(0...1)))
        return days == 1 ? "\(number) day" : "\(number) days"
    }

    private var syncHelp: String {
        guard let last = environment.settings.lastRegisterSyncDate else {
            return "Sync the records register now"
        }
        return "Sync the records register now (last synced \(last.formatted(date: .abbreviated, time: .shortened)))"
    }

    private func syncRegister() {
        do {
            try environment.syncRecordsRegister()
        } catch {
            syncError = error.localizedDescription
        }
    }

    // MARK: Stat-card captions

    private func overdueCaption(_ metrics: DashboardMetrics) -> String? {
        guard let days = metrics.oldestOverdueDays, days > 0 else {
            // Past the deadline but no business day elapsed yet (the
            // weekend after a Friday deadline): the badge says the same.
            return metrics.overdue.isEmpty ? "Nothing past due" : "Past due"
        }
        return "Oldest is \(days) business day\(days == 1 ? "" : "s") late"
    }

    /// The big number is what's still owed when anything is; otherwise
    /// what was paid. The caption names it and gives the other figures.
    private func feesCaption(_ metrics: DashboardMetrics) -> String {
        var parts: [String] = []
        if metrics.feesOutstanding > 0 {
            parts.append("Outstanding")
            parts.append("\(Formatters.currencyText(metrics.feesPaid)) paid")
        } else {
            parts.append(metrics.feesBilled > 0 ? "Paid" : "No fees charged")
        }
        if metrics.feesWaived > 0 {
            parts.append("\(Formatters.currencyText(metrics.feesWaived)) waived")
        }
        return parts.joined(separator: " · ")
    }

    private func feesHelp(_ metrics: DashboardMetrics) -> String {
        let paid = Formatters.currencyText(metrics.feesPaid)
        let outstanding = Formatters.currencyText(metrics.feesOutstanding)
        let waived = Formatters.currencyText(metrics.feesWaived)
        let billed = Formatters.currencyText(metrics.feesBilled)
        return "\(paid) paid + \(outstanding) outstanding + \(waived) waived = \(billed) billed, net of refunds."
    }

    private func responseCaption(_ metrics: DashboardMetrics) -> String? {
        guard let median = metrics.medianResponseDays else { return "Submission to completion" }
        return "Median \(Self.daysText(median)) · \(metrics.responseSampleCount) resolved"
    }

    private func resolvedMixCaption(_ metrics: DashboardMetrics) -> String {
        let resolved = metrics.recentlyCompleted
        guard !resolved.isEmpty else { return "None in the past 30 days" }
        let completed = resolved.count(where: { $0.statusKey == BuiltInStatus.completed.rawValue })
        let denied = resolved.count(where: { $0.statusKey == BuiltInStatus.denied.rawValue })
        let other = resolved.count - completed - denied
        var parts: [String] = []
        if completed > 0 { parts.append("\(completed) completed") }
        if denied > 0 { parts.append("\(denied) denied") }
        if other > 0 { parts.append("\(other) other") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Pieces

/// Four stat tiles side by side while each has room for its figure; in a
/// narrower window they wrap to two rows of two rather than squeezing.
private struct StatTileRow<Content: View>: View {
    @ViewBuilder var content: Content

    /// Room for a title, an icon and a figure like "$12,345.67".
    private static var minTileWidth: CGFloat { 170 }

    var body: some View {
        Group(subviews: content) { tiles in
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(tiles) { tile in
                        tile.frame(minWidth: Self.minTileWidth, maxWidth: .infinity)
                    }
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(tiles) { tile in
                        tile
                    }
                }
            }
        }
    }
}

private struct ChartCard<Content: View>: View {
    var title: String
    /// Optional trailing header text — totals at rest, specifics on hover.
    var detail: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: 8)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Requests per Month

private struct MonthlyRequestsCard: View {
    let perMonth: [(month: Date, count: Int)]
    let unsubmittedCount: Int
    @State private var selectedMonth: Date?

    private var selectedEntry: (month: Date, count: Int)? {
        guard let selectedMonth else { return nil }
        return perMonth.first {
            Calendar.current.isDate($0.month, equalTo: selectedMonth, toGranularity: .month)
        }
    }

    private var detailText: String {
        if let entry = selectedEntry {
            let label = entry.month.formatted(.dateTime.month(.abbreviated).year())
            return "\(label): \(entry.count)"
        }
        let total = perMonth.reduce(0) { $0 + $1.count }
        return "\(total) filed in 12 months"
    }

    private var helpText: String {
        var text = "Requests by the date they were submitted."
        if unsubmittedCount > 0 {
            text += " \(unsubmittedCount) without a submission date (drafts or undated imports) aren't shown."
        }
        return text
    }

    /// Whole-number gridlines only (requests don't come in quarters), at
    /// most five of them.
    private var yAxisValues: [Int] {
        let maxCount = max(perMonth.map(\.count).max() ?? 0, 1)
        let step = max(1, Int((Double(maxCount) / 4).rounded(.up)))
        return Array(stride(from: 0, through: maxCount + step - 1, by: step))
    }

    var body: some View {
        ChartCard(title: "Requests per Month", detail: detailText) {
            if perMonth.allSatisfy({ $0.count == 0 }) {
                Text(unsubmittedCount > 0 ? "None submitted in the past 12 months" : "No requests yet")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                chart
            }
        }
        .help(helpText)
    }

    private var chart: some View {
        Chart(perMonth, id: \.month) { entry in
            BarMark(
                x: .value("Month", entry.month, unit: .month),
                y: .value("Requests", entry.count)
            )
            .foregroundStyle(.blue.gradient)
            .cornerRadius(3)
            .opacity(barOpacity(for: entry.month))
            .accessibilityLabel(entry.month.formatted(.dateTime.month(.wide).year()))
            .accessibilityValue("\(entry.count) request\(entry.count == 1 ? "" : "s") filed")
        }
        .chartXSelection(value: $selectedMonth)
        // One label per quarter, centred under its bar; January carries
        // the year so the twelve months read unambiguously.
        .chartXAxis {
            AxisMarks(values: .stride(by: .month, count: 3)) { value in
                AxisValueLabel(centered: true, collisionResolution: .greedy) {
                    if let date = value.as(Date.self) {
                        Text(axisLabel(for: date))
                    }
                }
            }
        }
        .chartYScale(domain: 0...(yAxisValues.last ?? 1))
        .chartYAxis {
            AxisMarks(position: .leading, values: yAxisValues) { _ in
                AxisGridLine()
                AxisValueLabel()
            }
        }
    }

    private func axisLabel(for date: Date) -> String {
        let isJanuary = Calendar.current.component(.month, from: date) == 1
        return isJanuary
            ? date.formatted(.dateTime.month(.abbreviated).year(.twoDigits))
            : date.formatted(.dateTime.month(.abbreviated))
    }

    private func barOpacity(for month: Date) -> Double {
        guard let selected = selectedEntry else { return 1 }
        return Calendar.current.isDate(month, equalTo: selected.month, toGranularity: .month) ? 1 : 0.35
    }
}

// MARK: - By Status donut

private struct StatusDonutCard: View {
    let breakdown: [(key: String, name: String, colorHex: String, count: Int)]
    @State private var selectedAngle: Int?

    /// Legend rows beyond this fold into a "+N more" line so the card
    /// never overflows its fixed height.
    private static let legendLimit = 6

    private var total: Int {
        breakdown.reduce(0) { $0 + $1.count }
    }

    /// Maps the hovered angle (a position in the cumulative count domain)
    /// back to the sector under the pointer.
    private var selected: (key: String, name: String, colorHex: String, count: Int)? {
        guard let selectedAngle else { return nil }
        var cumulative = 0
        for entry in breakdown {
            cumulative += entry.count
            if selectedAngle < cumulative { return entry }
        }
        return breakdown.last
    }

    var body: some View {
        ChartCard(title: "By Status") {
            if breakdown.isEmpty {
                Text("No requests yet")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 14) {
                    donut
                    legend
                }
            }
        }
    }

    private var donut: some View {
        Chart(breakdown, id: \.key) { entry in
            SectorMark(
                angle: .value("Requests", entry.count),
                innerRadius: .ratio(0.6),
                angularInset: 1.5
            )
            .foregroundStyle(Color(hex: entry.colorHex))
            .cornerRadius(3)
            .opacity(selected == nil || selected?.key == entry.key ? 1 : 0.35)
            .accessibilityLabel(entry.name)
            .accessibilityValue("\(entry.count) request\(entry.count == 1 ? "" : "s"), \(share(of: entry.count))")
        }
        .chartLegend(.hidden)
        .chartAngleSelection(value: $selectedAngle)
        .overlay {
            centerReadout
                .allowsHitTesting(false)
        }
        // The ring keeps room for its centre readout in a narrow window.
        .frame(minWidth: 110)
    }

    private var centerReadout: some View {
        VStack(spacing: 1) {
            if let selected {
                Text("\(selected.count)")
                    .font(.title2.weight(.semibold))
                    .contentTransition(.numericText())
                Text(selected.name)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(maxWidth: 76)
                Text(share(of: selected.count))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            } else {
                Text("\(total)")
                    .font(.title2.weight(.semibold))
                    .contentTransition(.numericText())
                Text("total")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(breakdown.prefix(Self.legendLimit), id: \.key) { entry in
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color(hex: entry.colorHex))
                        .frame(width: 7, height: 7)
                    Text(entry.name)
                        .font(.caption)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text("\(entry.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(
                    selected?.key == entry.key ? Color.primary.opacity(0.07) : .clear,
                    in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                )
                .help("\(entry.name): \(entry.count) (\(share(of: entry.count)))")
            }
            if breakdown.count > Self.legendLimit {
                let hidden = breakdown.dropFirst(Self.legendLimit)
                Text("+\(hidden.count) more · \(hidden.reduce(0) { $0 + $1.count })")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 5)
            }
        }
        // Names truncate before they vanish: the legend never gives up
        // all its width to the ring.
        .frame(minWidth: 96, maxWidth: 160, alignment: .leading)
    }

    private func share(of count: Int) -> String {
        guard total > 0 else { return "0%" }
        return (Double(count) / Double(total)).formatted(.percent.precision(.fractionLength(0)))
    }
}

// MARK: - Most-requested agencies

private struct TopAgenciesCard: View {
    let agencies: [AgencyReportRow]
    let agencyCount: Int

    private var detailText: String? {
        agencyCount > agencies.count ? "top \(agencies.count) of \(agencyCount)" : nil
    }

    var body: some View {
        ChartCard(title: "Most-Requested Agencies", detail: detailText) {
            if agencies.isEmpty {
                Text("No requests yet")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Names sit above their bars and counts beside them, so
                // nothing is drawn over a bar. The y axis is hidden (its
                // labels were what overlapped), and the x range keeps room
                // past the longest bar for its count.
                GeometryReader { proxy in
                    Chart(agencies) { entry in
                        BarMark(
                            x: .value("Requests", entry.total),
                            y: .value("Agency", entry.name),
                            height: .ratio(0.4)
                        )
                        .foregroundStyle(.indigo.gradient)
                        .cornerRadius(3)
                        .annotation(position: .top, alignment: .leading, spacing: 2) {
                            // Long names truncate inside the card instead of
                            // running past its edge.
                            Text(entry.name)
                                .font(.caption)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: proxy.size.width, alignment: .leading)
                                .help(entry.name)
                        }
                        .annotation(position: .trailing, alignment: .leading, spacing: 5) {
                            Text("\(entry.total)")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        .accessibilityLabel(entry.name)
                        .accessibilityValue("\(entry.total) request\(entry.total == 1 ? "" : "s")")
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .chartXScale(range: .plotDimension(endPadding: 28))
                }
            }
        }
    }
}

// MARK: - Truncated-list footer

private struct TruncatedListFooter: View {
    let hidden: Int
    let noun: String
    /// Opens the full list, when there is one to open.
    var showAll: (() -> Void)?

    var body: some View {
        HStack {
            Text("and \(hidden) more \(noun)\(hidden == 1 ? "" : "s")")
                .foregroundStyle(.tertiary)
            Spacer()
            if let showAll {
                Button("Show All", action: showAll)
                    .buttonStyle(.link)
            }
        }
        .font(.caption)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct DashboardRequestRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState

    let request: RecordsRequest
    var now: Date = .now

    var body: some View {
        Button {
            appState.open(request)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(request.displayTitle)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Text(request.agency?.displayName ?? request.municipality)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                DeadlineBadgeView(assessment: environment.agenda.assessment(for: request, asOf: now))
                StatusBadgeView(statusKey: request.statusKey)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - "Up Next" content column (shown beside the dashboard)

struct UpNextColumnView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState

    @Query private var requests: [RecordsRequest]
    @State private var now = Date.now

    /// Rows shown before the column offers the rest in All Requests.
    private static let pageSize = 20

    /// Responses owed and appeals to file, from the same agenda the
    /// dashboard tiles count.
    private var page: (shown: [AgendaEntry], hiddenCount: Int, hiddenOverdueCount: Int) {
        environment.agenda.agenda(for: requests, asOf: now).upNextPage(limit: Self.pageSize)
    }

    var body: some View {
        let page = page
        List {
            Section("Up Next") {
                if page.shown.isEmpty {
                    Text("No deadlines are running.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(page.shown) { entry in
                        Button {
                            appState.open(entry.request)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.request.displayTitle)
                                    .font(.callout.weight(.medium))
                                    .lineLimit(2)
                                HStack {
                                    if let appeal = entry.appeal {
                                        AppealFilingBadge(appeal: appeal)
                                    } else {
                                        DeadlineBadgeView(assessment: entry.assessment)
                                    }
                                    Spacer()
                                    Text(entry.kind == .response
                                         ? "Due \(entry.dueDate.custodianDateText)"
                                         : "File by \(entry.dueDate.custodianDateText)")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if page.hiddenCount > 0 {
                        hiddenFooter(hidden: page.hiddenCount, overdue: page.hiddenOverdueCount)
                    }
                }
            }
        }
        .listStyle(.inset)
        .tracksCurrentDay($now)
        .navigationTitle("Dashboard")
    }

    /// "12 more, 3 of them overdue" — with a way to see them all.
    private func hiddenFooter(hidden: Int, overdue: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(overdue > 0
                 ? "\(hidden) more, \(overdue) of them overdue"
                 : "\(hidden) more deadline\(hidden == 1 ? "" : "s")")
                .font(.caption)
                .foregroundStyle(.secondary)
            if overdue > 0 {
                Button("Show All Overdue Requests") {
                    appState.requestListFilter = .overdue
                    appState.sidebarSelection = .allRequests
                }
                .buttonStyle(.link)
                .font(.caption)
            }
        }
        .padding(.vertical, 2)
    }
}
