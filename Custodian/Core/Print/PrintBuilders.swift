//
//  PrintBuilders.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Turn the library's records into `PrintDocument`s: a letter, a request's
//  case file, a fax or certified-mail cover sheet, an agency summary and a
//  document index. Builders only read; they decide what is on the page
//  (honoring the profile's sections and the private-notes rule) and leave
//  how it looks to the paginator.
//

import Foundation

nonisolated enum PrintFormat {
    static func date(_ date: Date?, calendar: Calendar = .current) -> String {
        guard let date else { return "—" }
        return date.formatted(Date.FormatStyle(timeZone: calendar.timeZone).month(.abbreviated).day().year().locale(Locale(identifier: "en_US")))
    }

    static func dateTime(_ date: Date?, calendar: Calendar = .current) -> String {
        guard let date else { return "—" }
        return date.formatted(Date.FormatStyle(timeZone: calendar.timeZone).month(.abbreviated).day().year().hour().minute().locale(Locale(identifier: "en_US")))
    }

    static func money(_ amount: Decimal) -> String {
        amount.formatted(.currency(code: "USD").locale(Locale(identifier: "en_US")))
    }

    static func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }

    static let withheldNote = "[Private note withheld]"

    /// A note's text as it prints: withheld when private notes are redacted.
    static func noteText(_ text: String, profile: PrintProfile) -> String {
        profile.redactPrivateNotes ? withheldNote : text
    }
}

// MARK: - Letter

nonisolated enum LetterPrintBuilder {
    static func document(title: String, body: String, agency: String = "", reference: String = "") -> PrintDocument {
        PrintDocument(kind: .letter, title: title, reference: reference, agency: agency, blocks: [.letterBody(body)], usesLetterhead: true)
    }
}

// MARK: - Cover sheet

nonisolated enum CoverSheetStyle: String, CaseIterable, Identifiable, Sendable {
    case fax
    case certifiedMail
    case general

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .fax: "Fax"
        case .certifiedMail: "Certified Mail"
        case .general: "Hand Delivery or Mail"
        }
    }
    var heading: String {
        switch self {
        case .fax: "Fax Cover Sheet"
        case .certifiedMail: "Certified Mail Cover Sheet"
        case .general: "Transmittal"
        }
    }
}

nonisolated struct CoverSheetOptions: Equatable, Sendable {
    var style: CoverSheetStyle = .fax
    /// Pages after the cover; the sheet counts itself too.
    var pagesFollowing = 1
    var trackingNumber = ""
    var message = ""
    var urgent = false
}

nonisolated struct CoverSheetFacts: Equatable, Sendable {
    var requestTitle = ""
    var reference = ""
    var lawName = ""
    var agencyName = ""
    var custodianName = ""
    var agencyFax = ""
    var agencyEmail = ""
    var agencyAddress = ""
    var agencyPhone = ""
}

