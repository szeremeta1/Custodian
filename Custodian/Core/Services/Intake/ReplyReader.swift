//
//  ReplyReader.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Reads an agency's reply and says what it would change on the request:
//  acknowledged, an extension, a date the agency says it will answer by,
//  a fee, exemptions claimed, pages released and withheld, and how the
//  request came out. It only proposes. Nothing here writes to a request;
//  `ResponseIntakeService` applies the proposals the user accepts,
//  through the workflow service.
//
//  Everything happens on this Mac, over text the app already holds (a
//  PDF's text layer, Vision OCR, an email's body): phrases, patterns and
//  the law provider's own catalogs. Every date an extension lands on
//  comes from the deadline engine.
//

import Foundation

/// The reply as text, however it arrived.
nonisolated struct ReplyDocument: Sendable {
    /// The file's name or the email's subject, for the user.
    var name: String
    var text: String
    var isEmail: Bool
    /// When it was sent, when the document itself says (an email's Date
    /// header). A letter's date is read from its text.
    var date: Date?

    init(name: String, text: String, isEmail: Bool = false, date: Date? = nil) {
        self.name = name
        self.text = text
        self.isEmail = isEmail
        self.date = date
    }
}

/// What a reply is read against: the request as it stands, so nothing
/// already recorded is proposed again.
nonisolated struct ReplyFacts: Sendable {
    var lawID: String
    var submittedAt: Date?
    var statutoryDueAt: Date?
    var effectiveDueAt: Date?
    var extendedDueAt: Date?
    var agencyStatedDueAt: Date?
    var acknowledgedAt: Date?
    /// Whether the request's status is a closed one.
    var isResolved: Bool
    var statusKey: String
    var feeAmounts: [Decimal]
    var exemptionCodes: [String]

    init(
        lawID: String,
        submittedAt: Date? = nil,
        statutoryDueAt: Date? = nil,
        effectiveDueAt: Date? = nil,
        extendedDueAt: Date? = nil,
        agencyStatedDueAt: Date? = nil,
        acknowledgedAt: Date? = nil,
        isResolved: Bool = false,
        statusKey: String = BuiltInStatus.draft.rawValue,
        feeAmounts: [Decimal] = [],
        exemptionCodes: [String] = []
    ) {
        self.lawID = lawID
        self.submittedAt = submittedAt
        self.statutoryDueAt = statutoryDueAt
        self.effectiveDueAt = effectiveDueAt
        self.extendedDueAt = extendedDueAt
        self.agencyStatedDueAt = agencyStatedDueAt
        self.acknowledgedAt = acknowledgedAt
        self.isResolved = isResolved
        self.statusKey = statusKey
        self.feeAmounts = feeAmounts
        self.exemptionCodes = exemptionCodes
    }
}

/// One change a reply would make. Each maps to one workflow step.
nonisolated enum ReplyChange: Sendable, Equatable {
    /// Mark the request acknowledged on the day of the reply.
    case acknowledge
    /// Record an extension to `until`, under a statutory tier when the
    /// letter invokes one (`tierID` is empty otherwise).
    case extend(until: Date, tierID: String)
    /// Note the date the agency says it will answer by.
    case statedDue(Date)
    case fee(amount: Decimal, kind: FeeKind)
    case exemption(code: String, name: String)
    case release(inFull: Int, inPart: Int, withheld: Int)
    case respond(ResponseOutcome)

    /// The order changes are applied in: the outcome last, because it
    /// can close the request.
    var order: Int {
        switch self {
        case .acknowledge: 0
        case .extend: 1
        case .statedDue: 2
        case .fee: 3
        case .exemption: 4
        case .release: 5
        case .respond: 6
        }
    }
}

nonisolated struct ReplyProposal: Identifiable, Sendable, Equatable {
    /// Stable within one reading ("acknowledge", "exemption-foia-b6").
    var id: String
    var change: ReplyChange
    /// The words in the reply the proposal comes from.
    var evidence: String
}

/// One reply, read: what it is, when it was sent and what it proposes.
nonisolated struct ReplyReading: Identifiable, Sendable, Equatable {
    var id = UUID()
    var documentName: String
    var kind: DocumentKind
    /// The day the reply is dated; proposals are recorded as of it.
    var replyDate: Date
    var proposals: [ReplyProposal]
}

