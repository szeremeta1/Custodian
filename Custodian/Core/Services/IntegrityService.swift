//
//  IntegrityService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Chain of custody for the files a library holds. Every document and
//  saved email gets a SHA-256 fingerprint when it is filed. Verifying
//  hashes each file again and compares: a file that no longer matches was
//  changed after Custodian received it (edited, damaged on disk, or
//  swapped), and a missing one is gone. The fingerprint recorded at intake
//  is what lets a reporter or lawyer say "this is the file the agency
//  sent, unaltered".
//

import Foundation
import SwiftData

/// One file to verify: where it is and the fingerprint recorded for it.
nonisolated struct IntegrityItem: Sendable {
    enum Kind: String, Sendable { case document, email }

    var id: PersistentIdentifier
    var kind: Kind
    var name: String
    var requestTitle: String
    /// The fingerprint recorded at intake; empty when none was (a file
    /// added before fingerprints were kept).
    var recordedSHA256: String
    /// Nil when the file can't be located at all.
    var url: URL?
    /// A linked file lives outside the library, where other apps can
    /// change it: a mismatch there is expected after an edit.
    var isLinked: Bool
}

nonisolated struct IntegrityFinding: Sendable, Identifiable, Equatable {
    enum Status: String, Sendable {
        /// The file matches the fingerprint recorded at intake.
        case verified
        /// The file's bytes differ from what was recorded.
        case changed
        /// The file is gone or can't be read.
        case missing
        /// No fingerprint existed; one was taken now, so later checks
        /// have something to compare against.
        case recorded
    }

    var id: PersistentIdentifier
    var kind: IntegrityItem.Kind
    var name: String
    var requestTitle: String
    var status: Status
    var isLinked: Bool
    var recordedSHA256: String
    /// What the file hashes to now; empty when it couldn't be read.
    var currentSHA256: String
}

/// What checking one request's sealed timeline found.
nonisolated struct TimelineFinding: Sendable, Identifiable, Equatable {
    var id: PersistentIdentifier
    var requestTitle: String
    var report: TimelineSealReport
}

nonisolated struct IntegrityReport: Sendable, Equatable {
    var checkedAt: Date
    var findings: [IntegrityFinding]
    /// One per request checked, including requests with empty timelines.
    var timelines: [TimelineFinding] = []

    func count(_ status: IntegrityFinding.Status) -> Int {
        findings.reduce(0) { $0 + ($1.status == status ? 1 : 0) }
    }

    /// Files that need a person's attention.
    var problems: [IntegrityFinding] {
        findings.filter { $0.status == .changed || $0.status == .missing }
    }

    /// Timelines with an entry that was changed or is out of place.
    var brokenTimelines: [TimelineFinding] {
        timelines.filter { !$0.report.isIntact }
    }

    /// Timelines that are intact but have had entries removed.
    var thinnedTimelines: [TimelineFinding] {
        timelines.filter { $0.report.isIntact && !$0.report.removed.isEmpty }
    }

    var timelineEntryCount: Int {
        timelines.reduce(0) { $0 + $1.report.sealedCount }
    }

    var isClean: Bool { problems.isEmpty && brokenTimelines.isEmpty }
}

nonisolated enum IntegrityChecker {
    /// Hashes each file and compares it with its recorded fingerprint.
    /// Pure file work: safe off the main actor.
    static func check(_ items: [IntegrityItem]) -> [IntegrityFinding] {
        items.map { item in
            var finding = IntegrityFinding(
                id: item.id, kind: item.kind, name: item.name, requestTitle: item.requestTitle,
                status: .missing, isLinked: item.isLinked,
                recordedSHA256: item.recordedSHA256, currentSHA256: ""
            )
            guard let url = item.url, let current = try? FileHasher.sha256(ofFileAt: url) else { return finding }
            finding.currentSHA256 = current
            if item.recordedSHA256.isEmpty {
                finding.status = .recorded
            } else {
                finding.status = current == item.recordedSHA256.lowercased() ? .verified : .changed
            }
            return finding
        }
    }
}