nonisolated enum CoverSheetPrintBuilder {
    static func document(facts: CoverSheetFacts, options: CoverSheetOptions, identity: PrintIdentity, now: Date = .now, calendar: Calendar = .current) -> PrintDocument {
        var blocks: [PrintBlock] = [.heading(options.style.heading, level: 1)]
        if options.urgent { blocks.append(.heading("URGENT — time-sensitive public records matter", level: 3)) }
        var to: [PrintKeyValue] = []
        if !facts.custodianName.isEmpty { to.append(.init(label: "To", value: facts.custodianName)) }
        to.append(.init(label: facts.custodianName.isEmpty ? "To" : "Agency", value: facts.agencyName))
        switch options.style {
        case .fax: to.append(.init(label: "Fax", value: facts.agencyFax))
        case .certifiedMail, .general: if !facts.agencyAddress.isEmpty { to.append(.init(label: "Address", value: facts.agencyAddress)) }
        }
        if options.style == .fax, !facts.agencyPhone.isEmpty { to.append(.init(label: "Phone", value: facts.agencyPhone)) }
        blocks.append(.keyValues(to))
        blocks.append(.rule)

        var from: [PrintKeyValue] = []
        if !identity.name.isEmpty { from.append(.init(label: "From", value: identity.name)) }
        if !identity.address.isEmpty { from.append(.init(label: "Address", value: identity.address.replacingOccurrences(of: "\n", with: ", "))) }
        if !identity.phone.isEmpty { from.append(.init(label: "Phone", value: identity.phone)) }
        if !identity.email.isEmpty { from.append(.init(label: "Email", value: identity.email)) }
        from.append(.init(label: "Date", value: PrintFormat.date(now, calendar: calendar)))
        if options.style == .fax {
            from.append(.init(label: "Pages", value: "\(options.pagesFollowing + 1) including this cover sheet"))
        } else {
            from.append(.init(label: "Enclosed", value: "\(options.pagesFollowing) page\(options.pagesFollowing == 1 ? "" : "s")"))
        }
        if options.style == .certifiedMail, !options.trackingNumber.isEmpty {
            from.append(.init(label: "Certified mail no.", value: options.trackingNumber))
        } else if !options.trackingNumber.isEmpty {
            from.append(.init(label: "Tracking no.", value: options.trackingNumber))
        }
        blocks.append(.keyValues(from))
        blocks.append(.rule)

        var re: [PrintKeyValue] = [.init(label: "Re", value: facts.requestTitle)]
        if !facts.reference.isEmpty { re.append(.init(label: "Reference no.", value: facts.reference)) }
        if !facts.lawName.isEmpty { re.append(.init(label: "Under", value: facts.lawName)) }
        blocks.append(.keyValues(re))
        if !options.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blocks.append(.space(8))
            blocks.append(.paragraph(options.message))
        }
        if options.style == .fax {
            blocks.append(.space(20))
            blocks.append(.note("If you did not receive all of the pages, or this fax reached you in error, please call the sender at the number above."))
        }
        return PrintDocument(kind: .coverSheet, title: options.style.heading, reference: facts.reference, agency: facts.agencyName, blocks: blocks)
    }
}

// MARK: - Case file

