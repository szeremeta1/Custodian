//
//  ReportsView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Report kinds in the content column, a live preview in the detail
//  canvas, and one-click export to CSV, JSON, Markdown, or PDF.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

nonisolated enum ReportKind: String, CaseIterable, Identifiable, Sendable {
    case summary
    case byAgency = "by-agency"
    case fees
    case monthly

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .summary: "Request Summary"
        case .byAgency: "By Agency"
        case .fees: "Fee Ledger"
        case .monthly: "Monthly Activity"
        }
    }

    var systemImage: String {
        switch self {
        case .summary: "doc.text.below.ecg"
        case .byAgency: "building.2"
        case .fees: "dollarsign.circle"
        case .monthly: "calendar"
        }
    }

    var summary: String {
        switch self {
        case .summary: "Every request with status, dates, and outcomes."
        case .byAgency: "Volume, open counts, and response times per agency."
        case .fees: "All fee entries across requests."
        case .monthly: "Requests per month over the trailing year."
        }
    }
}

// MARK: - Content column

struct ReportKindListView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState

        List(selection: $appState.selectedReportKind) {
            ForEach(ReportKind.allCases) { kind in
                VStack(alignment: .leading, spacing: 2) {
                    Label(kind.displayName, systemImage: kind.systemImage)
                        .font(.body.weight(.medium))
                    Text(kind.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 3)
                .tag(kind)
            }
        }
        .listStyle(.inset)
        .navigationTitle("Reports")
    }
}

// MARK: - Detail

