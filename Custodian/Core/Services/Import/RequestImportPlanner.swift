//
//  RequestImportPlanner.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The dry run for importing requests from a table. Given the rows, the
//  column mapping and the user's choices (status wording, agency names),
//  it decides for every row whether it is new, a request Custodian
//  already has (and whether it would fill anything in), something that
//  only looks similar and needs a person to decide, or unusable. Nothing
//  is written here; `ImportEngine.applyRequests` does that, row by row as
//  planned. Pure and nonisolated, so it is fully unit-testable.
//

import Foundation

// MARK: - Inputs

/// What the planner needs to know about a request already in the library.
nonisolated struct ExistingRequestSummary: Sendable, Identifiable {
    var uid: UUID
    var title: String
    var agencyName: String
    var confirmationNumber: String
    var filedAt: Date?
    /// Fields that already hold a value, so a merge won't touch them.
    var filledFields: Set<ImportField>

    var id: UUID { uid }
}

/// How the user resolved an agency name written in the sheet.
nonisolated enum AgencyResolution: Sendable, Hashable {
    /// Use the library's agency with this name.
    case existing(String)
    /// Create (or reuse, within this import) an agency with this name.
    case new(String)

    var name: String {
        switch self {
        case .existing(let name), .new(let name): name
        }
    }
}

nonisolated struct RequestImportOptions: Sendable {
    var mapping: ImportMapping
    /// Normalized status wording (`StatusMapper.normalized`) → status key.
    var statusKeys: [String: String] = [:]
    /// Agency name as written → what it resolves to. Names missing here
    /// are used as written.
    var agencies: [String: AgencyResolution] = [:]
    /// The law for rows that don't say, and whose agency doesn't either.
    var defaultLawID: String = NewJerseyOPRA.lawID
}

// MARK: - Outputs

nonisolated enum ImportSkipReason: Sendable, Equatable {
    case noTitle
    case blank
    case alreadyInLibrary
    case repeatsEarlierRow(Int)

    var description: String {
        switch self {
        case .noTitle: "No title"
        case .blank: "Empty row"
        case .alreadyInLibrary: "Already in Custodian, nothing new to add"
        case .repeatsEarlierRow(let row): "Same as row \(row)"
        }
    }
}

/// What the planner suggests for a row. The user can override it with a
/// `RequestRowDecision`.
nonisolated enum RequestRowAction: Sendable, Equatable {
    case add
    /// Same request as `uid`: fill these empty fields on it.
    case merge(UUID, fields: [ImportField])
    case skip(ImportSkipReason)
    /// Looks like these requests; a person decides.
    case review([UUID])
}

/// The user's call for a row, overriding the suggestion.
nonisolated enum RequestRowDecision: Sendable, Hashable {
    case add
    case skip
    case merge(UUID)
}

/// A row as Custodian will store it.
nonisolated struct ImportedRequestValues: Sendable, Equatable {
    var title = ""
    var agencyName = ""
    var agencyIsNew = false
    var lawID = ""
    var statusKey: String?
    var statusText = ""
    var filedAt: Date?
    var dueAt: Date?
    var dueSource: ImportedDueDateSource?
    var completedAt: Date?
    var acknowledgedAt: Date?
    var responseAt: Date?
    var confirmationNumber = ""
    var workspaceName = ""
    var uid: UUID?
}

nonisolated struct PlannedRequestRow: Sendable, Identifiable {
    /// Zero-based index into the preview's rows.
    var index: Int
    var values: ImportedRequestValues
    var suggestion: RequestRowAction
    /// Why the suggestion: "Same confirmation number (W123456)".
    var reason: String

    var id: Int { index }
    /// One-based row number as a spreadsheet shows it (header is row 1).
    var sheetRowNumber: Int { index + 2 }
}

nonisolated struct RequestImportCounts: Sendable, Equatable {
    var add = 0
    var update = 0
    var skip = 0
    var needsReview = 0
}

nonisolated struct RequestImportPlan: Sendable {
    var rows: [PlannedRequestRow]

    /// The action a row will take once the user's decisions are applied.
    /// An undecided review row is skipped, so nothing is guessed.
    func action(for row: PlannedRequestRow, decisions: [Int: RequestRowDecision]) -> RequestRowAction {
        switch decisions[row.index] {
        case .add: return .add
        case .skip: return .skip(.alreadyInLibrary)
        case .merge(let uid):
            if case .merge(let planned, let fields) = row.suggestion, planned == uid { return .merge(uid, fields: fields) }
            return .merge(uid, fields: [])
        case nil: return row.suggestion
        }
    }

    /// "Will add N, update N, skip N, needs review N". Blank rows aren't counted.
    func counts(decisions: [Int: RequestRowDecision] = [:]) -> RequestImportCounts {
        var counts = RequestImportCounts()
        for row in rows {
            if case .skip(.blank) = row.suggestion, decisions[row.index] == nil { continue }
            switch action(for: row, decisions: decisions) {
            case .add: counts.add += 1
            case .merge: counts.update += 1
            case .skip: counts.skip += 1
            case .review: counts.needsReview += 1
            }
        }
        return counts
    }
}