@MainActor
final class IntegrityService {
    private let attachmentStore: AttachmentStore

    init(attachmentStore: AttachmentStore) {
        self.attachmentStore = attachmentStore
    }

    /// Verifies every document and saved email (or only `request`'s), and
    /// records a fingerprint for any file that never had one. Checks each
    /// timeline against its seals too. Nothing else is changed: a file or
    /// an entry that fails is reported, never repaired, replaced or
    /// removed.
    ///
    /// With `recordMissing` false nothing at all is written: files without
    /// a fingerprint are still reported as `.recorded`, but the one taken
    /// is not kept, and an entry not yet sealed stays that way (what a
    /// read-only assistant gets).
    func verify(
        request: RecordsRequest? = nil,
        context: ModelContext,
        recordMissing: Bool = true,
        now: Date = .now
    ) async -> IntegrityReport {
        let attachments: [Attachment]
        let emails: [EmailMessage]
        let requests: [RecordsRequest]
        if let request {
            attachments = request.attachments ?? []
            emails = request.emails ?? []
            requests = [request]
        } else {
            attachments = (try? context.fetch(FetchDescriptor<Attachment>())) ?? []
            emails = (try? context.fetch(FetchDescriptor<EmailMessage>())) ?? []
            requests = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        }
        if recordMissing {
            context.saveWithoutUndo()
        }
        let timelines = requests.map {
            TimelineFinding(id: $0.persistentModelID, requestTitle: $0.displayTitle, report: TimelineSealer.report(for: $0))
        }
        let items = attachments.map(item(for:)) + emails.compactMap(item(for:))

        let findings = await Task.detached(priority: .utility) {
            IntegrityChecker.check(items)
        }.value

        var recordedAny = false
        for finding in findings where recordMissing && finding.status == .recorded {
            if let attachment = context.model(for: finding.id) as? Attachment, attachment.sha256.isEmpty {
                attachment.sha256 = finding.currentSHA256
                recordedAny = true
            } else if let email = context.model(for: finding.id) as? EmailMessage, email.sha256.isEmpty {
                email.sha256 = finding.currentSHA256
                recordedAny = true
            }
        }
        if recordedAny {
            try? context.save()
        }
        return IntegrityReport(checkedAt: now, findings: findings, timelines: timelines)
    }

    /// The file whose bytes the recorded fingerprint describes. For an
    /// unpacked PDF portfolio that is the original kept beside the
    /// readable PDF, not the readable PDF itself.
    func item(for attachment: Attachment) -> IntegrityItem {
        var url: URL?
        switch attachment.storageMode {
        case .copied:
            if !attachment.relativePath.isEmpty {
                let original = attachmentStore.portfolioOriginalURL(forRelativePath: attachment.relativePath)
                if let original, FileManager.default.fileExists(atPath: original.path) {
                    url = original
                } else {
                    url = attachmentStore.containedURL(forRelativePath: attachment.relativePath)
                }
            }
        case .referenced:
            url = attachment.bookmarkData.flatMap { attachmentStore.resolveReferencedURL(bookmarkData: $0)?.url }
        }
        return IntegrityItem(
            id: attachment.persistentModelID, kind: .document, name: attachment.fileName,
            requestTitle: attachment.request?.displayTitle ?? "",
            recordedSHA256: attachment.sha256, url: url, isLinked: attachment.storageMode == .referenced
        )
    }

    /// Nil for an email with no saved original: there is no file to check.
    func item(for email: EmailMessage) -> IntegrityItem? {
        guard !email.storedFileRelativePath.isEmpty else { return nil }
        return IntegrityItem(
            id: email.persistentModelID, kind: .email, name: email.subject.isEmpty ? "Email" : email.subject,
            requestTitle: email.request?.displayTitle ?? "",
            recordedSHA256: email.sha256,
            url: attachmentStore.containedURL(forRelativePath: email.storedFileRelativePath),
            isLinked: false
        )
    }
}