struct ReportsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState

    @Query(sort: \RecordsRequest.createdAt, order: .reverse) private var allRequests: [RecordsRequest]
    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]

    @State private var scope = ReportScope.all
    @State private var summarySortOrder = [KeyPathComparator(\RequestSummaryRow.submittedSortKey, order: .reverse)]
    @State private var errorMessage: String?

    private var kind: ReportKind { appState.selectedReportKind ?? .summary }

    /// The scope's requests, archived ones left out as ReportContent
    /// leaves them out, so the header count matches the report.
    private var scopedRequests: [RecordsRequest] {
        let requests = allRequests.unarchived
        return scope == .all ? requests : requests.filter(scope.includes)
    }

    private var scopeName: String {
        scope.displayName
    }

    var body: some View {
        // Built once per update and shared by the preview and the export,
        // so what you see is exactly what you save.
        let requests = scopedRequests
        let report = ReportContent(
            kind: kind,
            requests: requests,
            summaryOrder: summarySortOrder,
            statusCatalog: environment.statusCatalog
        )

        VStack(spacing: 0) {
            HStack {
                Picker("Scope", selection: $scope) {
                    Text(ReportScope.all.displayName).tag(ReportScope.all)
                    if !workspaces.isEmpty {
                        Divider()
                        ForEach(workspaces) { workspace in
                            Text(workspace.displayName).tag(ReportScope.workspace(workspace))
                        }
                        Divider()
                        Text(ReportScope.noWorkspace.displayName).tag(ReportScope.noWorkspace)
                    }
                }
                .frame(maxWidth: 280)
                Spacer()
                Text("\(requests.count) request\(requests.count == 1 ? "" : "s")")
                    .foregroundStyle(.secondary)
            }
            .padding(12)

            Divider()

            if report.isEmpty {
                ContentUnavailableView {
                    Label(report.emptyTitle, systemImage: kind.systemImage)
                } description: {
                    Text(scope == .all
                         ? "Nothing to report yet."
                         : "Nothing to report in \(scopeName). Choose All Workspaces to see everything.")
                }
            } else if kind == .summary {
                // A native table fills the window: resizable, sortable
                // columns, full text in tooltips. Exports follow its order.
                RequestSummaryTable(rows: report.summaryRows, requests: requests, sortOrder: $summarySortOrder)
            } else {
                ScrollView {
                    ReportTableView(table: report.table, rows: report.table.rows.indices)
                        .padding(24)
                        .frame(maxWidth: 760, alignment: .leading)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle(kind.displayName)
        .toolbar {
            ToolbarItem {
                Menu {
                    // The summary report supports every structured format;
                    // the tabular reports are inherently CSV.
                    if kind == .summary {
                        ForEach(ExportFormat.allCases) { format in
                            Button(format.displayName) { export(report, as: format) }
                        }
                    } else {
                        Button(ExportFormat.csv.displayName) { export(report, as: .csv) }
                        Button(ExportFormat.excelCSV.displayName) { export(report, as: .excelCSV) }
                    }
                    Button("PDF") { exportPDF(report) }
                } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                }
                .disabled(report.isEmpty)
                .help(report.isEmpty ? "Nothing to export" : "Export this report")
            }
        }
        .onChange(of: workspaces) {
            // The chosen workspace was deleted: fall back to everything
            // rather than show an empty report with no explanation.
            switch scope {
            case .workspace(let workspace) where !workspaces.contains(workspace):
                scope = .all
            case .noWorkspace where workspaces.isEmpty:
                scope = .all
            default:
                break
            }
        }
        .alert("Export Failed", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Export

    private func export(_ report: ReportContent, as format: ExportFormat) {
        let data: Data
        if kind == .summary {
            do {
                data = try ExportService.data(for: format, requests: report.summaryRequests, statusCatalog: environment.statusCatalog)
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        } else {
            var text = CSV.encode(report.csvRows)
            if format == .excelCSV {
                // UTF-8 BOM so Excel reads accented names correctly.
                text = "\u{FEFF}" + text
            }
            data = Data(text.utf8)
        }
        ExportService.save(
            data: data,
            suggestedName: "Custodian-\(kind.rawValue).\(format.fileExtension)",
            contentType: format.contentType
        )
    }

    private func exportPDF(_ report: ReportContent) {
        let generated = Date.now.formatted(date: .long, time: .shortened)
        let chunks = report.table.pageChunks(rowsPerPage: ReportPDFPage.rowsPerPage)
        let pages = chunks.enumerated().map { index, rows in
            AnyView(
                ReportPDFPage(
                    title: kind.displayName,
                    subtitle: "\(scopeName) · Generated \(generated)",
                    table: report.table,
                    rows: rows,
                    pageNumber: index + 1,
                    pageCount: chunks.count
                )
                // Printed on white paper, whatever the Mac's appearance.
                .environment(\.colorScheme, .light)
            )
        }
        guard let data = PDFRenderer.renderPages(pages) else {
            errorMessage = "The report could not be rendered as a PDF."
            return
        }
        ExportService.save(
            data: data,
            suggestedName: "Custodian-\(kind.rawValue).pdf",
            contentType: .pdf
        )
    }
}

// MARK: - Report content

/// Everything one report shows, built from the requests in scope.
@MainActor
struct ReportContent {
    let kind: ReportKind
    let summaryRows: [RequestSummaryRow]
    /// The requests in the summary table's current order, for export.
    let summaryRequests: [RecordsRequest]
    let table: ReportTable
    let csvRows: [[String]]
    let isEmpty: Bool

    var emptyTitle: String {
        switch kind {
        case .fees: "No Fees Recorded"
        default: "No Requests"
        }
    }

    /// Every report kind is built here, from the requests that aren't
    /// archived.
    init(
        kind: ReportKind,
        requests allRequests: [RecordsRequest],
        summaryOrder: [KeyPathComparator<RequestSummaryRow>],
        statusCatalog: StatusCatalog,
        now: Date = .now
    ) {
        let requests = allRequests.unarchived
        self.kind = kind
        if kind == .summary {
            let rows = RequestSummaryRow.sorted(
                requests.map { RequestSummaryRow(request: $0, statusCatalog: statusCatalog) },
                using: summaryOrder
            )
            let byID = Dictionary(requests.map { ($0.uid, $0) }, uniquingKeysWith: { first, _ in first })
            summaryRows = rows
            summaryRequests = rows.compactMap { byID[$0.id] }
        } else {
            summaryRows = []
            summaryRequests = []
        }

        switch kind {
        case .summary:
            table = ReportTable(
                columns: [
                    ReportColumn("Title"),
                    ReportColumn("Agency", width: 130, alignment: .leading),
                    ReportColumn("Status", width: 90, alignment: .leading),
                    ReportColumn("Submitted", width: 84),
                    ReportColumn("Due", width: 84),
                ],
                rows: summaryRows.map {
                    [$0.title, $0.agency, $0.status, $0.submitted?.custodianDateText ?? "—", $0.due?.custodianDateText ?? "—"]
                }
            )
            csvRows = []
            isEmpty = requests.isEmpty

        case .byAgency:
            let rows = AgencyReportRow.rows(for: requests, statusCatalog: statusCatalog)
            table = ReportTable(
                columns: [
                    ReportColumn("Agency"),
                    ReportColumn("Requests", width: 70),
                    ReportColumn("Open", width: 56),
                    ReportColumn("Avg Response (Calendar Days)", width: 120),
                ],
                rows: rows.map {
                    [
                        $0.name, $0.total.formatted(), $0.open.formatted(),
                        $0.averageDays.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "—",
                    ]
                }
            )
            csvRows = [["Agency", "Requests", "Open", "Avg Response (Calendar Days)"]]
                + rows.map { ["\($0.name)", "\($0.total)", "\($0.open)", $0.averageDays.map(ReportCSV.oneDecimal) ?? ""] }
            isEmpty = rows.isEmpty

        case .fees:
            let entries = FeeLedgerEntry.entries(for: requests)
            let totals = requests.map(\.feeSettlement).reduce(FeeSettlement.zero, +)
            var footnotes = [
                "Paid (net of refunds): \(Formatters.currencyText(totals.paid))",
                "Outstanding: \(Formatters.currencyText(totals.outstanding))",
                "Waived: \(Formatters.currencyText(totals.waived))",
                "Billed: \(Formatters.currencyText(totals.billed))",
            ]
            if entries.contains(where: { !$0.countsTowardTotals }) {
                footnotes.append("Estimates, shown in parentheses, aren't counted.")
            }
            table = ReportTable(
                columns: [
                    ReportColumn("Date", width: 96, alignment: .leading),
                    ReportColumn("Request"),
                    ReportColumn("Type", width: 80, alignment: .leading),
                    ReportColumn("Amount", width: 96),
                ],
                rows: entries.map { entry in
                    let amount = Formatters.currencyText(entry.signedAmount)
                    return [
                        entry.date.custodianDateText,
                        entry.requestTitle,
                        entry.kind.displayName,
                        entry.countsTowardTotals ? amount : "(\(amount))",
                    ]
                },
                footnotes: footnotes
            )
            csvRows = [["Date", "Request", "Request ID", "Agency", "Type", "Amount", "Counted in Totals", "Note"]]
                + entries.map {
                    [
                        ReportCSV.date($0.date), $0.requestTitle, $0.requestUID.uuidString, $0.agency,
                        $0.kind.displayName, ReportCSV.money($0.signedAmount),
                        $0.countsTowardTotals ? "Yes" : "No", $0.note,
                    ]
                }
                + [
                    [],
                    ["Paid (net of refunds)", ReportCSV.money(totals.paid)],
                    ["Outstanding", ReportCSV.money(totals.outstanding)],
                    ["Waived", ReportCSV.money(totals.waived)],
                    ["Billed", ReportCSV.money(totals.billed)],
                ]
            isEmpty = entries.isEmpty

        case .monthly:
            let report = MonthlyReport(requests: requests, now: now)
            table = ReportTable(
                columns: [ReportColumn("Month"), ReportColumn("Requests Filed", width: 110)],
                rows: report.months.map { [$0.month.formatted(.dateTime.month(.wide).year()), $0.count.formatted()] },
                footnotes: [report.exclusionNote].compactMap { $0 }
            )
            csvRows = [["Month", "Requests Filed"]]
                + report.months.map { [ReportCSV.month($0.month), "\($0.count)"] }
                + (report.exclusionNote.map { [[], [$0]] } ?? [])
            isEmpty = requests.isEmpty
        }
    }
}

// MARK: - Request summary table (on screen)

/// One row of the Request Summary, captured as values so the table can
/// sort it with key-path comparators (which must be Sendable, hence
/// nonisolated).
nonisolated struct RequestSummaryRow: Identifiable, Sendable {
    let id: UUID
    let title: String
    let agency: String
    let status: String
    let submitted: Date?
    let due: Date?

    /// Undated rows sort as the oldest submissions…
    var submittedSortKey: Date { submitted ?? .distantPast }
    /// …and as the furthest-off deadlines, so they never lead an
    /// ascending due-date sort.
    var dueSortKey: Date { due ?? .distantFuture }
    var idText: String { id.uuidString }

    /// Sorts by the table's chosen columns, then by title and identity, so
    /// rows that tie (say, filed the same day) keep a fixed order instead
    /// of swapping places on every redraw.
    static func sorted(_ rows: [RequestSummaryRow], using order: [KeyPathComparator<RequestSummaryRow>]) -> [RequestSummaryRow] {
        rows.sorted(using: order + [KeyPathComparator(\.title), KeyPathComparator(\.idText)])
    }

    @MainActor
    init(request: RecordsRequest, statusCatalog: StatusCatalog) {
        id = request.uid
        title = request.displayTitle
        agency = request.agency?.displayName ?? request.municipality
        status = statusCatalog.name(for: request.statusKey)
        submitted = request.submittedAt
        due = request.effectiveDueDate
    }
}

private struct RequestSummaryTable: View {
    @Environment(AppState.self) private var appState
    let rows: [RequestSummaryRow]
    let requests: [RecordsRequest]
    @Binding var sortOrder: [KeyPathComparator<RequestSummaryRow>]

    @State private var selection = Set<RequestSummaryRow.ID>()

    var body: some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Title", value: \.title) { row in
                Text(row.title)
                    .lineLimit(1)
                    .help(row.title)
            }
            .width(min: 160, ideal: 340)
            TableColumn("Agency", value: \.agency) { row in
                Text(row.agency)
                    .lineLimit(1)
                    .help(row.agency)
            }
            .width(min: 120, ideal: 220)
            TableColumn("Status", value: \.status) { row in
                Text(row.status)
                    .lineLimit(1)
                    .help(row.status)
            }
            .width(min: 90, ideal: 130)
            TableColumn("Submitted", value: \.submittedSortKey) { row in
                Text(row.submitted?.custodianDateText ?? "—")
                    .monospacedDigit()
                    .foregroundStyle(row.submitted == nil ? .secondary : .primary)
            }
            .width(min: 90, ideal: 110)
            TableColumn("Due", value: \.dueSortKey) { row in
                Text(row.due?.custodianDateText ?? "—")
                    .monospacedDigit()
                    .foregroundStyle(row.due == nil ? .secondary : .primary)
            }
            .width(min: 90, ideal: 110)
        }
        .contextMenu(forSelectionType: RequestSummaryRow.ID.self) { ids in
            if ids.count == 1 {
                Button("Open Request") { open(ids) }
            }
        } primaryAction: { ids in
            open(ids)
        }
    }

    private func open(_ ids: Set<RequestSummaryRow.ID>) {
        guard let id = ids.first, let request = requests.first(where: { $0.uid == id }) else { return }
        appState.open(request)
    }
}

// MARK: - Report tables (preview and PDF)

struct ReportColumn {
    let title: String
    /// Nil: takes the remaining width (one per table, the main text).
    let width: CGFloat?
    let alignment: Alignment

    init(_ title: String, width: CGFloat? = nil, alignment: Alignment? = nil) {
        self.title = title
        self.width = width
        self.alignment = alignment ?? (width == nil ? .leading : .trailing)
    }
}

struct ReportTable {
    let columns: [ReportColumn]
    let rows: [[String]]
    var footnotes: [String] = []

    /// Row ranges for each printed page; always at least one page so an
    /// empty table still prints its header.
    func pageChunks(rowsPerPage: Int) -> [Range<Int>] {
        guard !rows.isEmpty else { return [0..<0] }
        return stride(from: 0, to: rows.count, by: rowsPerPage).map {
            $0..<min($0 + rowsPerPage, rows.count)
        }
    }
}

private struct ReportTableView: View {
    let table: ReportTable
    let rows: Range<Int>
    var showsFootnotes = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                ReportRowView(columns: table.columns, values: table.columns.map(\.title), isHeader: true)
                ForEach(rows, id: \.self) { index in
                    ReportRowView(columns: table.columns, values: table.rows[index], isHeader: false)
                    if index != rows.upperBound - 1 {
                        Divider()
                    }
                }
            }
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            if showsFootnotes, !table.footnotes.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(table.footnotes, id: \.self) { line in
                        Text(line)
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
            }
        }
    }
}