/// An agency name from the sheet and what it most likely is.
nonisolated struct AgencySuggestion: Sendable, Identifiable {
    var written: String
    var rowCount: Int
    var suggested: AgencyResolution
    var confidence: Double
    var reason: String

    var id: String { written }
    var isConfident: Bool { confidence >= AgencyMatcher.automatic }
}

// MARK: - Planner

nonisolated enum RequestImportPlanner {
    /// Fields a merge may fill on an existing request when they are empty.
    static let mergeableFields: [ImportField] = [
        .requestText, .confirmationNumber, .submittedDate, .dueDate, .completedDate, .acknowledgedDate,
        .responseDate, .custodianName, .municipality, .county, .referenceURL, .recordsReceived, .assignedTo,
        .submissionMethod, .statusName,
    ]

    /// Laws a sheet's wording names, or nil when it names none.
    static func lawID(forStatuteText text: String) -> String? {
        let s = text.lowercased()
        if s.contains("opra") || s.contains("new jersey") || s.contains("n.j.") || s.contains("47:1a") { return NewJerseyOPRA.lawID }
        if s.contains("foia") || s.contains("federal") || s.contains("552") || s.contains("freedom of information") { return FederalFOIA.lawID }
        return nil
    }

    // MARK: Agencies

    /// Every agency name in the sheet with a suggestion: an existing
    /// agency (same name, abbreviation, or nearly the same), the first
    /// spelling of a near-duplicate earlier in the sheet, or new.
    static func agencySuggestions(
        preview: ImportPreview,
        mapping: ImportMapping,
        existingAgencyNames: [String]
    ) -> [AgencySuggestion] {
        var order: [String] = []
        var counts: [String: Int] = [:]
        for row in preview.rows {
            guard let name = mapping.value(.agencyName, in: row) else { continue }
            if counts[name] == nil { order.append(name) }
            counts[name, default: 0] += 1
        }

        let existing = AgencyMatcher(names: existingAgencyNames)
        var suggestions: [AgencySuggestion] = []
        var newNames: [String] = []
        for name in order {
            if let match = existing.bestMatch(for: name) {
                suggestions.append(AgencySuggestion(
                    written: name, rowCount: counts[name] ?? 0,
                    suggested: .existing(existingAgencyNames[match.index]),
                    confidence: match.confidence,
                    reason: match.confidence == 1 ? "Already in Custodian" : "\(match.reason) as “\(existingAgencyNames[match.index])”"
                ))
            } else if let match = AgencyMatcher(names: newNames).bestMatch(for: name) {
                suggestions.append(AgencySuggestion(
                    written: name, rowCount: counts[name] ?? 0,
                    suggested: .new(newNames[match.index]),
                    confidence: match.confidence,
                    reason: "\(match.reason) as “\(newNames[match.index])” in this file"
                ))
            } else {
                newNames.append(name)
                suggestions.append(AgencySuggestion(
                    written: name, rowCount: counts[name] ?? 0,
                    suggested: .new(name), confidence: 1, reason: "New agency"
                ))
            }
        }
        return suggestions
    }

    /// The resolutions to use by default: confident suggestions as
    /// suggested, the rest kept as written (a new agency) until the user
    /// accepts the merge.
    static func defaultAgencyResolutions(_ suggestions: [AgencySuggestion]) -> [String: AgencyResolution] {
        var result: [String: AgencyResolution] = [:]
        for suggestion in suggestions {
            result[suggestion.written] = suggestion.isConfident ? suggestion.suggested : .new(suggestion.written)
        }
        return result
    }

    // MARK: Statuses

    /// The status table: each distinct wording with its suggested key.
    static func statusSuggestions(
        preview: ImportPreview,
        mapping: ImportMapping,
        catalog: [(key: String, name: String)]
    ) -> [(text: String, count: Int, key: String?)] {
        let values = preview.rows.compactMap { mapping.value(.statusName, in: $0) }
        return StatusMapper.distinctStatuses(in: values).map { entry in
            (entry.text, entry.count, StatusMapper.suggestedKey(for: entry.text, catalog: catalog))
        }
    }

    // MARK: Rows

    /// Plans every row. `dueDate` computes a statutory due date for a
    /// filing date under a law (the deadline engine).
    static func plan(
        preview: ImportPreview,
        options: RequestImportOptions,
        existing: [ExistingRequestSummary],
        existingAgencyLaws: [String: String] = [:],
        dueDate: (Date, String) -> Date?
    ) -> RequestImportPlan {
        let index = DuplicateFinder(existing: existing)
        var seen = DuplicateFinder(existing: [])
        var rows: [PlannedRequestRow] = []

        for (rowIndex, row) in preview.rows.enumerated() {
            let mapping = options.mapping
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                rows.append(PlannedRequestRow(index: rowIndex, values: ImportedRequestValues(), suggestion: .skip(.blank), reason: ""))
                continue
            }
            var values = ImportedRequestValues()
            values.title = mapping.value(.title, in: row) ?? ""
            let writtenAgency = mapping.value(.agencyName, in: row) ?? ""
            let resolution = options.agencies[writtenAgency]
            values.agencyName = resolution?.name ?? writtenAgency
            if case .existing = resolution {} else { values.agencyIsNew = !writtenAgency.isEmpty }
            values.confirmationNumber = mapping.value(.confirmationNumber, in: row) ?? ""
            values.uid = mapping.value(.uid, in: row).flatMap(UUID.init(uuidString:))
            values.workspaceName = mapping.value(.workspaceName, in: row) ?? ""
            values.statusText = mapping.value(.statusName, in: row) ?? ""
            if !values.statusText.isEmpty {
                values.statusKey = options.statusKeys[StatusMapper.normalized(values.statusText)]
            }
            values.lawID = mapping.value(.statute, in: row).flatMap(lawID(forStatuteText:))
                ?? existingAgencyLaws[values.agencyName].flatMap { $0.isEmpty ? nil : $0 }
                ?? options.defaultLawID
            values.filedAt = mapping.value(.submittedDate, in: row).flatMap(ImportDateParser.parse)
            values.completedAt = mapping.value(.completedDate, in: row).flatMap(ImportDateParser.parse)
            values.acknowledgedAt = mapping.value(.acknowledgedDate, in: row).flatMap(ImportDateParser.parse)
            values.responseAt = mapping.value(.responseDate, in: row).flatMap(ImportDateParser.parse)
            if let given = mapping.value(.dueDate, in: row).flatMap(ImportDateParser.parse) {
                values.dueAt = given
                values.dueSource = .given
            } else if let filed = values.filedAt, let computed = dueDate(filed, values.lawID) {
                values.dueAt = computed
                values.dueSource = .computed
            }

            guard !values.title.isEmpty else {
                rows.append(PlannedRequestRow(index: rowIndex, values: values, suggestion: .skip(.noTitle), reason: "This row has no title."))
                continue
            }

            // Earlier in the same file?
            if let earlier = seen.exactMatch(for: values) {
                let earlierRow = Int(earlier.match.title) ?? 0
                rows.append(PlannedRequestRow(
                    index: rowIndex, values: values,
                    suggestion: .skip(.repeatsEarlierRow(earlierRow)),
                    reason: "\(earlier.reason) as row \(earlierRow)."
                ))
                continue
            }
            seen.add(ExistingRequestSummary(
                uid: UUID(), title: String(rowIndex + 2), agencyName: values.agencyName,
                confirmationNumber: values.confirmationNumber, filedAt: values.filedAt, filledFields: []
            ), matchingTitle: values.title)

            if let exact = index.exactMatch(for: values) {
                let fields = mergeableFields.filter { field in
                    !exact.match.filledFields.contains(field) && mapping.value(field, in: row) != nil
                }
                rows.append(PlannedRequestRow(
                    index: rowIndex, values: values,
                    suggestion: fields.isEmpty ? .skip(.alreadyInLibrary) : .merge(exact.match.uid, fields: fields),
                    reason: fields.isEmpty
                        ? "\(exact.reason) as “\(exact.match.title)”, which already has everything in this row."
                        : "\(exact.reason) as “\(exact.match.title)”. Empty fields there will be filled in: \(fields.map(\.displayName).joined(separator: ", "))."
                ))
            } else {
                let similar = index.similarMatches(for: values)
                if similar.isEmpty {
                    rows.append(PlannedRequestRow(index: rowIndex, values: values, suggestion: .add, reason: "New request."))
                } else {
                    let names = similar.prefix(2).map { "“\($0.title)”" }.joined(separator: " and ")
                    rows.append(PlannedRequestRow(
                        index: rowIndex, values: values,
                        suggestion: .review(similar.map(\.uid)),
                        reason: "Looks like \(names) at the same agency, filed around the same time."
                    ))
                }
            }
        }
        return RequestImportPlan(rows: rows)
    }
}

