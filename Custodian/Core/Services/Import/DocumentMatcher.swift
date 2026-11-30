//
//  DocumentMatcher.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The heart of bulk document import: which request does this file belong
//  to? Evidence is weighed in a fixed order, strongest first, and every
//  answer carries a confidence and a reason a person can check:
//
//    1. Folder structure: a folder named for the request's confirmation
//       number (0.95) or title (0.9), or for an agency with one request.
//    2. A confirmation, case or tracking number in the file name or email
//       subject (0.95), or in the document's text (0.85; 0.8 from OCR).
//    3. Email threading: a reply to a message already filed (0.95), or
//       the same subject as one (0.8).
//    4. The agency's name in the text (0.7 when the agency has one
//       request, or when the text also names the request's subject, like
//       "bid tabulations"; 0.6 when a date near the request's decides).
//
//  ≥ 0.85 files the document on the request. 0.6–0.85 files it there but
//  flags it for review. Below 0.6 it goes to the Inbox for a person.
//  Pure, value-typed and deterministic.
//

import Foundation

// MARK: - Facts

/// What the matcher knows about a request.
nonisolated struct RequestFacts: Sendable, Identifiable {
    var uid: UUID
    var title: String
    var agencyName: String
    var confirmationNumber: String
    var filedAt: Date?
    var closedAt: Date?
    /// Message-IDs of mail already filed on it.
    var messageIDs: [String] = []
    /// Subjects of mail already filed on it.
    var emailSubjects: [String] = []

    var id: UUID { uid }
}

/// What the matcher knows about one incoming document.
nonisolated struct DocumentFacts: Sendable {
    /// Folder names from the chosen folder down to the file (not the file).
    var folders: [String] = []
    var fileName: String
    /// Text from the document (PDF text layer, plain text, email body).
    var text: String = ""
    var textIsFromOCR = false
    var email: EmailFacts?
    /// The document's own date: an email's Date header, else the file's.
    var date: Date?
}

nonisolated struct EmailFacts: Sendable, Equatable, Codable {
    var subject: String
    var messageID: String = ""
    var inReplyTo: String = ""
    var references: [String] = []
}

nonisolated enum MatchConfidence: String, Sendable, Comparable, Codable {
    case none, low, medium, high

    init(score: Double) {
        switch score {
        case DocumentMatcher.fileThreshold...: self = .high
        case DocumentMatcher.reviewThreshold...: self = .medium
        case 0.0001...: self = .low
        default: self = .none
        }
    }

    static func < (a: Self, b: Self) -> Bool {
        let order: [Self] = [.none, .low, .medium, .high]
        return (order.firstIndex(of: a) ?? 0) < (order.firstIndex(of: b) ?? 0)
    }
}

nonisolated struct DocumentMatch: Sendable, Equatable, Codable {
    var requestUID: UUID?
    var score: Double
    var reason: String

    var confidence: MatchConfidence { requestUID == nil ? .none : MatchConfidence(score: score) }
    /// Filed on the request without asking.
    var isConfident: Bool { requestUID != nil && score >= DocumentMatcher.fileThreshold }
    /// Filed on the request, but flagged for a person to confirm.
    var needsReview: Bool { !isConfident }

    static let unmatched = DocumentMatch(requestUID: nil, score: 0, reason: "No request matched; left in the Inbox.")
}

// MARK: - Matcher

