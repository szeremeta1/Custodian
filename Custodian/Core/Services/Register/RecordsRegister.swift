//
//  RecordsRegister.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Reads the Hub's records register (REGISTER.csv: one row per request
//  filed, keyed by R-number) into plain `RegisterEntry` values, and owns
//  every rule that turns register wording into Custodian vocabulary: which
//  law governs a row, how its channel maps to a submission method, what
//  its status text means, which receipt is real, and where its Hub files
//  are. Pure and nonisolated — no SwiftData, unit-testable on its own.
//

import Foundation

nonisolated enum RecordsRegisterError: Error, LocalizedError {
    case notARegister(missingColumns: [String])

    var errorDescription: String? {
        switch self {
        case .notARegister(let missing):
            "This file isn't a records register (missing columns: \(missing.joined(separator: ", ")))."
        }
    }
}

/// One register row, exactly as logged (dates parsed).
nonisolated struct RegisterEntry: Sendable, Equatable, Identifiable {
    /// R-number, e.g. "R-042" — the idempotency key.
    var id: String = ""
    var filedOn: Date?
    var channel: String = ""
    var agency: String = ""
    var recipient: String = ""
    var subject: String = ""
    var recordsSought: String = ""
    var identifiers: String = ""
    var receiptNumber: String = ""
    var statusText: String = ""
    var replyDate: Date?
    /// Hub paths and mail ids (the register's `file_or_ea_id`).
    var fileReferences: String = ""
    var type: String = ""
    var topic: String = ""
    var kind: String = ""
    var links: String = ""
    var agencyKey: String = ""
    var notes: String = ""

    /// Numeric part of the R-number, for ordering (R-007 → 7).
    var number: Int {
        Int(id.drop { !$0.isNumber }.prefix { $0.isNumber }) ?? 0
    }

    var isStatutory: Bool { type == "statutory" }
}