nonisolated extension ReplyReading {
    /// One line for the suggestion banner: "“Denial letter.pdf” suggests
    /// 2 updates", or "3 replies suggest 5 updates".
    static func summary(of readings: [ReplyReading]) -> String {
        let count = readings.reduce(0) { $0 + $1.proposals.count }
        let updates = count == 1 ? "1 update" : "\(count) updates"
        if readings.count == 1, let only = readings.first {
            return "“\(only.documentName)” suggests \(updates)"
        }
        return "\(readings.count) replies suggest \(updates)"
    }
}

struct ReplyReader {
    let deadlineEngine: DeadlineEngine

    private var calendar: Calendar { deadlineEngine.calendar }

    /// Reads `document` against `facts`. `today` bounds the reply date: a
    /// letter can't be dated in the future.
    func read(_ document: ReplyDocument, facts: ReplyFacts, today: Date = .now) -> ReplyReading {
        let letter = Letter(text: String(document.text.prefix(60_000)))
        let lowered = letter.text.lowercased()
        let dates = ReplyDateFinder.dates(in: letter.text, calendar: calendar)
        let replyDate = dateOfReply(document, letter: letter, dates: dates, today: today)
        let kind = DocumentClassifier.kind(fileName: document.name, text: letter.text, isEmail: document.isEmail)
        let law = deadlineEngine.lawRegistry.law(id: facts.lawID)
        let isWaiting = facts.submittedAt != nil && !facts.isResolved

        var proposals: [ReplyProposal] = []

        if isWaiting, facts.acknowledgedAt == nil, let range = letter.firstRange(of: Self.acknowledgementPhrases) {
            proposals.append(ReplyProposal(id: "acknowledge", change: .acknowledge, evidence: letter.sentence(around: range)))
        }

        let extensionTrigger = letter.firstRange(of: Self.extensionPhrases) ?? Self.extensionDayCount(in: letter.text)?.range
        if isWaiting, let trigger = extensionTrigger,
           let proposal = extensionProposal(letter: letter, trigger: trigger, dates: dates, replyDate: replyDate, facts: facts, law: law) {
            proposals.append(proposal)
        }

        // A letter that asks for more time states an extension, not an
        // estimate; only other letters are read for a stated due date.
        if extensionTrigger == nil, !facts.isResolved,
           let proposal = statedDueProposal(letter: letter, dates: dates, replyDate: replyDate, facts: facts) {
            proposals.append(proposal)
        }

        let amount = DocumentClassifier.labeledFee(in: letter.text)
            ?? (kind == .invoice ? DocumentClassifier.feeAmount(in: letter.text) : nil)
        if let amount, !facts.feeAmounts.contains(amount) {
            let feeKind: FeeKind = lowered.contains("estimate") ? .estimated : .charged
            let range = letter.firstRange(of: Self.feePhrases)
            proposals.append(ReplyProposal(
                id: "fee", change: .fee(amount: amount, kind: feeKind),
                evidence: range.map { letter.sentence(around: $0) } ?? ""
            ))
        }

        if let law, Self.withholdingWords.contains(where: { lowered.contains($0) }) {
            for descriptor in law.exemptionsCited(in: letter.text) where !facts.exemptionCodes.contains(descriptor.id) {
                proposals.append(ReplyProposal(
                    id: "exemption-\(descriptor.id)",
                    change: .exemption(code: descriptor.id, name: descriptor.name),
                    evidence: descriptor.citation
                ))
            }
        }

        if facts.submittedAt != nil, let pages = Self.releasedPages(in: letter.text) {
            proposals.append(ReplyProposal(
                id: "release",
                change: .release(inFull: pages.inFull, inPart: pages.inPart, withheld: pages.withheld),
                evidence: letter.sentence(around: pages.range)
            ))
        }

        if isWaiting, let stated = outcomeStated(in: letter), facts.statusKey != stated.outcome.statusKey {
            proposals.append(ReplyProposal(
                id: "respond", change: .respond(stated.outcome), evidence: letter.sentence(around: stated.range)
            ))
        }

        return ReplyReading(documentName: document.name, kind: kind, replyDate: replyDate, proposals: proposals)
    }

    // MARK: The reply's date