nonisolated struct DocumentMatcher: Sendable {
    static let fileThreshold = 0.85
    static let reviewThreshold = 0.6

    private let requests: [RequestFacts]
    private var byNumber: [String: [Int]] = [:]
    private var byTitle: [String: [Int]] = [:]
    private var byMessageID: [String: Int] = [:]
    private var bySubject: [String: [Int]] = [:]
    private var byAgencyKey: [String: [Int]] = [:]
    /// Longest numbers first, so "W123456-01" wins over "W123456".
    private let numbers: [String]

    init(requests: [RequestFacts]) {
        self.requests = requests
        for (index, request) in requests.enumerated() {
            let number = DuplicateFinder.normalizedNumber(request.confirmationNumber)
            if Self.isUsableNumber(number) { byNumber[number, default: []].append(index) }
            let title = DuplicateFinder.normalizedTitle(request.title)
            if !title.isEmpty { byTitle[title, default: []].append(index) }
            for id in request.messageIDs where !id.isEmpty { byMessageID[id] = index }
            for subject in request.emailSubjects {
                let key = Self.normalizedSubject(subject)
                if key.count >= 8 { bySubject[key, default: []].append(index) }
            }
            let agency = Self.agencyKey(request.agencyName)
            if !agency.isEmpty { byAgencyKey[agency, default: []].append(index) }
        }
        numbers = byNumber.keys.sorted { $0.count > $1.count }
    }

    /// Mail filed earlier in the same import joins the threading index, so
    /// a reply in the same batch follows its first message.
    mutating func remember(messageID: String, subject: String, on uid: UUID) {
        guard let index = requests.firstIndex(where: { $0.uid == uid }) else { return }
        if !messageID.isEmpty { byMessageID[messageID] = index }
        let key = Self.normalizedSubject(subject)
        if key.count >= 8 { bySubject[key, default: []].append(index) }
    }

    func match(_ document: DocumentFacts) -> DocumentMatch {
        var best = DocumentMatch.unmatched
        func consider(_ index: Int?, _ score: Double, _ reason: @autoclosure () -> String) {
            guard let index, score > best.score else { return }
            best = DocumentMatch(requestUID: requests[index].uid, score: score, reason: reason())
        }

        // 1. Folder structure, nearest folder first.
        var folderAgencyCandidates: [Int] = []
        for folder in document.folders.reversed() {
            let number = DuplicateFinder.normalizedNumber(folder)
            if let found = numberMatch(in: number, exactOnly: false), found.count == 1 {
                consider(found.first, 0.95, "In a folder named for confirmation number \(requests[found[0]].confirmationNumber) (“\(folder)”).")
            }
            if let found = byTitle[DuplicateFinder.normalizedTitle(folder)], found.count == 1 {
                consider(found.first, 0.9, "In a folder named for the request (“\(folder)”).")
            }
            if let found = byAgencyKey[Self.agencyKey(folder)] {
                if found.count == 1 {
                    consider(found.first, 0.75, "In a folder named for the agency, which has one request (“\(folder)”).")
                } else if folderAgencyCandidates.isEmpty {
                    folderAgencyCandidates = found
                }
            }
        }

        // 2. Numbers in the name, the subject, then the text.
        let fileKey = DuplicateFinder.normalizedNumber((document.fileName as NSString).deletingPathExtension)
        if let found = numberMatch(in: fileKey, exactOnly: false), found.count == 1 {
            consider(found.first, 0.95, "Confirmation number \(requests[found[0]].confirmationNumber) is in the file name.")
        }
        if let subject = document.email?.subject,
           let found = numberMatch(in: DuplicateFinder.normalizedNumber(subject), exactOnly: false), found.count == 1 {
            consider(found.first, 0.95, "Confirmation number \(requests[found[0]].confirmationNumber) is in the email’s subject.")
        }
        if best.score < 0.85, !document.text.isEmpty,
           let found = numberMatch(inText: document.text), found.count == 1 {
            let score = document.textIsFromOCR ? 0.8 : 0.85
            let source = document.textIsFromOCR ? "the scanned text" : "the document’s text"
            consider(found.first, score, "Confirmation number \(requests[found[0]].confirmationNumber) appears in \(source).")
        }

        // 3. Email threading.
        if let email = document.email {
            for id in [email.inReplyTo] + email.references.reversed() where !id.isEmpty {
                if let index = byMessageID[id] {
                    consider(index, 0.95, "A reply in an email thread already filed on “\(requests[index].title)”.")
                    break
                }
            }
            let subject = Self.normalizedSubject(email.subject)
            if let found = bySubject[subject], Set(found).count == 1 {
                consider(found.first, 0.8, "Same email subject as mail already filed on “\(requests[found[0]].title)”.")
            }
        }

        // 4. Agency named in the text, near the request's dates.
        if best.score < 0.7, !document.text.isEmpty {
            let text = Self.agencySearchText(document.text)
            var candidates = folderAgencyCandidates
            if candidates.isEmpty {
                for (key, indexes) in byAgencyKey where key.count >= 6 && text.contains(" \(key) ") {
                    candidates += indexes
                }
            }
            let titled = candidates.filter { index in
                let phrase = Self.titlePhrase(requests[index].title)
                return phrase.count >= 8 && text.contains(" \(phrase) ")
            }
            if candidates.count == 1 {
                consider(candidates.first, 0.7, "Mentions \(requests[candidates[0]].agencyName), which has one request.")
            } else if titled.count == 1 {
                let index = titled[0]
                consider(index, 0.7, "Mentions \(requests[index].agencyName) and “\(Self.titlePhrase(requests[index].title))”.")
            } else if candidates.count > 1, let date = document.date {
                let near = candidates.filter { index in
                    guard let filed = requests[index].filedAt else { return false }
                    let end = (requests[index].closedAt ?? date).addingTimeInterval(60 * 86_400)
                    return date >= filed.addingTimeInterval(-3 * 86_400) && date <= end
                }
                if near.count == 1 {
                    consider(near.first, 0.6, "Mentions \(requests[near[0]].agencyName) and is dated while that request was open.")
                }
            }
        }
        return best
    }

    // MARK: Numbers

    /// Confirmation numbers have a digit and at least four characters;
    /// shorter ones ("12") would match half the documents in a folder.
    static func isUsableNumber(_ normalized: String) -> Bool {
        normalized.count >= 4 && normalized.contains(where: \.isNumber)
    }

    /// Requests whose number is `key`, or (unless `exactOnly`) is inside
    /// it at a boundary between letters and digits, when six or more long.
    private func numberMatch(in key: String, exactOnly: Bool) -> [Int]? {
        guard !key.isEmpty else { return nil }
        if let exact = byNumber[key] { return exact }
        guard !exactOnly else { return nil }
        for number in numbers where number.count >= 6 && key.contains(number) {
            return byNumber[number]
        }
        return nil
    }

    /// Numbers in running text: tokens equal to a number, or (six or more
    /// characters) a token run containing one.
    private func numberMatch(inText text: String) -> [Int]? {
        let sample = String(text.prefix(40_000))
        let tokens = sample.split(whereSeparator: { $0.isWhitespace || ",;:()[]<>\"'".contains($0) })
        for token in tokens {
            let key = DuplicateFinder.normalizedNumber(String(token))
            guard Self.isUsableNumber(key) else { continue }
            if let exact = byNumber[key] { return exact }
        }
        let compact = DuplicateFinder.normalizedNumber(sample)
        for number in numbers where number.count >= 6 && compact.contains(number) {
            return byNumber[number]
        }
        return nil
    }

    // MARK: Normalizing

    /// "RE: Fwd: OPRA request" → "opra request".
    static func normalizedSubject(_ subject: String) -> String {
        var s = subject.lowercased().trimmingCharacters(in: .whitespaces)
        while let prefix = s.firstMatch(of: /^(re|fw|fwd|aw|sv|antw)\s*(\[\d+\])?\s*:\s*/) {
            s.removeSubrange(prefix.range)
        }
        return DuplicateFinder.normalizedTitle(s)
    }

    static func agencyKey(_ name: String) -> String {
        let stop: Set<String> = ["the", "of", "and", "for"]
        return AgencyMatcher.tokens(name).filter { !stop.contains($0) }.joined(separator: " ")
    }

    /// The first two words of a request's title that say what it is about,
    /// in agency-key form: "Bid tabulations and contract award" → "bid
    /// tabulations". A letter that names the agency and this phrase is
    /// most likely about that request.
    static func titlePhrase(_ title: String) -> String {
        let generic: Set<String> = ["the", "of", "and", "for", "all", "any", "copies", "copy", "records", "documents", "request"]
        return AgencyMatcher.tokens(title).filter { !generic.contains($0) && !$0.allSatisfy(\.isNumber) }
            .prefix(2).joined(separator: " ")
    }

    /// Text reduced the way agency keys are, padded for whole-word tests.
    private static func agencySearchText(_ text: String) -> String {
        " " + agencyKey(String(text.prefix(20_000))) + " "
    }
}