@MainActor
enum CaseFilePrintBuilder {
    static func document(
        for request: RecordsRequest,
        profile: PrintProfile,
        statusName: String,
        lawName: String,
        deadline: DeadlineAssessment? = nil,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> PrintDocument {
        let sections = profile.sections
        func day(_ date: Date?) -> String { PrintFormat.date(date, calendar: calendar) }
        let reference = [request.registerID, request.confirmationNumber].first { !$0.isEmpty } ?? ""
        var blocks: [PrintBlock] = [
            .heading(request.displayTitle, level: 1),
            .note("Case file · printed \(day(now))" + (reference.isEmpty ? "" : " · Reference \(reference)")),
        ]

        if sections.summary {
            var pairs: [PrintKeyValue] = [
                .init(label: "Agency", value: request.agency?.displayName ?? request.custodianName),
                .init(label: "Records custodian", value: request.custodianName),
                .init(label: "Law", value: lawName),
                .init(label: "Status", value: statusName),
                .init(label: "Filed", value: request.submittedAt.map { day($0) } ?? "Not yet filed"),
                .init(label: "Filed by", value: request.submittedAt == nil ? "—" : request.submissionMethod.displayName),
            ]
            if !request.confirmationNumber.isEmpty { pairs.append(.init(label: "Confirmation no.", value: request.confirmationNumber)) }
            if !request.registerID.isEmpty { pairs.append(.init(label: "Reference no.", value: request.registerID)) }
            if !request.recordsReceivedSummary.isEmpty { pairs.append(.init(label: "Records received", value: request.recordsReceivedSummary)) }
            if sections.internalTags {
                let tags = request.tagList.map(\.name).sorted().joined(separator: ", ")
                pairs.append(.init(label: "Tags", value: tags))
                if let workspace = request.workspace { pairs.append(.init(label: "Workspace", value: workspace.name)) }
                if !request.assignedTo.isEmpty { pairs.append(.init(label: "Assigned to", value: request.assignedTo)) }
            }
            blocks.append(.heading("Summary", level: 2))
            blocks.append(.keyValues(pairs))
            if !request.requestText.isEmpty {
                blocks.append(.heading("Records requested", level: 3))
                blocks.append(.paragraph(request.requestText))
            }
        }

        if sections.deadlines {
            var pairs: [PrintKeyValue] = []
            if deadline?.hasNoLegalDeadline == true {
                // No statute gives the agency a deadline: any date it named is an estimate.
                pairs.append(.init(label: "Response due", value: "No legal deadline"))
            } else if let due = request.effectiveDueDate {
                pairs.append(.init(label: "Response due", value: day(due) + (request.dueDateBasis.map { " (\($0.displayName.lowercased()))" } ?? "")))
            } else {
                pairs.append(.init(label: "Response due", value: request.submittedAt == nil ? "Starts when filed" : "No fixed deadline"))
            }
            if let standing = deadline?.summaryText, deadline?.phase != .inactive || deadline?.hasNoLegalDeadline == true {
                pairs.append(.init(label: "Standing", value: standing))
            }
            if let statutory = request.statutoryDueAt, deadline?.hasNoLegalDeadline != true, statutory != request.effectiveDueDate { pairs.append(.init(label: "Statutory date", value: day(statutory))) }
            if let extended = request.extendedDueAt { pairs.append(.init(label: "Extended to", value: day(extended))) }
            if let notice = request.extensionNoticeOn { pairs.append(.init(label: "Extension notice", value: day(notice) + (request.extensionNoticeWasLate ? " (after the original deadline)" : ""))) }
            if let stated = request.agencyStatedDueAt { pairs.append(.init(label: "Agency's stated date", value: day(stated))) }
            if let received = request.agencyReceivedAt { pairs.append(.init(label: "Agency received", value: day(received))) }
            if let ack = request.acknowledgedAt { pairs.append(.init(label: "Acknowledged", value: day(ack))) }
            if let done = request.completedAt { pairs.append(.init(label: "Resolved", value: day(done))) }
            if let reply = request.lastReplyAt { pairs.append(.init(label: "Last reply", value: day(reply))) }
            for pause in request.clockPauseList.sorted(by: { $0.startedOn < $1.startedOn }) {
                pairs.append(.init(label: "Clock stopped", value: "\(day(pause.startedOn)) – \(pause.endedOn.map { day($0) } ?? "still stopped")" + (pause.reason.isEmpty ? "" : " · \(pause.reason)")))
            }
            blocks.append(.heading("Deadlines", level: 2))
            blocks.append(.keyValues(pairs))
        }

        if sections.timeline {
            let events = request.eventList.sorted { $0.occurredAt < $1.occurredAt }
            blocks.append(.heading("Timeline", level: 2))
            if events.isEmpty {
                blocks.append(.note("No events recorded."))
            } else {
                blocks.append(.table(PrintTable(
                    columns: [.init(title: "Date", weight: 1.1), .init(title: "Event", weight: 2), .init(title: "Detail", weight: 3.4)],
                    rows: events.map { [day($0.occurredAt), $0.title, $0.detail] }
                )))
            }
        }

        if sections.correspondence {
            let emails = request.emailList.sorted { ($0.sentAt ?? $0.addedAt) < ($1.sentAt ?? $1.addedAt) }
            blocks.append(.heading("Correspondence", level: 2))
            if emails.isEmpty {
                blocks.append(.note("No correspondence filed."))
            } else {
                blocks.append(.table(PrintTable(
                    columns: [.init(title: "Date", weight: 1.1), .init(title: "Direction", weight: 1), .init(title: "From → To", weight: 2.6), .init(title: "Subject", weight: 2.6)],
                    rows: emails.map { [day($0.sentAt ?? $0.addedAt), $0.direction.displayName, "\($0.sender) → \($0.recipients)", $0.subject] }
                )))
                if sections.correspondenceBodies {
                    for email in emails where !email.bodyPreview.isEmpty {
                        blocks.append(.heading("\(email.direction.displayName) \(day(email.sentAt ?? email.addedAt)): \(email.subject)", level: 3))
                        blocks.append(.paragraph(email.bodyPreview))
                    }
                }
            }
        }

        if sections.attachmentsList {
            blocks.append(contentsOf: documentListBlocks(for: request, calendar: calendar, heading: "Documents on file"))
        }

        if sections.fees {
            let fees = request.feeList.sorted { $0.incurredAt < $1.incurredAt }
            blocks.append(.heading("Fees", level: 2))
            if fees.isEmpty {
                blocks.append(.note("No fees recorded."))
            } else {
                blocks.append(.table(PrintTable(
                    columns: [.init(title: "Date", weight: 1.1), .init(title: "Kind", weight: 1), .init(title: "Amount", weight: 1, alignsRight: true), .init(title: "Note", weight: 3.6)],
                    rows: fees.map { [day($0.incurredAt), $0.kind.displayName, PrintFormat.money($0.amount), $0.note] }
                )))
                blocks.append(.keyValues([
                    .init(label: "Charged", value: PrintFormat.money(request.feeTotal(.charged))),
                    .init(label: "Paid", value: PrintFormat.money(request.feeTotal(.paid))),
                ]))
            }
        }

        if sections.exemptionsAndAppeals {
            let claims = request.exemptionList.sorted { $0.claimedOn < $1.claimedOn }
            if !claims.isEmpty {
                blocks.append(.heading("Exemptions cited", level: 2))
                blocks.append(.table(PrintTable(
                    columns: [.init(title: "Date", weight: 1.1), .init(title: "Exemption", weight: 2.4), .init(title: "Basis stated", weight: 3), .init(title: "Outcome", weight: 1.2)],
                    rows: claims.map { [day($0.claimedOn), $0.name, $0.detail, $0.outcome.displayName] }
                )))
            }
            let appeals = request.appealList.sorted { $0.createdAt < $1.createdAt }
            if !appeals.isEmpty {
                blocks.append(.heading("Appeals", level: 2))
                for appeal in appeals {
                    var pairs: [PrintKeyValue] = [
                        .init(label: "Venue", value: appeal.venueName),
                        .init(label: "Status", value: appeal.status.displayName),
                        .init(label: "Denial", value: day(appeal.deniedOn)),
                    ]
                    if let deadline = appeal.filingDeadline { pairs.append(.init(label: "Filing deadline", value: day(deadline))) }
                    if let filed = appeal.filedOn { pairs.append(.init(label: "Filed", value: day(filed))) }
                    if !appeal.docketNumber.isEmpty { pairs.append(.init(label: "Docket no.", value: appeal.docketNumber)) }
                    if let decided = appeal.decidedOn { pairs.append(.init(label: "Decided", value: day(decided))) }
                    if !appeal.decisionSummary.isEmpty { pairs.append(.init(label: "Decision", value: appeal.decisionSummary)) }
                    if sections.notes, !appeal.notes.isEmpty { pairs.append(.init(label: "Notes", value: PrintFormat.noteText(appeal.notes, profile: profile))) }
                    blocks.append(.keyValues(pairs))
                    blocks.append(.space(4))
                }
            }
        }

        if sections.notes {
            let notes = request.notesByDate.reversed()
            blocks.append(.heading("Notes", level: 2))
            if notes.isEmpty {
                blocks.append(.note("No notes."))
            } else {
                blocks.append(.table(PrintTable(
                    columns: [.init(title: "Date", weight: 1.1), .init(title: "Note", weight: 6)],
                    rows: notes.map { [day($0.createdAt), PrintFormat.noteText($0.text, profile: profile)] }
                )))
            }
        }

        return PrintDocument(kind: .caseFile, title: "Case file: \(request.displayTitle)", reference: reference, agency: request.agency?.displayName ?? request.custodianName, blocks: blocks)
    }

    /// The heading and table of a request's documents, shared by the case file and the document index.
    static func documentListBlocks(for request: RecordsRequest, calendar: Calendar, heading: String, includeFingerprint: Bool = false) -> [PrintBlock] {
        let files = request.attachmentsByDate.reversed()
        var blocks: [PrintBlock] = [.heading(heading, level: 2)]
        if files.isEmpty {
            blocks.append(.note("No documents filed."))
            return blocks
        }
        var columns: [PrintTable.Column] = [
            .init(title: "#", weight: 0.4), .init(title: "Document", weight: 3), .init(title: "Type", weight: 1.3), .init(title: "Added", weight: 1.1), .init(title: "Size", weight: 0.9, alignsRight: true),
        ]
        if includeFingerprint { columns.append(.init(title: "SHA-256 (first 16)", weight: 2.2)) }
        let rows: [[String]] = files.enumerated().map { index, file in
            var row = [String(index + 1), file.fileName, file.documentKind?.displayName ?? file.category.displayName, PrintFormat.date(file.addedAt, calendar: calendar), PrintFormat.bytes(file.byteCount)]
            if includeFingerprint { row.append(file.sha256.isEmpty ? "—" : String(file.sha256.prefix(16))) }
            return row
        }
        blocks.append(.table(PrintTable(columns: columns, rows: rows)))
        return blocks
    }
}

// MARK: - Document index

@MainActor
enum DocumentIndexPrintBuilder {
    static func document(for request: RecordsRequest, now: Date = .now, calendar: Calendar = .current) -> PrintDocument {
        let reference = [request.registerID, request.confirmationNumber].first { !$0.isEmpty } ?? ""
        var blocks: [PrintBlock] = [
            .heading("Index of documents", level: 1),
            .note("\(request.displayTitle)" + (reference.isEmpty ? "" : " · Reference \(reference)") + " · printed \(PrintFormat.date(now, calendar: calendar))"),
        ]
        blocks.append(contentsOf: CaseFilePrintBuilder.documentListBlocks(for: request, calendar: calendar, heading: "Documents", includeFingerprint: true))
        blocks.append(.note("The fingerprint is the SHA-256 of each file as Custodian stored it; the same fingerprint later shows the file is unchanged."))
        return PrintDocument(kind: .documentIndex, title: "Index of documents: \(request.displayTitle)", reference: reference, agency: request.agency?.displayName ?? request.custodianName, blocks: blocks)
    }
}

// MARK: - Agency summary

@MainActor
enum AgencySummaryPrintBuilder {
    static func document(for agency: Agency, scorecard card: AgencyScorecard, requests: [RecordsRequest], statusName: (String) -> String, now: Date = .now, calendar: Calendar = .current) -> PrintDocument {
        var blocks: [PrintBlock] = [
            .heading(agency.displayName, level: 1),
            .note("Agency summary · printed \(PrintFormat.date(now, calendar: calendar))"),
            .heading("Contact", level: 2),
        ]
        var contact: [PrintKeyValue] = []
        if !agency.custodianName.isEmpty { contact.append(.init(label: "Records custodian", value: agency.custodianName)) }
        if !agency.mailingAddress.isEmpty { contact.append(.init(label: "Mailing address", value: agency.mailingAddress)) }
        if !agency.email.isEmpty { contact.append(.init(label: "Email", value: agency.email)) }
        if !agency.phone.isEmpty { contact.append(.init(label: "Phone", value: agency.phone)) }
        if !agency.fax.isEmpty { contact.append(.init(label: "Fax", value: agency.fax)) }
        if !agency.portalURL.isEmpty { contact.append(.init(label: "Request portal", value: agency.portalURL)) }
        if !agency.appealOfficeContact.isEmpty { contact.append(.init(label: "Appeals", value: agency.appealOfficeContact)) }
        blocks.append(.keyValues(contact.isEmpty ? [.init(label: "Contact", value: "None on file")] : contact))

        blocks.append(.heading("Track record", level: 2))
        if card.hasHistory {
            var pairs: [PrintKeyValue] = [
                .init(label: "Requests", value: "\(card.requestCount) (\(card.filedCount) filed, \(card.openCount) open, \(card.overdueCount) overdue)"),
                .init(label: "First response", value: card.medianDaysToFirstResponse.map { "\(AgencyScorecard.daysText($0)), median of \(card.answeredCount) answered" } ?? "No answers yet"),
                .init(label: "Deadlines kept", value: card.onTimeRate.map { "\(AgencyScorecard.percentText($0)) of \(card.measuredDeadlines)" } ?? "—"),
                .init(label: "Denied", value: card.denialRate.map { "\(AgencyScorecard.percentText($0)) of \(card.decidedCount) decided" } ?? "None decided yet"),
                .init(label: "Typical fee", value: card.typicalFee.map(PrintFormat.money) ?? "No fees charged"),
                .init(label: "Fees paid", value: PrintFormat.money(card.feesPaid)),
            ]
            if !card.exemptions.isEmpty {
                pairs.append(.init(label: "Exemptions cited", value: card.exemptions.prefix(6).map { "\($0.name) (\($0.claims))" }.joined(separator: "; ")))
            }
            blocks.append(.keyValues(pairs))
        } else {
            blocks.append(.note("Nothing has been filed with this agency yet."))
        }

        blocks.append(.heading("Requests", level: 2))
        let sorted = requests.sorted { ($0.submittedAt ?? $0.createdAt) > ($1.submittedAt ?? $1.createdAt) }
        if sorted.isEmpty {
            blocks.append(.note("No requests."))
        } else {
            blocks.append(.table(PrintTable(
                columns: [.init(title: "Request", weight: 3.2), .init(title: "Filed", weight: 1.1), .init(title: "Due", weight: 1.1), .init(title: "Status", weight: 1.5)],
                rows: sorted.map { [$0.displayTitle, PrintFormat.date($0.submittedAt, calendar: calendar), PrintFormat.date($0.effectiveDueDate, calendar: calendar), statusName($0.statusKey)] }
            )))
        }
        return PrintDocument(kind: .agencySummary, title: "Agency summary: \(agency.displayName)", agency: agency.displayName, blocks: blocks)
    }
}