    /// An email's own date, else the first date near the top of the
    /// letter, else today.
    private func dateOfReply(_ document: ReplyDocument, letter: Letter, dates: [ReplyDateFinder.Found], today: Date) -> Date {
        let todayStart = calendar.startOfDay(for: today)
        if let sent = document.date {
            return calendar.startOfDay(for: sent)
        }
        let heading = dates.first { found in
            found.date <= todayStart
                && letter.text.distance(from: letter.text.startIndex, to: found.range.lowerBound) < 400
        }
        return heading?.date ?? todayStart
    }

    // MARK: Extensions

    private func extensionProposal(
        letter: Letter,
        trigger: Range<String.Index>,
        dates: [ReplyDateFinder.Found],
        replyDate: Date,
        facts: ReplyFacts,
        law: (any PublicRecordsLaw)?
    ) -> ReplyProposal? {
        let tier = law?.extensionTiers.first { Self.names($0, in: letter) }

        // The letter's own date wins; then the tier the law defines; then
        // a number of days counted on from the current due date.
        var until = Self.deadlineNamed(in: letter, dates: dates, after: replyDate)
        if until == nil, let tier, let filed = facts.submittedAt {
            until = deadlineEngine.extensionDueDate(forSubmissionOn: filed, tier: tier, lawID: facts.lawID, noticeOn: replyDate)
        }
        if until == nil, let count = Self.extensionDayCount(in: letter.text), let due = facts.effectiveDueAt {
            until = deadlineEngine.date(byAdding: window(for: count, law: law), to: due, lawID: facts.lawID)
        }

        guard let until, until > replyDate else { return nil }
        if let recorded = facts.extendedDueAt, calendar.isDate(recorded, inSameDayAs: until) { return nil }
        return ReplyProposal(
            id: "extend",
            change: .extend(until: until, tierID: tier?.id ?? ""),
            evidence: letter.sentence(around: trigger)
        )
    }

    /// Days the letter doesn't call business or calendar days are counted
    /// the way the law counts its own response period.
    private func window(for count: ExtensionDayCount, law: (any PublicRecordsLaw)?) -> ResponsePeriod {
        switch count.unit {
        case .business: return .businessDays(count.days)
        case .calendar: return .calendarDays(count.days)
        case .unstated:
            if let period = law?.responsePeriod, case .calendarDays = period { return .calendarDays(count.days) }
            return .businessDays(count.days)
        }
    }

    /// Whether the letter invokes a statutory tier by name ("unusual
    /// circumstances").
    private static func names(_ tier: ExtensionTier, in letter: Letter) -> Bool {
        let name = tier.name.prefix(while: { $0 != "(" && $0 != ":" }).trimmingCharacters(in: .whitespaces)
        guard name.split(separator: " ").count >= 2 else { return false }
        return letter.text.range(of: name, options: .caseInsensitive) != nil
    }

    /// The new date an extension letter names: the first date after the
    /// reply's own that follows "until", "by", "on or before" and the
    /// like, or the only later date in the letter.
    private static func deadlineNamed(in letter: Letter, dates: [ReplyDateFinder.Found], after replyDate: Date) -> Date? {
        let later = dates.filter { $0.date > replyDate }
        let leadIns = [" until ", " by ", " before ", " no later than ", " to ", " through ", " on "]
        for found in later {
            let before = " " + letter.text[..<found.range.lowerBound].suffix(30).lowercased()
            if leadIns.contains(where: { before.contains($0) }) { return found.date }
        }
        let distinct = Set(later.map(\.date))
        return distinct.count == 1 ? distinct.first : nil
    }

    struct ExtensionDayCount {
        enum Unit { case business, calendar, unstated }
        var days: Int
        var unit: Unit
        var range: Range<String.Index>
    }

