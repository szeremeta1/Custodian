//
//  ImportSheet.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  File → Import…: one sheet for every kind of import. Requests go
//  columns → values → review; documents go scanning → review → filing.
//  Nothing is written until the last button of either path.
//

import SwiftData
import SwiftUI

struct ImportSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    /// Files to start with (dropped on the window or the Dock icon).
    var initialURLs: [URL] = []
    /// An interrupted import to carry on instead.
    var resuming: ImportBatch?

    @State private var model: ImportFlowModel?

    var body: some View {
        Group {
            if let model {
                ImportFlowView(model: model, close: close)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 620, idealWidth: 760, minHeight: 460, idealHeight: 620)
        .task {
            guard model == nil else { return }
            let model = ImportFlowModel(engine: environment.importEngine)
            self.model = model
            if let resuming {
                model.resume(resuming, context: modelContext)
            } else if !initialURLs.isEmpty {
                model.start(with: initialURLs, context: modelContext)
            }
            #if DEBUG
            await DemoLibrary.advanceImport(model, context: modelContext)
            #endif
        }
    }

    private func close() {
        model?.documents.cancel()
        dismiss()
    }
}

/// The steps, a footer of buttons, and the error alert.
private struct ImportFlowView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var model: ImportFlowModel
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ImportStepContent(model: model, close: close)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            ImportFooter(model: model, close: close)
                .padding(12)
        }
        .alert(
            "Couldn’t Read That",
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
        ) {
            Button("OK") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

private struct ImportStepContent: View {
    @Bindable var model: ImportFlowModel
    let close: () -> Void

    var body: some View {
        switch model.step {
        case .choose: ImportChooserView(model: model)
        case .pasteTable: PasteTableView(model: model)
        case .requestColumns: RequestColumnsView(model: model)
        case .requestValues: RequestValuesView(model: model)
        case .requestReview: RequestReviewView(model: model)
        case .documentsScanning, .documentsFiling: DocumentProgressView(progress: model.documents, isFiling: model.step == .documentsFiling)
        case .documentsReview: DocumentReviewView(model: model)
        case .finished: ImportFinishedView(batch: model.finishedBatch, close: close)
        }
    }
}

private struct ImportFooter: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var model: ImportFlowModel
    let close: () -> Void

    var body: some View {
        HStack {
            if model.step != .finished {
                Button("Cancel", role: .cancel, action: close)
                    .keyboardShortcut(.cancelAction)
            }
            Spacer()
            switch model.step {
            case .choose, .documentsScanning, .documentsFiling:
                EmptyView()
            case .pasteTable:
                Button("Back") { model.step = .choose }
                Button("Continue") { model.loadPastedTable(context: modelContext) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            case .requestColumns:
                Button("Back") { model.step = .choose }
                Button("Continue") {
                    model.refreshSuggestions(context: modelContext)
                    model.step = .requestValues
                }
                .keyboardShortcut(.defaultAction)
                .disabled(model.options.mapping.columns[.title] == nil)
            case .requestValues:
                Button("Back") { model.step = .requestColumns }
                Button("Review") {
                    model.replan(context: modelContext)
                    model.step = .requestReview
                }
                .keyboardShortcut(.defaultAction)
            case .requestReview:
                Button("Back") { model.step = .requestValues }
                Button(importTitle) { model.importRequests(context: modelContext) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.counts.add + model.counts.update == 0)
            case .documentsReview:
                let counts = model.documents.plan?.counts(decisions: model.documents.decisions) ?? DocumentImportCounts()
                Button(counts.toImport == 1 ? "Import 1 Document" : "Import \(counts.toImport) Documents") {
                    model.fileDocuments(context: modelContext)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(counts.toImport == 0)
            case .finished:
                Button("Done", action: close)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var importTitle: String {
        let total = model.counts.add + model.counts.update
        return total == 1 ? "Import 1 Request" : "Import \(total) Requests"
    }
}