// MARK: - Classifier

/// A change a document suggests for its request. Never applied on its own:
/// the user ticks the ones to apply.
nonisolated enum DocumentSuggestion: Sendable, Equatable, Codable {
    case markAcknowledged(on: Date)
    case addFee(amount: Decimal)
    case markDenied(on: Date)
    case recordResponse(on: Date)

    var description: String {
        switch self {
        case .markAcknowledged(let date): "Mark acknowledged on \(date.formatted(date: .abbreviated, time: .omitted))"
        case .addFee(let amount): "Add a fee of \(amount.formatted(.currency(code: "USD")))"
        case .markDenied(let date): "Mark denied on \(date.formatted(date: .abbreviated, time: .omitted))"
        case .recordResponse(let date): "Record a response on \(date.formatted(date: .abbreviated, time: .omitted))"
        }
    }
}

nonisolated enum DocumentClassifier {
    /// What a document most likely is, from its name, type and text.
    static func kind(fileName: String, text: String, isEmail: Bool) -> DocumentKind {
        let name = fileName.lowercased()
        let body = String(text.prefix(6_000)).lowercased()
        let all = name + "\n" + body
        func has(_ needles: String...) -> Bool { needles.contains { all.contains($0) } }

        if has("invoice", "amount due", "balance due", "fee estimate", "cost estimate", "estimated fee", "payment is due", "remit payment") {
            return .invoice
        }
        if has("acknowledg", "we have received your request", "receipt of your request", "has been received",
               "confirmation of receipt", "your request has been assigned", "received your open public records") {
            return .acknowledgement
        }
        if has("extension", "additional time", "extend the time", "extend the deadline", "unusual circumstances",
               "need additional time", "will need until") {
            return .extensionLetter
        }
        if has("denied", "denial", "exempt from disclosure", "withheld in full", "unable to provide", "is not a government record",
               "not subject to disclosure") {
            return .denial
        }
        if has("responsive records", "enclosed please find", "records are attached", "attached are the records",
               "records responsive", "find attached the", "records you requested", "you requested are enclosed",
               "you requested are attached", "are enclosed", "is enclosed") {
            return .recordsReleased
        }
        if has("in response to your", "response to your request", "this letter responds", "final response") {
            return .responseLetter
        }
        if isEmail { return .correspondence }
        let ext = (name as NSString).pathExtension
        if ["jpg", "jpeg", "png", "heic", "tif", "tiff", "mp3", "m4a", "wav", "mov", "mp4", "m4v", "avi",
            "xls", "xlsx", "csv", "numbers", "kmz", "kml", "zip"].contains(ext) {
            return .recordsReleased
        }
        return .other
    }

    /// Changes the document suggests for its request.
    static func suggestions(kind: DocumentKind, text: String, date: Date?) -> [DocumentSuggestion] {
        guard let date else {
            if kind == .invoice, let amount = feeAmount(in: text) { return [.addFee(amount: amount)] }
            return []
        }
        switch kind {
        case .acknowledgement: return [.markAcknowledged(on: date)]
        case .invoice: return feeAmount(in: text).map { [.addFee(amount: $0)] } ?? []
        case .denial: return [.markDenied(on: date)]
        case .responseLetter, .recordsReleased:
            // A letter that releases records often charges for the copies too.
            return [.recordResponse(on: date)] + (labeledFee(in: text).map { [.addFee(amount: $0)] } ?? [])
        default: return []
        }
    }

    /// The amount an invoice asks for: the dollar figure after "total",
    /// "amount due" or "balance", else the largest dollar figure.
    static func feeAmount(in text: String) -> Decimal? {
        if let labeled = labeledFee(in: text) { return labeled }
        return String(text.prefix(10_000)).matches(of: money).compactMap { amount($0.1) }.filter { $0 > 0 }.max()
    }

    /// A dollar figure the text calls a fee or an amount due ("a copying
    /// fee of $12.50"); nil when no figure is labelled that way.
    static func labeledFee(in text: String) -> Decimal? {
        let sample = String(text.prefix(10_000))
        let lowered = sample.lowercased()
        for label in ["amount due", "total due", "balance due", "total:", "total ", "fee of", "estimated cost"] {
            if let range = lowered.range(of: label) {
                let after = sample[range.upperBound...].prefix(80)
                if let match = after.firstMatch(of: money), let value = amount(match.1), value > 0 { return value }
            }
        }
        return nil
    }

    private static var money: Regex<(Substring, Substring)> {
        /\$\s?([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{2})?|[0-9]+(?:\.[0-9]{2})?)/
    }

    private static func amount(_ text: Substring) -> Decimal? {
        Decimal(string: text.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US"))
    }

    /// A display name from a file name: underscores and runs of spaces
    /// become single spaces, "Copy of " goes. The extension stays.
    static func cleanDisplayName(_ fileName: String) -> String {
        let ext = (fileName as NSString).pathExtension
        var base = (fileName as NSString).deletingPathExtension
        base = base.replacingOccurrences(of: "_", with: " ")
        base = base.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        if base.lowercased().hasPrefix("copy of ") { base = String(base.dropFirst(8)) }
        base = base.trimmingCharacters(in: .whitespaces)
        if base.isEmpty { return fileName }
        return ext.isEmpty ? base : base + "." + ext
    }
}
