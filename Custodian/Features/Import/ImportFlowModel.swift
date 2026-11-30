//
//  ImportFlowModel.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  State of the Import window: which step is showing, the spreadsheet or
//  documents being brought in, and the user's choices so far. The views
//  read and set this; ImportEngine does the work.
//

import Foundation
import Observation
import SwiftData
import UniformTypeIdentifiers

@MainActor
@Observable
final class ImportFlowModel {
    enum Step: Equatable {
        case choose
        case pasteTable
        case requestColumns
        case requestValues
        case requestReview
        case documentsScanning
        case documentsReview
        case documentsFiling
        case finished
    }

    var step: Step = .choose
    var errorMessage: String?

    // Requests
    var sourceName = ""
    var preview: ImportPreview?
    var options = RequestImportOptions(mapping: ImportMapping())
    var agencySuggestions: [AgencySuggestion] = []
    var statusSuggestions: [(text: String, count: Int, key: String?)] = []
    var plan: RequestImportPlan?
    var decisions: [Int: RequestRowDecision] = [:]
    var workspace: Workspace?
    var pastedText = ""

    // Documents
    var documents = DocumentImportProgress()

    /// What finished, for the last step.
    var finishedBatch: ImportBatch?

    let engine: ImportEngine

    init(engine: ImportEngine) {
        self.engine = engine
    }

    static let spreadsheetTypes: [UTType] = [
        .commaSeparatedText, .tabSeparatedText, .json, .plainText,
        UTType(filenameExtension: "xlsx") ?? .data,
    ]

    /// True for files that hold rows of requests rather than documents.
    static func isSpreadsheet(_ url: URL) -> Bool {
        ["csv", "tsv", "xlsx", "json"].contains(url.pathExtension.lowercased())
    }

    // MARK: Starting

    /// Routes dropped or chosen files: a single spreadsheet starts a
    /// request import, anything else a document import.
    func start(with urls: [URL], context: ModelContext) {
        if urls.count == 1, let url = urls.first, Self.isSpreadsheet(url) {
            loadSpreadsheet(url, context: context)
        } else if !urls.isEmpty {
            scanDocuments(urls, context: context)
        }
    }

    func loadSpreadsheet(_ url: URL, context: ModelContext) {
        do {
            let preview = try ImportService.preview(fileURL: url)
            begin(preview, name: url.lastPathComponent, context: context)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadPastedTable(context: ModelContext) {
        do {
            let preview = try ImportService.preview(pastedText: pastedText)
            begin(preview, name: "Pasted table", context: context)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func begin(_ preview: ImportPreview, name: String, context: ModelContext) {
        self.preview = preview
        sourceName = name
        options = engine.automaticOptions(for: preview, context: context)
        decisions = [:]
        refreshSuggestions(context: context)
        step = .requestColumns
    }

    // MARK: Requests

    /// Recomputes agency and status suggestions after the columns change,
    /// keeping choices the user already made.
    func refreshSuggestions(context: ModelContext) {
        guard let preview else { return }
        let names = engine.agencyNames(context: context)
        agencySuggestions = RequestImportPlanner.agencySuggestions(preview: preview, mapping: options.mapping, existingAgencyNames: names)
        for (written, resolution) in RequestImportPlanner.defaultAgencyResolutions(agencySuggestions) where options.agencies[written] == nil {
            options.agencies[written] = resolution
        }
        statusSuggestions = RequestImportPlanner.statusSuggestions(preview: preview, mapping: options.mapping,
                                                                   catalog: engine.statusCatalogPairs)
        for entry in statusSuggestions {
            let key = StatusMapper.normalized(entry.text)
            if options.statusKeys[key] == nil, let suggested = entry.key { options.statusKeys[key] = suggested }
        }
    }

    /// The dry run, recomputed whenever a choice changes.
    func replan(context: ModelContext) {
        guard let preview else { return }
        plan = engine.planRequests(preview: preview, options: options, context: context)
    }

    var counts: RequestImportCounts { plan?.counts(decisions: decisions) ?? RequestImportCounts() }

    func importRequests(context: ModelContext) {
        guard let preview, let plan else { return }
        engine.rememberMapping(options.mapping, for: preview.headers)
        let batch = engine.applyRequests(plan: plan, decisions: decisions, preview: preview, options: options,
                                         workspace: workspace, sourceSummary: sourceName, context: context)
        engine.registerUndo(for: batch, context: context)
        finishedBatch = batch
        step = .finished
    }

    // MARK: Documents

    func scanDocuments(_ urls: [URL], options: DocumentImportOptions? = nil, context: ModelContext) {
        let progress = DocumentImportProgress()
        progress.options = options ?? DocumentImportOptions(storageMode: engine.settings.attachmentStorageMode)
        documents = progress
        step = .documentsScanning
        let engine = engine
        progress.task = Task {
            let plan = await engine.planDocuments(urls, options: progress.options, progress: progress, context: context)
            if plan != nil { self.step = .documentsReview } else { self.step = .choose }
        }
    }

    /// Scans again with new options (reading scans changes the matches).
    func rescan(context: ModelContext) {
        guard let plan = documents.plan else { return }
        let urls = plan.rootBookmarks.compactMap { data -> URL? in
            var stale = false
            return try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale)
        }
        scanDocuments(urls, options: documents.options, context: context)
    }

    func fileDocuments(context: ModelContext) {
        guard let plan = documents.plan else { return }
        let progress = documents
        let engine = engine
        step = .documentsFiling
        progress.task = Task {
            let batch = await engine.importDocuments(plan: plan, decisions: progress.decisions, options: progress.options,
                                                     progress: progress, context: context)
            engine.registerUndo(for: batch, context: context)
            self.finishedBatch = batch
            self.step = .finished
        }
    }

    /// Carries on an import a quit interrupted.
    func resume(_ batch: ImportBatch, context: ModelContext) {
        let progress = DocumentImportProgress()
        documents = progress
        step = .documentsFiling
        let engine = engine
        progress.task = Task {
            await engine.resume(batch, progress: progress, context: context)
            engine.registerUndo(for: batch, context: context)
            self.finishedBatch = batch
            self.step = .finished
        }
    }
}