    private static let numberWords: [String: Int] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
        "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "twenty": 20,
        "thirty": 30, "forty-five": 45, "sixty": 60, "ninety": 90,
    ]

    /// "an additional five (5) business days", "ten additional working
    /// days", "an extension of 14 calendar days".
    static func extensionDayCount(in text: String) -> ExtensionDayCount? {
        let number = #"(\d{1,3}|"# + numberWords.keys.sorted().joined(separator: "|") + #")(?:\s*\(\d{1,3}\))?"#
        let unit = #"\s+(?:(business|working|calendar)\s+)?days?\b"#
        let patterns = [
            #"\badditional\s+"# + number + unit,
            #"\b"# + number + #"\s+(?:additional|more)"# + unit,
            #"\bexten\w*\s+(?:of|by)\s+(?:up\s+to\s+)?(?:an?\s+additional\s+)?"# + number + unit,
        ]
        let found = patterns.compactMap { TextPattern.matches($0, in: text).first }
            .min { $0.range.lowerBound < $1.range.lowerBound }
        guard let found, let written = TextPattern.group(1, of: found)?.lowercased(),
              let days = Int(written) ?? numberWords[written], (1...365).contains(days) else { return nil }
        let unitWritten = TextPattern.group(2, of: found)?.lowercased()
        let counted: ExtensionDayCount.Unit = switch unitWritten ?? "" {
        case "business", "working": .business
        case "calendar": .calendar
        default: .unstated
        }
        return ExtensionDayCount(days: days, unit: counted, range: found.range)
    }

    // MARK: A date the agency states

    private func statedDueProposal(
        letter: Letter,
        dates: [ReplyDateFinder.Found],
        replyDate: Date,
        facts: ReplyFacts
    ) -> ReplyProposal? {
        guard let phrase = letter.firstRange(of: Self.statedDuePhrases) else { return nil }
        let stated = dates.first { found in
            found.date > replyDate
                && found.range.lowerBound >= phrase.upperBound
                && letter.text.distance(from: phrase.upperBound, to: found.range.lowerBound) <= 160
        }
        guard let stated else { return nil }
        for recorded in [facts.agencyStatedDueAt, facts.extendedDueAt, facts.effectiveDueAt].compactMap({ $0 })
        where calendar.isDate(recorded, inSameDayAs: stated.date) {
            return nil
        }
        return ReplyProposal(id: "stated-due", change: .statedDue(stated.date), evidence: letter.sentence(around: phrase))
    }

    // MARK: Pages

    /// The page counts a letter gives, by what happened to the pages: "40
    /// pages are released in full, 12 pages are released in part, and 5
    /// pages are withheld". A count with nothing said about it ("we
    /// reviewed 57 pages") isn't counted.
    static func releasedPages(in text: String) -> (inFull: Int, inPart: Int, withheld: Int, range: Range<String.Index>)? {
        let matches = TextPattern.matches(#"\b(\d{1,3}(?:,\d{3})+|\d+)\s+pages?\b"#, in: text)
        var inFull = 0, inPart = 0, withheld = 0
        var first: Range<String.Index>?
        for (index, match) in matches.enumerated() {
            guard let digits = TextPattern.group(1, of: match),
                  let count = Int(digits.replacingOccurrences(of: ",", with: "")),
                  count > 0, count < 1_000_000 else { continue }
            // "we are releasing 40 pages": the words just before, back to
            // the last comma, full stop or the previous count.
            let previousEnd = index > 0 ? matches[index - 1].range.upperBound : text.startIndex
            let lead = text[previousEnd..<match.range.lowerBound].suffix(50)
            let before = lead.split(omittingEmptySubsequences: false, whereSeparator: { ".,;\n".contains($0) }).last ?? ""
            // "40 pages are released in full": the words after, up to the
            // end of the sentence or the next count.
            let nextStart = index + 1 < matches.count ? matches[index + 1].range.lowerBound : text.endIndex
            let after = text[match.range.upperBound..<nextStart].prefix(90).prefix(while: { !".;\n".contains($0) })

            guard let disposition = disposition(of: before) ?? disposition(of: after) else { continue }
            switch disposition {
            case .inFull: inFull += count
            case .inPart: inPart += count
            case .withheld: withheld += count
            }
            if first == nil { first = match.range }
        }
        guard let first, inFull + inPart + withheld > 0 else { return nil }
        return (inFull, inPart, withheld, first)
    }

    private enum PageDisposition { case inFull, inPart, withheld }

    private static func disposition(of clause: Substring) -> PageDisposition? {
        let words = clause.lowercased()
        if words.contains("in part") || words.contains("partial") || words.contains("redact") { return .inPart }
        if words.contains("withh") { return .withheld }
        let released = ["releas", "provid", "enclos", "produc", "disclos", "attach", "in full", "entirety"]
        return released.contains(where: { words.contains($0) }) ? .inFull : nil
    }

    // MARK: Outcome

    /// How the letter says the request came out. No records and an
    /// interim release are checked first: "no responsive records" is not
    /// a denial, and a first release is not a final one.
    private func outcomeStated(in letter: Letter) -> (outcome: ResponseOutcome, range: Range<String.Index>)? {
        if let range = letter.firstRange(of: Self.noRecordsPhrases) { return (.noRecords, range) }
        if let range = letter.firstRange(of: Self.interimPhrases) { return (.partial, range) }
        if let range = letter.firstRange(of: Self.partialGrantPhrases) { return (.complete, range) }
        if let range = letter.firstRange(of: Self.denialPhrases) { return (.denied, range) }
        if let range = letter.firstRange(of: Self.completePhrases) { return (.complete, range) }
        return nil
    }

    // MARK: Phrases

    private static let acknowledgementPhrases = [
        "acknowledg", "we have received your", "we received your", "receipt of your request",
        "has been received", "was received by", "confirmation of receipt", "your request has been assigned",
    ]

    private static let extensionPhrases = [
        "extension of time", "an extension", "extension until", "extension to ", "extension is",
        "extending the", "extend the time", "extend the deadline", "extend our", "extended to", "extended until",
        "additional time", "unusual circumstances", "will need until", "require until",
    ]

    private static let statedDuePhrases = [
        "anticipate", "estimated completion", "estimated date of completion", "expected completion",
        "expect to respond", "expect to complete", "expect a response", "will respond by",
        "will be completed by", "will provide a response by",
    ]

    private static let feePhrases = [
        "amount due", "total due", "balance due", "total:", "fee of", "estimated cost", "$",
    ]

    /// Words that show the letter withholds something; without one, a
    /// citation is not read as an exemption claimed.
    private static let withholdingWords = ["withh", "exempt", "redact", "denied", "denial", "deny", "not subject to"]

    private static let noRecordsPhrases = [
        "no responsive records", "no records responsive", "no records were located", "no records were found",
        "did not locate any", "unable to locate any", "no such records", "no records exist",
        "does not have any records", "does not maintain",
    ]

    private static let interimPhrases = [
        "interim release", "interim response", "partial response", "partial release", "first release",
        "rolling basis", "additional records will", "remaining records will",
    ]

    private static let partialGrantPhrases = ["granted in part", "denied in part"]

    private static let denialPhrases = [
        "request is denied", "request has been denied", "request is hereby denied", "request must be denied",
        "deny your request", "denying your request", "denied in its entirety", "denied in full",
        "denial of access", "denial of your request",
    ]

    private static let completePhrases = [
        "final response", "this completes", "this concludes", "enclosed please find", "please find enclosed",
        "please find attached", "attached please find", "records are attached", "records are enclosed",
        "attached are the", "enclosed are the", "granted in full", "request is granted",
    ]
}

