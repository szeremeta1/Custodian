//
//  BatchOverviewView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A batch's own page, shown while none of its requests is selected: how
//  far it has got, then a grid with one line per agency (who was sent
//  it, who answered, what they released and what they charged). Every
//  figure comes from RequestBatchService; every change goes through
//  RequestWorkflowService.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct BatchOverviewView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query private var templates: [RequestTemplate]

    let batch: RequestBatch

    @State private var sheet: BatchSheet?
    @State private var isConfirmingRemoval = false
    @State private var exportMessage: String?

    var body: some View {
        let rows = environment.batches.rows(for: batch)
        let progress = BatchProgress(rows: rows)

        VStack(alignment: .leading, spacing: 16) {
            BatchHeaderView(batch: batch, progress: progress)
                .padding([.horizontal, .top], 20)
            if rows.isEmpty {
                ContentUnavailableView {
                    Label("No Requests in This Batch", systemImage: SidebarItem.batchSystemImage)
                } description: {
                    Text("Add agencies to draft a request for each of them.")
                } actions: {
                    Button("Add Agencies…") { sheet = .addAgencies }
                }
            } else {
                BatchGridTable(rows: rows, onOpen: open)
            }
        }
        .navigationTitle(batch.displayName)
        .navigationSubtitle(progress.summary)
        .toolbar { toolbarContent(progress: progress) }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .submit: BatchSubmitSheet(batch: batch)
            case .addAgencies: BatchAddAgenciesSheet(batch: batch)
            case .edit: BatchEditSheet(batch: batch)
            }
        }
        .confirmationDialog("Remove the batch “\(batch.displayName)”?", isPresented: $isConfirmingRemoval) {
            Button("Remove Batch", role: .destructive) { removeBatch() }
        } message: {
            Text("Only the grouping is removed. Its \(batch.requestList.count) request\(batch.requestList.count == 1 ? "" : "s") stay in your library, unchanged.")
        }
        .alert(
            "Batch Letters",
            isPresented: Binding(get: { exportMessage != nil }, set: { if !$0 { exportMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(exportMessage ?? "")
        }
    }

    @ToolbarContentBuilder
    private func toolbarContent(progress: BatchProgress) -> some ToolbarContent {
        ToolbarItem {
            Button {
                sheet = .submit
            } label: {
                Label("Mark Batch Submitted", systemImage: "paperplane")
            }
            .disabled(progress.notFiledCount == 0)
            .help("Mark every unfiled request in this batch submitted")
        }
        ToolbarItem {
            Button {
                sheet = .addAgencies
            } label: {
                Label("Add Agencies", systemImage: "plus")
            }
            .help("Send this request to more agencies")
        }
        ToolbarItem {
            Menu {
                Button("Save Letters…") { saveLetters() }
                Button("Export Progress…") { exportProgress() }
                Divider()
                Button("Edit Batch…") { sheet = .edit }
                Button("Remove Batch…", role: .destructive) { isConfirmingRemoval = true }
            } label: {
                Label("Batch Actions", systemImage: "ellipsis.circle")
            }
            .help("Letters, export and batch settings")
        }
    }

    /// Opens one of the batch's requests. The list beside the grid shows
    /// it selected; an archived one opens in the Archive, where it lives.
    private func open(_ row: BatchRow) {
        guard let request = batch.requestList.first(where: { $0.uid == row.requestUID }) else { return }
        if request.isArchived {
            appState.open(request)
        } else {
            appState.selectedRequest = request
        }
    }

    private func removeBatch() {
        appState.sidebarSelection = .allRequests
        environment.workflow.deleteBatch(batch, context: modelContext)
    }

    private func exportProgress() {
        ExportService.save(
            data: environment.batches.csvData(for: batch),
            suggestedName: RequestBatchService.fileName(referenceNumber: "", agencyName: batch.displayName) + ".csv",
            contentType: .commaSeparatedText
        )
    }

    /// One PDF per agency into a folder the user picks.
    private func saveLetters() {
        let letters = environment.batches.letters(for: batch, templates: templates)
        guard !letters.isEmpty else {
            exportMessage = "No request-letter template fits these requests. Add one in Letters."
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Save Letters"
        panel.message = "Choose a folder for the \(letters.count) letter\(letters.count == 1 ? "" : "s")"
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        do {
            let written = try environment.batches.writeLetters(letters, to: folder)
            NSWorkspace.shared.activateFileViewerSelecting(written)
        } catch {
            exportMessage = error.localizedDescription
        }
    }
}

/// The sheets the batch page opens.
private enum BatchSheet: String, Identifiable {
    case submit, addAgencies, edit
    var id: String { rawValue }
}

// MARK: - Header

/// The batch's name and note, a progress bar of resolved requests, and
/// the batch's totals.
private struct BatchHeaderView: View {
    let batch: RequestBatch
    let progress: BatchProgress

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(batch.displayName)
                    .font(.title2.weight(.semibold))
                    .lineLimit(2)
                if !batch.note.isEmpty {
                    Text(batch.note)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }

            ProgressView(value: progress.resolvedShare) {
                Text("\(progress.resolvedCount) of \(progress.requestCount) resolved")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .accessibilityValue("\(progress.resolvedCount) of \(progress.requestCount) requests resolved")

            BadgeFlowLayout {
                BatchFigure(title: "Filed", value: "\(progress.filedCount) of \(progress.requestCount)", systemImage: "paperplane")
                BatchFigure(title: "Answered", value: "\(progress.answeredCount)", systemImage: "tray.and.arrow.down")
                BatchFigure(
                    title: "Overdue", value: "\(progress.overdueCount)",
                    systemImage: BatchStage.overdue.systemImage, isAlert: progress.overdueCount > 0
                )
                BatchFigure(title: "Pages", value: pagesText, systemImage: "doc.on.doc")
                BatchFigure(title: "Fees", value: feesText, systemImage: "dollarsign.circle")
            }
        }
    }

    private var pagesText: String {
        let pages = progress.pages
        guard pages.pageCount > 0 else { return "None recorded" }
        let released = pages.releasedInFull + pages.releasedInPart
        return "\(released) released, \(pages.withheld) withheld"
    }

    private var feesText: String {
        let fees = progress.fees
        guard fees.billed > 0 else { return "None charged" }
        let charged = fees.billed.formatted(.currency(code: "USD"))
        guard fees.outstanding > 0 else { return "\(charged) charged" }
        return "\(charged) charged, \(fees.outstanding.formatted(.currency(code: "USD"))) owed"
    }
}

/// One labelled figure in the batch header.
private struct BatchFigure: View {
    let title: String
    let value: String
    let systemImage: String
    var isAlert = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .foregroundStyle(isAlert ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(.secondary)
            Text(value)
                .fontWeight(.medium)
                .monospacedDigit()
        }
        .font(.callout)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
