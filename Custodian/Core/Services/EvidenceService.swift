//
//  EvidenceService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Gathers what an evidence package needs from a request (on the main
//  actor, as values), has `EvidencePackage` write it off the main
//  thread, and notes the export on the request's timeline with the
//  package's fingerprint, so the request itself records what was handed
//  over and when.
//

import Foundation
import SwiftData

@MainActor
final class EvidenceService {
    private let integrity: IntegrityService
    private let statusCatalog: StatusCatalog
    private let workflow: RequestWorkflowService

    init(integrity: IntegrityService, statusCatalog: StatusCatalog, workflow: RequestWorkflowService) {
        self.integrity = integrity
        self.statusCatalog = statusCatalog
        self.workflow = workflow
    }

    /// Everything the package holds, as values safe to hand off the main
    /// actor. Documents and messages are oldest first.
    func input(for request: RecordsRequest, now: Date = .now) -> EvidencePackageInput {
        let documents = request.attachmentsByDate.map { attachment in
            let item = integrity.item(for: attachment)
            return EvidencePackageInput.File(
                kind: .document,
                // The stored file's own name: for an unpacked portfolio
                // that is the original the fingerprint describes.
                name: item.url?.lastPathComponent ?? attachment.fileName,
                url: item.url, recordedSHA256: attachment.sha256,
                addedAt: attachment.addedAt, isLinked: item.isLinked
            )
        }
        let messages = request.emailList
            .sorted { ($0.sentAt ?? $0.addedAt) < ($1.sentAt ?? $1.addedAt) }
            .compactMap { email -> EvidencePackageInput.File? in
                guard let item = integrity.item(for: email) else { return nil }
                return EvidencePackageInput.File(
                    kind: .email, name: email.displaySubject, url: item.url,
                    recordedSHA256: email.sha256, addedAt: email.addedAt, isLinked: false
                )
            }
        let timeline = request.eventsByDate.map {
            EvidencePackageInput.TimelineEntry(
                occurredAt: $0.occurredAt, recordedAt: $0.createdAt,
                kind: $0.kindRaw, title: $0.title, detail: $0.detail
            )
        }
        return EvidencePackageInput(
            title: request.displayTitle,
            record: ExportService.record(from: request, statusCatalog: statusCatalog),
            timeline: timeline,
            files: documents + messages,
            createdAt: now,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        )
    }

    /// Writes the package and records the export on the timeline.
    func export(
        _ request: RecordsRequest,
        to destination: URL,
        passphrase: String?,
        context: ModelContext,
        now: Date = .now
    ) async throws -> EvidencePackageResult {
        let input = input(for: request, now: now)
        let result = try await Task.detached(priority: .userInitiated) {
            try EvidencePackage.write(input, to: destination, passphrase: passphrase)
        }.value

        let included = result.manifest.files.count - result.count(.missing)
        workflow.appendEvent(
            .custom, to: request,
            title: "Evidence Package Exported",
            detail: "\(included) file\(included == 1 ? "" : "s")\(result.isEncrypted ? ", encrypted" : ""). Package fingerprint (SHA-256): \(result.fingerprint)",
            occurredAt: now
        )
        request.updatedAt = now
        context.saveWithoutUndo()
        return result
    }
}