// MARK: - The letter's text

/// A reply's text with the two things every rule needs: where a phrase
/// first appears, and the sentence around it to show the user.
nonisolated struct Letter: Sendable {
    let text: String

    /// The earliest place any of `phrases` appears, ignoring case.
    func firstRange(of phrases: [String]) -> Range<String.Index>? {
        phrases.compactMap { text.range(of: $0, options: .caseInsensitive) }
            .min { $0.lowerBound < $1.lowerBound }
    }

    /// The sentence around `range`, on one line, for the user to check
    /// the proposal against. Capped so a letter with no full stops still
    /// gives a short quote.
    func sentence(around range: Range<String.Index>) -> String {
        var start = range.lowerBound
        var steps = 0
        while start > text.startIndex, steps < 140 {
            let previous = text.index(before: start)
            if text[previous].isNewline { break }
            if text[previous].isWhitespace, previous > text.startIndex, endsSentence(at: text.index(before: previous)) { break }
            start = previous
            steps += 1
        }
        var end = range.upperBound
        steps = 0
        while end < text.endIndex, steps < 220 {
            if text[end].isNewline { break }
            if endsSentence(at: end) {
                let next = text.index(after: end)
                if next == text.endIndex || text[next].isWhitespace {
                    end = next
                    break
                }
            }
            end = text.index(after: end)
            steps += 1
        }
        return text[start..<end].split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// A full stop, question mark or exclamation mark that ends a
    /// sentence: one after a lower-case letter, a digit or a bracket, so
    /// the stops inside "U.S.C." and "N.J.S.A." don't count.
    private func endsSentence(at index: String.Index) -> Bool {
        let mark = text[index]
        guard mark == "." || mark == "!" || mark == "?", index > text.startIndex else { return false }
        let before = text[text.index(before: index)]
        return before.isLowercase || before.isNumber || before == ")"
    }
}
