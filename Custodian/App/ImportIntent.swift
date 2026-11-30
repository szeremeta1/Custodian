//
//  ImportIntent.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Shortcuts: "Import into Custodian". A spreadsheet becomes requests;
//  anything else is filed as documents and email, exactly as File →
//  Import… would with nothing changed on the review screens. Each run is
//  one batch in Import History, so it can be reverted.
//

import AppIntents
import Foundation
import SwiftData
import UniformTypeIdentifiers

struct ImportIntoCustodianIntent: AppIntent {
    static let title: LocalizedStringResource = "Import into Custodian"
    static let description = IntentDescription(
        "Brings files into Custodian: a spreadsheet of requests, or documents and email to file on the requests they belong to. Anything Custodian can’t place goes to the Inbox for review."
    )

    @Parameter(title: "Files", supportedContentTypes: [.item])
    var files: [IntentFile]

    @Dependency private var environment: AppEnvironment

    static var parameterSummary: some ParameterSummary {
        Summary("Import \(\.$files) into Custodian")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard !environment.appLock.isLocked else {
            throw ImportIntentError.locked
        }
        // The files arrive as data; they're written to a scratch folder,
        // imported (always copied, since the folder goes away) and removed.
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "CustodianShortcut-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var urls: [URL] = []
        for (index, file) in files.enumerated() {
            let name = MailFile.sanitizedFileName(file.filename.isEmpty ? "File \(index + 1)" : file.filename)
            let url = folder.appending(path: name)
            try file.data.write(to: url)
            urls.append(url)
        }

        let context = environment.modelContainer.mainContext
        let engine = environment.importEngine
        let batch: ImportBatch?
        if urls.count == 1, let url = urls.first, ImportFlowModel.isSpreadsheet(url) {
            let preview = try ImportService.preview(fileURL: url)
            let options = engine.automaticOptions(for: preview, context: context)
            let plan = engine.planRequests(preview: preview, options: options, context: context)
            batch = engine.applyRequests(plan: plan, preview: preview, options: options, workspace: nil,
                                         sourceSummary: url.lastPathComponent, context: context)
        } else {
            batch = await engine.importDocumentsAutomatically(
                urls, options: DocumentImportOptions(readScans: true, storageMode: .copied), context: context
            )
        }
        return .result(value: batch?.countsSummary ?? "Nothing imported")
    }
}

enum ImportIntentError: Error, CustomLocalizedStringResourceConvertible {
    case locked

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .locked: "Custodian is locked. Unlock it and run the shortcut again."
        }
    }
}
