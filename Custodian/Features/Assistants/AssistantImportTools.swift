//
//  AssistantImportTools.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Imports for assistants: plan_import (the dry run), import_requests and
//  bulk_attach. They go through the same ImportEngine as File → Import…,
//  so an assistant gets the same column guessing, dedupe, matching and
//  Inbox, and each import is one batch in Import History that Undo in
//  Assistant Activity (or Revert there) takes back whole. Rows that only
//  look like an existing request, and documents with no good match, are
//  never guessed: they're skipped or left in the Inbox for the user.
//

import Foundation
import SwiftData

extension CustodianAssistantToolbox {
    /// The most files one bulk_attach or plan_import call takes.
    static let maximumImportFiles = 200
    /// The most bytes one bulk_attach or plan_import call takes in all.
    static let maximumImportBytes: Int64 = 1_000_000_000

    // MARK: Inputs

    /// The table from `table` (CSV, TSV or a JSON array), or a .csv, .tsv,
    /// .xlsx or .json file from `content_base64` with `file_name` or from
    /// `path` (which the helper turns into those).
    func importTable(_ arguments: AssistantArguments) throws -> (preview: ImportPreview, name: String) {
        do {
            if let upload = try finishedUpload(arguments) {
                guard let data = try? Data(contentsOf: upload.url, options: .mappedIfSafe) else {
                    throw AssistantToolError(code: "failed", message: "Custodian couldn't read the upload.")
                }
                return (try tablePreview(data, fileName: upload.fileName), upload.fileName)
            }
            if let path = try arguments.string("path") {
                let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
                guard let data = try? Data(contentsOf: url) else {
                    throw AssistantToolError.invalid("Couldn't read \(path). Send its contents as content_base64 with file_name instead.")
                }
                return (try tablePreview(data, fileName: url.lastPathComponent), url.lastPathComponent)
            }
            if let text = try arguments.string("table") {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.hasPrefix("[") {
                    return (try ImportService.preview(jsonData: Data(trimmed.utf8)), "Table from an assistant")
                }
                return (try ImportService.preview(pastedText: text), "Table from an assistant")
            }
            if let encoded = try arguments.string("content_base64") {
                guard let data = Data(base64Encoded: encoded, options: .ignoreUnknownCharacters), !data.isEmpty else {
                    throw AssistantToolError.invalid("content_base64 is empty or isn't valid base64.")
                }
                let name = (try arguments.string("file_name")).map { ($0 as NSString).lastPathComponent } ?? ""
                return (try tablePreview(data, fileName: name), name)
            }
        } catch let error as AssistantToolError {
            throw error
        } catch {
            throw AssistantToolError.invalid("Couldn't read the table: \(error.localizedDescription)")
        }
        throw AssistantToolError.invalid("Give table (CSV, TSV or a JSON array of objects), path, upload_id, or content_base64 with file_name.")
    }

    private func tablePreview(_ data: Data, fileName: String) throws -> ImportPreview {
        switch (fileName as NSString).pathExtension.lowercased() {
        case "xlsx": try ImportService.preview(xlsxData: data)
        case "json": try ImportService.preview(jsonData: data)
        case "tsv", "tab": try ImportService.preview(pastedText: String(decoding: data, as: UTF8.self))
        case "csv", "txt": try ImportService.preview(csvData: data)
        default: throw AssistantToolError.invalid("The file's name must end in .csv, .tsv, .xlsx or .json.")
        }
    }

