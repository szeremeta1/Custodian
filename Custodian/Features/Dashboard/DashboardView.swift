//
//  DashboardView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Today's work: what is overdue, what is due this week, which follow-ups
//  are due, what is waiting for a review or a payment, and what just
//  closed. Trends and analysis (volume, outcomes, agencies, exemptions)
//  are in Reports → Statistics.
//

import SwiftData
import SwiftUI

struct DashboardView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState

    @Query private var requests: [RecordsRequest]
    @Query(filter: #Predicate<Attachment> { $0.needsReview }) private var flaggedForReview: [Attachment]
    /// Moves at midnight so "due today" and overdue counts roll over
    /// while the window stays open.
    @State private var now = Date.now

    /// Rows a section shows before it offers the rest.
    private static let rowLimit = 8
    private static let resolvedLimit = 5

    /// Imported documents still waiting in the review tray: the ones
    /// Documents lists under Needs Review.
    private var documentsToReview: [Attachment] {
        flaggedForReview.filter(\.isLibraryDocument)
    }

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
                tiles(metrics)

                if metrics.isCaughtUp, documentsToReview.isEmpty {
                    caughtUp(metrics)
                }

                if !metrics.overdue.isEmpty {
                    DashboardSection(
                        title: "Needs Attention",
                        systemImage: "exclamationmark.circle",
                        items: metrics.overdue,
                        limit: Self.rowLimit,
                        noun: "overdue request",
                        showAll: { showRequests(.overdue) }
                    ) { request in
                        DashboardRequestRow(request: request, now: now)
                    }
                }

                if !metrics.chasedWaiting.isEmpty {
                    DashboardSection(
                        title: "Chased, Waiting",
                        systemImage: "hourglass",
                        items: metrics.chasedWaiting,
                        limit: Self.rowLimit,
                        noun: "chased request"
                    ) { request in
                        DashboardRequestRow(request: request, now: now)
                    }
                }

                if !metrics.followUpsDue.isEmpty {
                    DashboardSection(
                        title: "Follow-Ups Due",
                        systemImage: "arrowshape.turn.up.right",
                        items: metrics.followUpsDue,
                        limit: Self.rowLimit,
                        noun: "follow-up",
                        showAll: { showRequests(.followUpDue) }
                    ) { entry in
                        DashboardFollowUpRow(entry: entry)
                    }
                }

                if !documentsToReview.isEmpty {
                    reviewTray
                }

                if !metrics.feesOwed.isEmpty {
                    DashboardSection(
                        title: "Fees to Pay",
                        systemImage: "dollarsign.circle",
                        items: metrics.feesOwed,
                        limit: Self.resolvedLimit,
                        noun: "request"
                    ) { owed in
                        DashboardFeeRow(owed: owed)
                    }
                }

                if !metrics.recentlyCompleted.isEmpty {
                    DashboardSection(
                        title: "Recently Resolved",
                        systemImage: "checkmark.seal",
                        items: metrics.recentlyCompleted,
                        limit: Self.resolvedLimit,
                        noun: "resolved request"
                    ) { request in
                        DashboardRequestRow(request: request, now: now)
                    }
                }

                Button {
                    appState.selectedReport = .statistics
                    appState.sidebarSelection = .reports
                } label: {
                    Label("Trends and totals are in Statistics", systemImage: "chart.xyaxis.line")
                }
                .buttonStyle(.link)
                .help("Open Reports → Statistics")
            }
            .padding(24)
        }
        .tracksCurrentDay($now)
        .navigationTitle("Dashboard")
    }

    // MARK: Pieces

    private func tiles(_ metrics: DashboardMetrics) -> some View {
        StatTileRow {
            StatCard(
                title: "Overdue",
                value: "\(metrics.overdue.count)",
                systemImage: "exclamationmark.circle",
                tint: .red,
                caption: overdueCaption(metrics)
            )
            .help("Requests past their response deadline with nothing sent since, or chased with the next follow-up date come and no answer. Requests you chased after the due date wait under Chased, Waiting until their follow-up date. Days late are business days, the unit the statutes count in.")
            StatCard(
                title: "Due This Week",
                value: "\(metrics.dueThisWeek.count)",
                systemImage: "clock",
                tint: .orange,
                caption: metrics.nextDueDate.map { "Next due \($0.custodianDateText)" } ?? "Nothing due in 7 days"
            )
            .help("Response deadlines falling within the next 7 days.")
            StatCard(
                title: "Follow-Ups Due",
                value: "\(metrics.followUpsDue.count)",
                systemImage: "arrowshape.turn.up.right",
                tint: .purple,
                caption: followUpCaption(metrics)
            )
            .help("Requests whose follow-up date is today or earlier: your turn to chase the agency.")
            StatCard(
                title: "Open Requests",
                value: "\(metrics.openCount)",
                systemImage: "tray",
                tint: .blue,
                caption: metrics.totalCount > 0 ? "of \(metrics.totalCount) total" : nil
            )
            .help("Requests in any open status, from draft through awaiting response.")
        }
    }

    /// Shown when nothing is late, due for a follow-up, unpaid or waiting
    /// for review.
    private func caughtUp(_ metrics: DashboardMetrics) -> some View {
        ContentUnavailableView(
            "All Caught Up",
            systemImage: "checkmark.circle",
            description: Text(metrics.dueThisWeek.isEmpty
                              ? "Nothing is overdue and no follow-ups are due."
                              : "Nothing is overdue and no follow-ups are due. Up Next lists what is coming.")
        )
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var reviewTray: some View {
        let count = documentsToReview.count
        return VStack(alignment: .leading, spacing: 8) {
            DetailSectionHeader(title: "To Review", systemImage: "questionmark.circle")
            Button {
                showDocumentsToReview()
            } label: {
                HStack {
                    Text("\(count) imported document\(count == 1 ? " needs" : "s need") review")
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Show them in Documents")
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    /// Documents, narrowed to Needs Review and nothing else, so the
    /// count matches what the link promised.
    private func showDocumentsToReview() {
        let library = appState.documentLibrary
        library.workspace = nil
        library.category = nil
        library.documentKind = nil
        library.searchText = ""
        library.reviewFilter = .needsReview
        appState.sidebarSelection = .documents
    }

    private func showRequests(_ filter: RequestListFilter) {
        appState.requestFilter = RequestFilter(show: filter)
        appState.sidebarSelection = .allRequests
    }

    // MARK: Stat-card captions

    private func overdueCaption(_ metrics: DashboardMetrics) -> String? {
        guard let days = metrics.oldestOverdueDays, days > 0 else {
            // Past the deadline but no business day elapsed yet (the
            // weekend after a Friday deadline): the badge says the same.
            if metrics.overdue.isEmpty, !metrics.chasedWaiting.isEmpty {
                return "\(metrics.chasedWaiting.count) chased, waiting"
            }
            return metrics.overdue.isEmpty ? "Nothing past due" : "Past due"
        }
        return "Oldest is \(days) business day\(days == 1 ? "" : "s") late"
    }

    private func followUpCaption(_ metrics: DashboardMetrics) -> String {
        guard let longest = metrics.followUpsDue.first else { return "None due today" }
        let days = longest.businessDaysLate
        return days > 0
            ? "Longest waiting \(days) business day\(days == 1 ? "" : "s")"
            : "Due today"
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

/// One titled list on the dashboard: the first `limit` rows on a card,
/// then how many were left out and, when there is one, a way to see all.
private struct DashboardSection<Item: Identifiable, Row: View>: View {
    let title: String
    let systemImage: String
    let items: [Item]
    let limit: Int
    /// What one left-out row is called: "overdue request".
    let noun: String
    var showAll: (() -> Void)?
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        let shown = Array(items.prefix(limit))
        let hidden = items.count - shown.count

        VStack(alignment: .leading, spacing: 8) {
            DetailSectionHeader(title: title, systemImage: systemImage)
            VStack(spacing: 0) {
                ForEach(shown) { item in
                    row(item)
                    if item.id != shown.last?.id || hidden > 0 {
                        Divider()
                    }
                }
                if hidden > 0 {
                    TruncatedListFooter(hidden: hidden, noun: noun, showAll: showAll)
                }
            }
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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

/// A request whose follow-up date has arrived, with how long it has waited.
private struct DashboardFollowUpRow: View {
    @Environment(AppState.self) private var appState

    let entry: FollowUpEntry

    var body: some View {
        Button {
            appState.open(entry.request)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.request.displayTitle)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Text(entry.request.agency?.displayName ?? entry.request.municipality)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                FollowUpBadge(date: entry.date, businessDays: -entry.businessDaysLate)
                StatusBadgeView(statusKey: entry.request.statusKey)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A request with a fee still to pay, and how much.
private struct DashboardFeeRow: View {
    @Environment(AppState.self) private var appState

    let owed: FeeOwed

    var body: some View {
        Button {
            appState.open(owed.request)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(owed.request.displayTitle)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Text(owed.request.agency?.displayName ?? owed.request.municipality)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Text(Formatters.currencyText(owed.amount))
                    .font(.callout)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                StatusBadgeView(statusKey: owed.request.statusKey)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(owed.request.displayTitle), \(Formatters.currencyText(owed.amount)) outstanding")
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
                    appState.requestFilter = RequestFilter(show: .overdue)
                    appState.sidebarSelection = .allRequests
                }
                .buttonStyle(.link)
                .font(.caption)
            }
        }
        .padding(.vertical, 2)
    }
}
