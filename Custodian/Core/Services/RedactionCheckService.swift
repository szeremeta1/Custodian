//
//  RedactionCheckService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Checks every PDF for failed redactions as it arrives (attached,
//  imported, unpacked from a portfolio) and remembers the answer, so a
//  released record whose black boxes still have the words underneath is
//  flagged before it is shared onward. `RedactionScanner` does the
//  looking; this service decides when, runs it off the main actor, and
//  keeps the results.
//
//  The check only flags. It never changes a file, never writes to the
//  library (no schema, nothing in a backup), and never holds the covered
//  text: a result is page numbers and counts. Results live in a small
//  JSON file under Caches, keyed by the file's SHA-256; deleting it only
//  means the PDFs are looked at again.
//

import Foundation
import OSLog
import SwiftData

// MARK: - Result

/// What the check found in one PDF: where and how much, never what.
nonisolated struct RedactionCheckResult: Codable, Sendable, Equatable {
    enum Outcome: String, Codable, Sendable {
        /// Nothing found. Not proof: see `RedactionScanner` for what
        /// can't be detected.
        case clean
        /// Text is still in the file under at least one cover.
        case flagged
        /// Not a PDF that can be read (damaged, or locked with a password).
        case unreadable
    }

    var outcome: Outcome
    var pageCount: Int
    /// Pages with at least one covered area, one-based, in order.
    var affectedPages: [Int]
    /// How many covered areas were found.
    var findingCount: Int
    /// How many characters sit under the covers, in total.
    var hiddenCharacterCount: Int
    /// Covered areas by `RedactionFinding.Kind` raw value.
    var kindCounts: [String: Int]
    /// The size of the file that was checked. A different size means a
    /// different file (a portfolio unpacked in place keeps its hash).
    var byteCount: Int64
    /// The scanner that produced this; an older one's results are redone.
    var scannerVersion: Int
    var checkedAt: Date

    init(report: RedactionReport?, byteCount: Int64, scannerVersion: Int, checkedAt: Date) {
        self.byteCount = byteCount
        self.scannerVersion = scannerVersion
        self.checkedAt = checkedAt
        guard let report else {
            outcome = .unreadable
            pageCount = 0
            affectedPages = []
            findingCount = 0
            hiddenCharacterCount = 0
            kindCounts = [:]
            return
        }
        outcome = report.isClean ? .clean : .flagged
        pageCount = report.pageCount
        affectedPages = report.affectedPages
        findingCount = report.findings.count
        hiddenCharacterCount = report.hiddenCharacterCount
        kindCounts = Dictionary(report.findings.map { ($0.kind.rawValue, 1) }, uniquingKeysWith: +)
    }

    var isFlagged: Bool { outcome == .flagged }

    func count(of kind: RedactionFinding.Kind) -> Int {
        kindCounts[kind.rawValue] ?? 0
    }

    /// Whether this result still describes a file of `byteCount` bytes.
    func applies(toFileOf byteCount: Int64) -> Bool {
        scannerVersion == RedactionCheckService.scannerVersion && self.byteCount == byteCount
    }
}

nonisolated extension RedactionCheckResult {
    /// More pages than this are counted, not listed.
    private static let longestPageList = 6

    /// "2 covered areas on pages 2 and 5".
    var placeText: String {
        let areas = findingCount == 1 ? "1 covered area" : "\(findingCount) covered areas"
        return "\(areas) on \(pagesText)"
    }

    /// "page 3", "pages 2 and 5", or "8 pages" for a long list.
    var pagesText: String {
        switch affectedPages.count {
        case 0:
            return "no pages"
        case 1:
            return "page \(affectedPages[0])"
        case ...Self.longestPageList:
            return "pages " + ListFormatter.localizedString(byJoining: affectedPages.map(String.init))
        default:
            return "\(affectedPages.count) pages"
        }
    }

    /// One sentence for a tooltip or VoiceOver.
    var summary: String {
        "Hidden text under redactions: \(placeText) still \(findingCount == 1 ? "has" : "have") text in the file."
    }

    /// What kinds of cover were found, one line each.
    var kindLines: [String] {
        var lines: [String] = []
        let boxes = count(of: .coveredText)
        if boxes > 0 {
            lines.append(boxes == 1 ? "1 box drawn over text" : "\(boxes) boxes drawn over text")
        }
        let shapes = count(of: .annotationOverText)
        if shapes > 0 {
            lines.append(shapes == 1 ? "1 shape or highlight placed on top of text" : "\(shapes) shapes or highlights placed on top of text")
        }
        let marks = count(of: .unappliedRedaction)
        if marks > 0 {
            lines.append(marks == 1 ? "1 redaction mark that was never applied" : "\(marks) redaction marks that were never applied")
        }
        return lines
    }
}