    /// `files`: objects with `upload_id` (a finished upload), or
    /// `content_base64` and `file_name` (or `path`, which the helper
    /// turns into an upload), gathered in a scratch folder so the engine
    /// can read them like files the user chose. Uploads are copied (a
    /// clone, on APFS), so a dry run leaves them for the real import.
    func importFiles(_ arguments: AssistantArguments) throws -> (folder: URL, urls: [URL]) {
        guard let entries = arguments.json["files"]?.arrayValue, !entries.isEmpty else {
            throw AssistantToolError.invalid("files must be a non-empty array of {upload_id} or {content_base64, file_name} (or {path}).")
        }
        guard entries.count <= Self.maximumImportFiles else {
            throw AssistantToolError.invalid("At most \(Self.maximumImportFiles) files a call; send the rest in another call.")
        }
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "CustodianAssistantImport-\(UUID().uuidString)", directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var urls: [URL] = []
            var used = Set<String>()
            var total: Int64 = 0
            for (index, entry) in entries.enumerated() {
                let file = try importFile(entry, index: index)
                total += file.bytes
                guard total <= Self.maximumImportBytes else {
                    throw AssistantToolError.invalid("The files come to more than \(AssistantUploadStore.text(Self.maximumImportBytes)) in all; send fewer at a time.")
                }
                var name = MailFile.sanitizedFileName(file.name.isEmpty ? "File \(index + 1)" : file.name)
                if !used.insert(name.lowercased()).inserted { name = "\(index + 1) \(name)" }
                let url = folder.appending(path: name)
                switch file.source {
                case .data(let data): try data.write(to: url)
                case .file(let source): try FileManager.default.copyItem(at: source, to: url)
                }
                urls.append(url)
            }
            return (folder, urls)
        } catch let error as AssistantToolError {
            try? FileManager.default.removeItem(at: folder)
            throw error
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw AssistantToolError(code: "failed", message: "Custodian couldn't stage the files: \(error.localizedDescription)")
        }
    }

    private enum StagedSource {
        case data(Data)
        case file(URL)
    }

    private func importFile(_ entry: JSONValue, index: Int) throws -> (name: String, bytes: Int64, source: StagedSource) {
        if let id = entry["upload_id"]?.stringValue {
            let upload = try uploads.finished(id)
            return (upload.fileName, upload.bytes, .file(upload.url))
        }
        if let encoded = entry["content_base64"]?.stringValue {
            guard let data = Data(base64Encoded: encoded, options: .ignoreUnknownCharacters), !data.isEmpty else {
                throw AssistantToolError.invalid("files[\(index)].content_base64 is empty or isn't valid base64.")
            }
            let name = (entry["file_name"]?.stringValue).map { ($0 as NSString).lastPathComponent } ?? ""
            guard !name.isEmpty, name != ".", name != ".." else {
                throw AssistantToolError.invalid("files[\(index)].file_name is required, with its extension (\"letter.pdf\").")
            }
            guard data.count <= Self.maximumFileBytes else {
                throw AssistantToolError.invalid("files[\(index)] is over \(AssistantUploadStore.text(Int64(Self.maximumFileBytes))).")
            }
            return (name, Int64(data.count), .data(data))
        }
        if let path = entry["path"]?.stringValue {
            let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
            guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  FileManager.default.isReadableFile(atPath: url.path) else {
                throw AssistantToolError.invalid("Couldn't read \(path). Upload it (begin_upload) and pass upload_id instead.")
            }
            guard size <= Self.maximumFileBytes else {
                throw AssistantToolError.invalid("\(url.lastPathComponent) is over \(AssistantUploadStore.text(Int64(Self.maximumFileBytes))).")
            }
            return (url.lastPathComponent, Int64(size), .file(url))
        }
        throw AssistantToolError.invalid("files[\(index)] needs upload_id, or content_base64 and file_name, or path.")
    }

    /// The uploads `files` named, to let go of once an import used them.
    func uploadIDs(inFiles arguments: AssistantArguments) -> [String] {
        (arguments.json["files"]?.arrayValue ?? []).compactMap { $0["upload_id"]?.stringValue }
    }

    /// Bulk imports match against every request, so they need every workspace.
    private func requireWholeLibrary(_ scope: AssistantScope, _ tool: String) throws {
        guard scope.policy.allowedWorkspaceIDs == nil else {
            throw AssistantToolError.outOfScope("\(tool) needs access to every workspace, because it matches against the whole library. Ask the user to allow all workspaces in Settings → Assistants, or use create_request and attach_file instead.")
        }
    }

    // MARK: plan_import

    func planImport(_ arguments: AssistantArguments, _ scope: AssistantScope) async throws -> AssistantReadOutcome {
        try requireWholeLibrary(scope, "plan_import")
        if arguments.has("files") {
            let staged = try importFiles(arguments)
            defer { try? FileManager.default.removeItem(at: staged.folder) }
            let options = DocumentImportOptions(readScans: try arguments.bool("read_scans") ?? false, storageMode: .copied)
            guard let plan = await importEngine.planDocuments(staged.urls, options: options, progress: DocumentImportProgress(), context: context) else {
                throw AssistantToolError(code: "failed", message: "Custodian couldn't read those files.")
            }
            let counts = plan.counts(decisions: DocumentImportDecisions())
            return AssistantReadOutcome(
                result: ["kind": "documents", "counts": documentCounts(counts), "files": .array(plan.items.map { documentRow($0, plan: plan) })],
                summary: "Planned importing \(plan.items.count) \(plan.items.count == 1 ? "file" : "files") (nothing written)",
                request: nil
            )
        }
        let table = try importTable(arguments)
        let options = importEngine.automaticOptions(for: table.preview, context: context)
        let plan = importEngine.planRequests(preview: table.preview, options: options, context: context)
        let counts = plan.counts(decisions: [:])
        return AssistantReadOutcome(
            result: [
                "kind": "requests",
                "columns": .object(Dictionary(uniqueKeysWithValues: options.mapping.columns.map { ($0.key.displayName, JSONValue.string(table.preview.headers[$0.value])) })),
                "counts": ["add": .number(Double(counts.add)), "update": .number(Double(counts.update)),
                           "skip": .number(Double(counts.skip)), "needs_review": .number(Double(counts.needsReview))],
                "rows": .array(plan.rows.map(requestRow)),
            ],
            summary: "Planned importing \(table.preview.rows.count) \(table.preview.rows.count == 1 ? "row" : "rows") (nothing written)",
            request: nil
        )
    }

    private func requestRow(_ row: PlannedRequestRow) -> JSONValue {
        let action: String = switch row.suggestion {
        case .add: "add"
        case .merge: "update"
        case .skip: "skip"
        case .review: "needs_review"
        }
        return [
            "row": .number(Double(row.sheetRowNumber)),
            "title": untrusted(row.values.title),
            "agency": untrusted(row.values.agencyName),
            "action": .string(action),
            "reason": .string(row.reason),
        ]
    }

    private func documentRow(_ item: DocumentImportItem, plan: DocumentImportPlan) -> JSONValue {
        let placement: JSONValue = switch plan.placement(of: item, decisions: DocumentImportDecisions()) {
        case .request(let uid): .string(uid.uuidString)
        case .inbox: "inbox"
        case .skip: "skip"
        }
        return [
            "file": untrusted(item.fileName),
            "kind": .string(item.kind.displayName),
            "request": placement,
            "confidence": .number((item.match.score * 100).rounded() / 100),
            "reason": .string(item.duplicateOf.map { "Already in Custodian (\($0))." } ?? item.problem ?? item.match.reason),
            "suggestions": .array(item.suggestions.map { .string($0.description) }),
        ]
    }

    private func documentCounts(_ counts: DocumentImportCounts) -> JSONValue {
        [
            "filed": .number(Double(counts.filed)), "needs_review": .number(Double(counts.needsReview)),
            "inbox": .number(Double(counts.inbox)), "duplicates": .number(Double(counts.duplicates)),
            "unreadable": .number(Double(counts.problems)),
        ]
    }

    // MARK: import_requests

    func prepareImportRequests(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireWholeLibrary(scope, "import_requests")
        let table = try importTable(arguments)
        let tableUpload = try arguments.string("upload_id")
        let workspace = try arguments.string("workspace").map { try resolveWorkspace($0, scope) }
        let options = importEngine.automaticOptions(for: table.preview, context: context)
        let plan = importEngine.planRequests(preview: table.preview, options: options, context: context)
        let counts = plan.counts(decisions: [:])
        guard counts.add + counts.update > 0 else {
            throw AssistantToolError.invalid("Nothing to import: every row is already in Custodian, empty, or needs the user to decide. Run plan_import to see why.")
        }
        let preview = [
            AssistantChange(field: "requests", before: "", after: "\(counts.add) new, \(counts.update) updated"),
            AssistantChange(field: "left for the user", before: "", after: "\(counts.skip) skipped, \(counts.needsReview) to review"),
        ]
        return AssistantPreparedChange(request: nil, summary: "Import \(counts.add + counts.update) requests from “\(table.name)”",
                                       preview: preview, importsBatch: true) { [self] in
            let batch = importEngine.applyRequests(plan: plan, preview: table.preview, options: options, workspace: workspace,
                                                   sourceSummary: table.name, context: context)
            if let tableUpload { uploads.cancel(tableUpload) }
            return (importResult(batch, extra: ["rows_for_the_user": .array(plan.rows.filter {
                if case .review = $0.suggestion { true } else { false }
            }.map(requestRow))]), nil)
        }
    }

    // MARK: bulk_attach

    func prepareBulkAttach(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireWholeLibrary(scope, "bulk_attach")
        let staged = try importFiles(arguments)
        let usedUploads = uploadIDs(inFiles: arguments)
        let readScans = try arguments.bool("read_scans") ?? false
        let preview = [AssistantChange(field: "documents", before: "", after: staged.urls.map(\.lastPathComponent).joined(separator: ", "))]
        let count = staged.urls.count
        return AssistantPreparedChange(request: nil, summary: "Import \(count) \(count == 1 ? "file" : "files") and file each on its request",
                                       preview: preview, importsBatch: true) { [self] in
            defer { try? FileManager.default.removeItem(at: staged.folder) }
            guard let batch = await importEngine.importDocumentsAutomatically(
                staged.urls, options: DocumentImportOptions(readScans: readScans, storageMode: .copied), context: context
            ) else {
                throw AssistantToolError(code: "failed", message: "Custodian couldn't read those files.")
            }
            usedUploads.forEach(uploads.cancel)
            return (importResult(batch), nil)
        }
    }

    private func importResult(_ batch: ImportBatch, extra: [String: JSONValue] = [:]) -> JSONValue {
        var object = extra
        object["import_id"] = .string(batch.uid.uuidString)
        object["summary"] = .string(batch.countsSummary)
        object["needs_review"] = .number(Double(batch.needsReview))
        object["failures"] = untrusted(batch.failureLog)
        object["review"] = "Documents Custodian wasn't sure of are marked Needs Review, and ones it couldn't place are in the Inbox, for the user to file in Documents."
        return .object(object)
    }

    // MARK: Undo

    /// Why an assistant's import can't be taken back, or nil when it can.
    func importUndoBlocker(_ batchID: UUID) -> String? {
        guard let batch = importEngine.batch(withID: batchID, context: context) else { return "The import is gone." }
        return batch.state == .reverted ? "The import was already reverted in Import History." : nil
    }

    func revertImport(_ batchID: UUID) async throws {
        guard let batch = importEngine.batch(withID: batchID, context: context) else {
            throw AssistantToolError.notFound("The import is gone.")
        }
        await importEngine.revert(batch, context: context)
    }
}