nonisolated enum RecordsRegister {
    /// Law identifier for rows with no US statutory clock (UK/Irish FOI,
    /// other states' laws, archive and commercial enquiries). Unknown to
    /// `LawRegistry` on purpose: no statutory due date is computed.
    static let otherLawID = "other"

    static let requiredColumns = ["id", "date", "agency", "subject", "status"]

    // MARK: Parsing

    static func parse(csv text: String, calendar: Calendar = .current) throws -> [RegisterEntry] {
        var text = text
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        let rows = CSV.parse(text)
        guard let header = rows.first else {
            throw RecordsRegisterError.notARegister(missingColumns: requiredColumns)
        }
        let columns = header.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        let missing = requiredColumns.filter { !columns.contains($0) }
        guard missing.isEmpty else {
            throw RecordsRegisterError.notARegister(missingColumns: missing)
        }
        let index = Dictionary(columns.enumerated().map { ($1, $0) }) { first, _ in first }

        func value(_ name: String, _ row: [String]) -> String {
            guard let i = index[name], i < row.count else { return "" }
            return row[i].trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // Later rows win for a repeated R-number (the register is appended
        // to and corrected in place; the last word is the current one), but
        // the first occurrence keeps its position.
        var order: [String] = []
        var byID: [String: RegisterEntry] = [:]
        for row in rows.dropFirst() {
            let id = value("id", row)
            guard id.range(of: #"^R-\d+$"#, options: .regularExpression) != nil else { continue }
            var entry = RegisterEntry()
            entry.id = id
            entry.filedOn = parseDate(value("date", row), calendar: calendar)
            entry.channel = value("channel", row)
            entry.agency = value("agency", row)
            entry.recipient = value("recipient_or_portal", row)
            entry.subject = value("subject", row)
            entry.recordsSought = value("records_sought", row)
            entry.identifiers = value("identifiers", row)
            entry.receiptNumber = value("receipt_no", row)
            entry.statusText = value("status", row)
            entry.replyDate = parseDate(value("reply_date", row), calendar: calendar)
            entry.fileReferences = value("file_or_ea_id", row)
            entry.type = value("type", row)
            entry.topic = value("topic", row)
            entry.kind = value("kind", row)
            entry.links = value("links", row)
            entry.agencyKey = value("agency_key", row)
            entry.notes = value("notes", row)
            if byID[id] == nil { order.append(id) }
            byID[id] = entry
        }
        return order.compactMap { byID[$0] }
    }

    /// Register dates: "2026-07-04", "2026-11-19T07:01" (local time), or a
    /// bare month "2025-07" (first of the month).
    static func parseDate(_ text: String, calendar: Calendar = .current) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let pattern = #"^(\d{4})-(\d{2})(?:-(\d{2})(?:[T ](\d{1,2}):(\d{2}))?)?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)) else {
            return nil
        }
        func group(_ i: Int) -> Int? {
            guard let range = Range(match.range(at: i), in: trimmed) else { return nil }
            return Int(trimmed[range])
        }
        var components = DateComponents()
        components.year = group(1)
        components.month = group(2)
        components.day = group(3) ?? 1
        components.hour = group(4) ?? 0
        components.minute = group(5) ?? 0
        guard let month = components.month, (1...12).contains(month),
              let day = components.day, (1...31).contains(day) else { return nil }
        return calendar.date(from: components)
    }

    // MARK: Law

    /// Short federal acronyms, matched as whole words only.
    private static let federalAcronyms: Set<String> = [
        "fbi", "nsa", "faa", "ntsb", "epa", "doj", "eousa", "enrd", "uscis", "cbp",
        "nara", "ogis", "sec", "dhs", "obim", "sba", "gsa", "efoipa", "foipa", "usda",
    ]
    private static let federalPhrases = [
        "federal aviation", "u.s.", "united states", "us state department", "state department",
        "department of state", "social security", "small business administration",
        "general services administration", "department of justice", "army", "navy",
        "air force", "national archives and records",
    ]
    /// Agencies whose names would otherwise read as federal.
    private static let nonFederalMarkers = ["(uk)", " uk ", "uk ", "michigan", "nevada", "california", "pennsylvania"]
    /// New Jersey's twenty-one counties.
    private static let newJerseyCounties = [
        "atlantic", "bergen", "burlington", "camden", "cape may", "cumberland", "essex", "gloucester",
        "hudson", "hunterdon", "mercer", "middlesex", "monmouth", "morris", "ocean", "passaic", "salem",
        "somerset", "sussex", "union", "warren",
    ]
    /// Local-government words; a statutory row addressed to one is local,
    /// and local rows are New Jersey's unless they name another state.
    private static let municipalWords = ["township", "borough", "village", "city of", "town of"]
    private static let otherStates = [
        "pennsylvania", "new york", "michigan", "nevada", "california", "delaware", "connecticut",
    ]

    /// Whether a row is addressed to a New Jersey public agency: the state
    /// or a county named, an NJ address or domain, or a municipality with no
    /// other state named.
    private static func isNewJerseyAgency(_ agency: String, recipient: String, words: Set<String>) -> Bool {
        if agency.contains("new jersey") || words.contains(where: { $0.hasPrefix("nj") }) { return true }
        if newJerseyCounties.contains(where: { agency.contains(" \($0) county") }) { return true }
        let address = recipient.lowercased()
        if address.contains(".nj.") || address.contains("nj.") { return true }
        let namesOtherState = otherStates.contains { agency.contains($0) || address.contains($0) }
        return !namesOtherState && municipalWords.contains { agency.contains($0) }
    }

    static func lawID(for entry: RegisterEntry) -> String {
        guard entry.isStatutory else { return otherLawID }
        let agency = " " + entry.agency.lowercased() + " "
        let subject = entry.subject.lowercased()
        let words = Set(tokens(agency + " " + entry.recipient.lowercased()))

        let looksNonFederal = nonFederalMarkers.contains { agency.contains($0) }
        let looksFederal = !looksNonFederal
            && (!federalAcronyms.isDisjoint(with: words) || federalPhrases.contains { agency.contains($0) })
        if looksFederal { return FederalFOIA.lawID }

        let saysOPRA = tokens(subject).contains("opra")
        if saysOPRA || isNewJerseyAgency(agency, recipient: entry.recipient, words: words) { return NewJerseyOPRA.lawID }
        return otherLawID
    }

    // MARK: Channel

    static func submissionMethod(forChannel channel: String) -> SubmissionMethod {
        let lowered = channel.lowercased()
        if lowered.contains("portal") || lowered.contains("web") { return .portal }
        if lowered.contains("fax") { return .fax }
        if lowered.contains("paper") || lowered.contains("mail") && !lowered.contains("email") { return .mail }
        if lowered.contains("person") { return .inPerson }
        return .email
    }

    // MARK: Status

    /// Maps the register's free-text status onto the built-in catalog.
    /// Order matters: the first rule that fires wins.
    static func status(forStatusText text: String) -> BuiltInStatus {
        let s = text.lowercased().trimmingCharacters(in: .whitespaces)
        func has(_ needles: String...) -> Bool { needles.contains { s.contains($0) } }

        if has("withdrawn", "closed at our request", "as a duplicate") { return .withdrawn }
        if s.hasPrefix("open") {
            if has("no acknowledg", "no ack") { return .submitted }
            return has("acknowledged", "accepted", "received", "certified", "processing", "fee",
                       "estimate", "due", "with ", "backlog") ? .acknowledged : .submitted
        }
        // Nothing back yet ("No reply in mail", "Auto-replies only",
        // "Unknown: no police reply") — the request is simply out.
        if s.hasPrefix("unknown") || s.isEmpty
            || has("no reply", "no police reply", "auto-repl", "automatic reply", "awaiting") {
            return .submitted
        }
        if s.hasPrefix("acknowledged") || s.hasPrefix("holding reply") || s.hasPrefix("received") {
            return .acknowledged
        }
        if has("refused") || s.hasPrefix("superseded") { return .closed }
        // Answered, then chased by the requester ("follow-up 26 Oct"): the
        // ball is back with the agency.
        if has("followed up", "follow-up sent", "chased")
            || s.range(of: #"follow-up \d"#, options: .regularExpression) != nil {
            return .awaitingResponse
        }
        if has("no records", "no responsive", "nothing of") { return .noResponsiveRecords }
        if has("denied") { return .denied }
        if has("appeal") { return .appealed }
        if has("partly answered", "partial", "partly") { return .partialResponse }
        if has("closed") {
            if has("nothing released", "deficienc", "pointed to") { return .closed }
            return has("released", "records sent", "files", "item 1 sent", "invoice", "paid", "answered", "sent")
                ? .completed : .closed
        }
        if has("answered", "granted", "released", "filled", "final action", "files available",
               "file posted", "replies", "reply", "response", "responses") { return .completed }
        if has("acknowledged", "accepted", "holding reply", "certified", "processing", "received") {
            return .acknowledged
        }
        return .submitted
    }

    // MARK: Receipts & references

    /// The agency's tracking number, or "" when the register only holds a
    /// placeholder ("none", "pending", …) or an outgoing mail id.
    static func normalizedReceipt(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        let lowered = trimmed.lowercased()
        let placeholders = ["none", "pending", "not in ", "portal number not", "n/a", "unknown"]
        if trimmed.isEmpty || placeholders.contains(where: { lowered.hasPrefix($0) }) { return "" }
        // 16-hex-digit ids are the ea outbox's own mail ids, not receipts.
        if lowered.range(of: #"^[0-9a-f]{16}$"#, options: .regularExpression) != nil { return "" }
        return trimmed
    }

    /// Hub-relative paths named in a references field ("a/b/; ea 123").
    static func hubPaths(in references: String) -> [String] {
        references
            .split(whereSeparator: { $0 == ";" || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.contains("/") && !$0.lowercased().hasPrefix("http") && !$0.contains("@") }
    }

    /// Other R-numbers a row builds on (from its links and notes).
    static func relatedIDs(in entry: RegisterEntry, excluding id: String) -> [String] {
        let text = entry.links + " " + entry.notes
        guard let regex = try? NSRegularExpression(pattern: #"R-\d{3,}"#) else { return [] }
        var seen = Set<String>()
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            let found = String(text[range])
            return found != id && seen.insert(found).inserted ? found : nil
        }
    }

    private static let monthNumbers: [String: Int] = [
        "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
        "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12,
    ]

    /// A due date the agency stated, as quoted in the status
    /// ("due 15 Dec 2026", "reply due about 14 Dec 2026", "due 12/2").
    static func statedDueDate(in statusText: String, filedOn: Date?, calendar: Calendar = .current) -> Date? {
        let s = statusText.lowercased()
        let named = #"due (?:about |by |on )?(\d{1,2}) (jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?(?: (\d{4}))?"#
        if let match = firstMatch(named, in: s) {
            let day = Int(match[1]) ?? 0
            let month = monthNumbers[match[2]] ?? 0
            let year = Int(match[3]) ?? inferredYear(month: month, filedOn: filedOn, calendar: calendar)
            return calendar.date(from: DateComponents(year: year, month: month, day: day))
        }
        let numeric = #"due (?:about |by |on )?(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?"#
        if let match = firstMatch(numeric, in: s) {
            let month = Int(match[1]) ?? 0
            let day = Int(match[2]) ?? 0
            var year = Int(match[3]) ?? inferredYear(month: month, filedOn: filedOn, calendar: calendar)
            if year < 100 { year += 2000 }
            guard (1...12).contains(month) else { return nil }
            return calendar.date(from: DateComponents(year: year, month: month, day: day))
        }
        return nil
    }

    /// Year for a month quoted without one: the filing year, rolled over
    /// when the month is earlier than the filing month.
    private static func inferredYear(month: Int, filedOn: Date?, calendar: Calendar) -> Int {
        guard let filedOn else { return calendar.component(.year, from: .now) }
        let year = calendar.component(.year, from: filedOn)
        return month < calendar.component(.month, from: filedOn) ? year + 1 : year
    }

    private static func firstMatch(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else {
            return nil
        }
        return (0..<match.numberOfRanges).map { i in
            Range(match.range(at: i), in: text).map { String(text[$0]) } ?? ""
        }
    }

    /// A request title from a register subject: the statute prefix the
    /// law badge already shows is dropped ("OPRA request: x" → "X").
    static func cleanTitle(_ subject: String) -> String {
        let prefix = #"^(?:OPRA|FOIA/PA|FOIA|FOI|FOIPA|eFOIPA|Public records|Records request)(?: request)?\s*:\s*"#
        var title = subject.replacingOccurrences(of: prefix, with: "", options: [.regularExpression, .caseInsensitive])
        title = title.trimmingCharacters(in: .whitespaces)
        guard let first = title.first, first.isLowercase else { return title.isEmpty ? subject : title }
        return first.uppercased() + title.dropFirst()
    }

    // MARK: Tokens (shared with the matcher)

    private static let monthWords: [String: String] = [
        "january": "jan", "february": "feb", "march": "mar", "april": "apr", "june": "jun",
        "july": "jul", "august": "aug", "september": "sep", "sept": "sep", "october": "oct",
        "november": "nov", "december": "dec",
    ]

    /// Lowercased alphanumeric words with month names shortened, so
    /// "July 3" and "3 Jul" compare equal.
    static func tokens(_ text: String) -> [String] {
        text.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map { monthWords[String($0)] ?? String($0) }
    }
}
