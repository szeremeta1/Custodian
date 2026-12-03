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
    /// The timeline entry an export leaves.
    static let exportEventTitle = "Evidence Package Exported"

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
        // Anything written since the last save is sealed before it is read.
        request.modelContext?.saveWithoutUndo()
        let timeline = request.eventsByDate.map { event in
            EvidencePackageInput.TimelineEntry(
                occurredAt: event.occurredAt, recordedAt: event.createdAt,
                kind: event.kindRaw, title: event.title, detail: event.detail,
                seal: event.seal.isEmpty ? nil : .init(
                    number: event.sealOrder, seal: event.seal, previousSeal: event.previousSeal,
                    earlierNumbers: TimelineSeal.orders(in: event.supersededSealOrders),
                    occurredAtMilliseconds: TimelineSeal.milliseconds(event.occurredAt),
                    recordedAtMilliseconds: TimelineSeal.milliseconds(event.createdAt),
                    sealedAtMilliseconds: event.sealedAt.map(TimelineSeal.milliseconds) ?? 0
                )
            )
        }
        let seals = TimelineSealer.report(for: request)
        return EvidencePackageInput(
            title: request.displayTitle,
            record: ExportService.record(from: request, statusCatalog: statusCatalog),
            timeline: timeline,
            timelineSeal: .init(
                newestSeal: seals.headSeal, sealedEntries: seals.sealedCount, intact: seals.isIntact,
                altered: Array(Set(seals.altered + seals.brokenLinks)).sorted(), removed: seals.removed
            ),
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
            title: Self.exportEventTitle,
            detail: "\(included) file\(included == 1 ? "" : "s")\(result.isEncrypted ? ", encrypted" : ""). Package fingerprint (SHA-256): \(result.fingerprint)"
                + (input.timelineSeal.newestSeal.isEmpty ? "" : ". Timeline seal at export: \(input.timelineSeal.newestSeal)"),
            occurredAt: now
        )
        request.updatedAt = now
        context.saveWithoutUndo()
        return result
    }
}