private struct ReportRowView: View {
    let columns: [ReportColumn]
    let values: [String]
    let isHeader: Bool

    var body: some View {
        HStack(spacing: 12) {
            ForEach(Array(columns.enumerated()), id: \.offset) { index, column in
                let value = index < values.count ? values[index] : ""
                Text(value)
                    .font(isHeader ? .caption.weight(.semibold) : .callout)
                    .foregroundStyle(isHeader ? .secondary : .primary)
                    .monospacedDigit()
                    .lineLimit(isHeader ? 2 : 1)
                    .truncationMode(.middle)
                    .multilineTextAlignment(column.alignment == .leading ? .leading : .trailing)
                    .help(value)
                    .frame(width: column.width, alignment: column.alignment)
                    .frame(maxWidth: column.width == nil ? .infinity : nil, alignment: column.alignment)
                    .layoutPriority(column.width == nil ? 1 : 0)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, isHeader ? 8 : 7)
        .background(isHeader ? AnyShapeStyle(HierarchicalShapeStyle.quaternary.opacity(0.5)) : AnyShapeStyle(Color.clear))
        .accessibilityElement(children: .combine)
    }
}

/// One printed US Letter page of a report.
private struct ReportPDFPage: View {
    /// Rows that fit under the title block on a Letter page with
    /// half-inch margins, leaving room for footnotes on the last page.
    static let rowsPerPage = 18

    let title: String
    let subtitle: String
    let table: ReportTable
    let rows: Range<Int>
    let pageNumber: Int
    let pageCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title2.weight(.semibold))
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ReportTableView(table: table, rows: rows, showsFootnotes: pageNumber == pageCount)
            Spacer(minLength: 0)
            Text("Page \(pageNumber) of \(pageCount)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(36)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.white)
    }
}