// MARK: - Duplicate finding

/// The dedupe tiers, strongest first: the same unique ID; the same
/// confirmation number at the same agency; the same title, agency and
/// filed date. Below those, "looks similar": the same agency, a title at
/// least 75 % alike, and filed within a week.
nonisolated struct DuplicateFinder: Sendable {
    private var requests: [ExistingRequestSummary] = []
    private var titles: [String] = []
    private var byUID: [UUID: Int] = [:]
    private var byConfirmation: [String: [Int]] = [:]
    private var byComposite: [String: Int] = [:]

    init(existing: [ExistingRequestSummary]) {
        for request in existing { add(request, matchingTitle: request.title) }
    }

    /// Adds a request. `matchingTitle` is the title compared against;
    /// `request.title` is what's reported (the planner stores row numbers there).
    mutating func add(_ request: ExistingRequestSummary, matchingTitle: String) {
        let position = requests.count
        requests.append(request)
        titles.append(Self.normalizedTitle(matchingTitle))
        byUID[request.uid] = position
        let confirmation = Self.normalizedNumber(request.confirmationNumber)
        if !confirmation.isEmpty { byConfirmation[confirmation, default: []].append(position) }
        byComposite[Self.composite(title: matchingTitle, agency: request.agencyName, filed: request.filedAt)] = position
    }

    func exactMatch(for values: ImportedRequestValues) -> (match: ExistingRequestSummary, reason: String)? {
        if let uid = values.uid, let position = byUID[uid] {
            return (requests[position], "Same request, imported before")
        }
        let confirmation = Self.normalizedNumber(values.confirmationNumber)
        if !confirmation.isEmpty, let positions = byConfirmation[confirmation] {
            for position in positions where Self.sameAgency(requests[position].agencyName, values.agencyName) {
                return (requests[position], "Same confirmation number (\(values.confirmationNumber))")
            }
        }
        if let position = byComposite[Self.composite(title: values.title, agency: values.agencyName, filed: values.filedAt)] {
            return (requests[position], "Same title, agency and filed date")
        }
        return nil
    }

    func similarMatches(for values: ImportedRequestValues) -> [ExistingRequestSummary] {
        let title = Self.normalizedTitle(values.title)
        var scored: [(ExistingRequestSummary, Double)] = []
        let mine = Self.normalizedNumber(values.confirmationNumber)
        guard !values.agencyName.isEmpty else { return [] }
        for (position, request) in requests.enumerated() {
            // Cheapest tests first: thousands of rows meet hundreds of requests.
            if let a = values.filedAt, let b = request.filedAt, abs(a.timeIntervalSince(b)) > 7 * 86_400 { continue }
            // Two different confirmation numbers are two different requests.
            let theirs = Self.normalizedNumber(request.confirmationNumber)
            if !mine.isEmpty, !theirs.isEmpty, mine != theirs { continue }
            let score = Self.titleSimilarity(title, titles[position])
            guard score >= 0.75, Self.sameAgency(request.agencyName, values.agencyName) else { continue }
            scored.append((request, score))
        }
        return scored.sorted { $0.1 > $1.1 }.map(\.0)
    }

    // MARK: Normalization

    /// Letters and digits, uppercased: "W-123 456" → "W123456".
    static func normalizedNumber(_ text: String) -> String {
        String(text.uppercased().unicodeScalars.filter(CharacterSet.alphanumerics.contains))
    }

    static func normalizedTitle(_ text: String) -> String {
        text.lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: " ")
    }

    static func sameAgency(_ a: String, _ b: String) -> Bool {
        if a.isEmpty || b.isEmpty { return true }
        if a.caseInsensitiveCompare(b) == .orderedSame { return true }
        return (AgencyMatcher(names: [a]).bestMatch(for: b)?.confidence ?? 0) >= AgencyMatcher.automatic
    }

    private static func composite(title: String, agency: String, filed: Date?) -> String {
        let day = filed.map { date -> String in
            let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
            return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
        } ?? ""
        return [normalizedTitle(title), AgencyMatcher.tokens(agency).joined(separator: " "), day].joined(separator: "\u{1F}")
    }

    /// Word-set overlap blended with character bigrams, 0…1.
    static func titleSimilarity(_ a: String, _ b: String) -> Double {
        if a == b { return 1 }
        let wordsA = Set(a.split(separator: " ")), wordsB = Set(b.split(separator: " "))
        let union = wordsA.union(wordsB).count
        let jaccard = union == 0 ? 0 : Double(wordsA.intersection(wordsB).count) / Double(union)
        func grams(_ s: String) -> [String: Int] {
            let c = Array(s)
            guard c.count > 1 else { return [:] }
            var g: [String: Int] = [:]
            for i in 0..<(c.count - 1) { g[String(c[i...i + 1]), default: 0] += 1 }
            return g
        }
        let ga = grams(a), gb = grams(b)
        let total = ga.values.reduce(0, +) + gb.values.reduce(0, +)
        var shared = 0
        for (k, v) in ga { shared += min(v, gb[k] ?? 0) }
        let dice = total == 0 ? 0 : Double(2 * shared) / Double(total)
        return max(jaccard, dice)
    }
}