// MARK: - Cache file

/// The results file: SHA-256 of a file → what the check found in it.
nonisolated struct RedactionCheckCache: Codable, Sendable, Equatable {
    var entries: [String: RedactionCheckResult] = [:]
}

// MARK: - Service

@MainActor
@Observable
final class RedactionCheckService {
    /// Looks at one PDF. Nil when it can't be read.
    typealias Scan = @Sendable (URL) -> RedactionReport?

    /// Raise this whenever `RedactionScanner` changes what it finds:
    /// results from an older scanner are thrown away and redone.
    nonisolated static let scannerVersion = 1

    /// Results are written out after this many, and when the queue empties.
    private static let saveInterval = 20

    @ObservationIgnored private let cacheURL: URL?
    @ObservationIgnored private let locate: (Attachment) -> URL?
    @ObservationIgnored private let scan: Scan
    @ObservationIgnored private let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "Redactions")

    /// Results by the file's SHA-256.
    private var entries: [String: RedactionCheckResult]
    /// The hash worked out for attachments that have none recorded
    /// (files added before hashes were kept). Never written to the library.
    private var computedHashes: [PersistentIdentifier: String] = [:]

    @ObservationIgnored private var queue: [(attachment: Attachment, force: Bool)] = []
    @ObservationIgnored private var isProcessing = false
    @ObservationIgnored private var unsavedResults = 0
    @ObservationIgnored private var idleWaiters: [CheckedContinuation<Void, Never>] = []

    /// PDFs waiting or being checked.
    private(set) var pendingCount = 0

    /// - Parameters:
    ///   - cacheURL: Where results are kept between launches; nil keeps
    ///     them in memory only (tests, previews).
    ///   - locate: Where an attachment's file is (and, for a linked file,
    ///     opens access to it).
    init(
        cacheURL: URL?,
        locate: @escaping (Attachment) -> URL?,
        scan: @escaping Scan = { RedactionScanner.scan(fileAt: $0) }
    ) {
        self.cacheURL = cacheURL
        self.locate = locate
        self.scan = scan
        let cached = cacheURL.flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode(RedactionCheckCache.self, from: $0) }
        entries = (cached?.entries ?? [:]).filter { $0.value.scannerVersion == Self.scannerVersion }
    }

    /// `Caches/Custodian/RedactionChecks.json`: outside the library and
    /// outside every backup, rebuilt whenever it is missing.
    static func defaultCacheURL() -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appending(path: "Custodian", directoryHint: .isDirectory)
            .appending(path: "RedactionChecks.json")
    }

    // MARK: Results

    /// What the check found in `attachment`'s file, or nil when it hasn't
    /// been checked yet (or isn't a PDF).
    func result(for attachment: Attachment) -> RedactionCheckResult? {
        let hash = attachment.sha256.isEmpty ? computedHashes[attachment.persistentModelID] : attachment.sha256
        guard let hash, let result = entries[hash], result.applies(toFileOf: attachment.byteCount) else { return nil }
        return result
    }

    /// Whether text was found under a cover in `attachment`'s file.
    func hasHiddenText(_ attachment: Attachment) -> Bool {
        result(for: attachment)?.isFlagged ?? false
    }

    /// The attachments whose files have text under a cover.
    func flagged(among attachments: [Attachment]) -> [Attachment] {
        attachments.filter(hasHiddenText)
    }

    // MARK: Checking

    /// Queues `attachment` for the check when it is a PDF that has no
    /// result yet. `force` checks it again regardless.
    func check(_ attachment: Attachment, force: Bool = false) {
        guard attachment.category == .pdf else { return }
        if !force, result(for: attachment) != nil { return }
        if let waiting = queue.firstIndex(where: { $0.attachment === attachment }) {
            queue[waiting].force = queue[waiting].force || force
            return
        }
        queue.append((attachment, force))
        pendingCount = queue.count + (isProcessing ? 1 : 0)
        processNextIfIdle()
    }

    /// Checks every PDF in the library that has no result yet: the ones
    /// that arrived before the check existed, or since the cache was
    /// cleared.
    func checkLibrary(context: ModelContext) {
        let attachments = (try? context.fetch(FetchDescriptor<Attachment>())) ?? []
        for attachment in attachments { check(attachment) }
    }

    /// Checks one PDF now, ahead of anything waiting, and returns what was
    /// found. `again` looks even when there is already a result. Nil when
    /// it isn't a PDF or its file can't be reached.
    func checkNow(_ attachment: Attachment, again: Bool = false) async -> RedactionCheckResult? {
        guard attachment.category == .pdf else { return nil }
        if again || result(for: attachment) == nil {
            await process(attachment, force: again)
            save()
        }
        return result(for: attachment)
    }

    /// Returns once nothing is waiting or being checked.
    func waitUntilIdle() async {
        guard isProcessing || !queue.isEmpty else { return }
        await withCheckedContinuation { idleWaiters.append($0) }
    }

    private func processNextIfIdle() {
        guard !isProcessing else { return }
        guard !queue.isEmpty else {
            save()
            let waiters = idleWaiters
            idleWaiters = []
            for waiter in waiters { waiter.resume() }
            return
        }
        isProcessing = true
        let next = queue.removeFirst()
        pendingCount = queue.count + 1

        // Reading is the app's own background work: it yields to the user.
        Task(priority: .utility) {
            await process(next.attachment, force: next.force)
            isProcessing = false
            pendingCount = queue.count
            processNextIfIdle()
        }
    }

    private func process(_ attachment: Attachment, force: Bool) async {
        // The attachment may have been removed while waiting in the queue.
        guard isAlive(attachment), let url = locate(attachment) else { return }
        let byteCount = attachment.byteCount
        var hash = attachment.sha256
        if hash.isEmpty {
            guard let computed = await Self.hash(url) else {
                logger.info("Couldn't read \(attachment.fileName, privacy: .public) to check its redactions")
                return
            }
            hash = computed
            guard isAlive(attachment) else { return }
            computedHashes[attachment.persistentModelID] = hash
        }
        if !force, let known = entries[hash], known.applies(toFileOf: byteCount) { return }

        let report = await Self.run(scan, on: url)
        entries[hash] = RedactionCheckResult(
            report: report, byteCount: byteCount, scannerVersion: Self.scannerVersion, checkedAt: .now
        )
        // A new attachment gets its permanent identifier when it is saved,
        // which may have happened during the scan.
        if isAlive(attachment), attachment.sha256.isEmpty {
            computedHashes[attachment.persistentModelID] = hash
        }
        unsavedResults += 1
        if unsavedResults >= Self.saveInterval { save() }
    }

    /// A model is safe to touch only while it's alive in a context.
    private func isAlive(_ attachment: Attachment) -> Bool {
        attachment.modelContext != nil && !attachment.isDeleted
    }

    @concurrent
    private static func hash(_ url: URL) async -> String? {
        try? FileHasher.sha256(ofFileAt: url)
    }

    @concurrent
    private static func run(_ scan: Scan, on url: URL) async -> RedactionReport? {
        scan(url)
    }

    // MARK: Cache file

    private func save() {
        guard unsavedResults > 0 else { return }
        unsavedResults = 0
        guard let cacheURL else { return }
        do {
            try FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(RedactionCheckCache(entries: entries)).write(to: cacheURL, options: .atomic)
        } catch {
            logger.error("Couldn't save redaction check results: \(error)")
        }
    }
}
