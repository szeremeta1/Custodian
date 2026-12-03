//
//  AppealPacket.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The record that goes with an appeal, as one PDF: a summary of the
//  request, the request itself, a chronology, the exemptions the agency
//  claimed, what it released, an index of exhibits, and then the exhibits
//  (the agency's replies and the other documents, oldest first, each
//  behind a cover page). A GRC complaint, a FOIA administrative appeal
//  and a court complaint all attach this bundle; the law provider's
//  `AppealPacketProfile` supplies the venue's own words for it.
//
//  This file is the packet's contents as plain values: what each section
//  says, in what order. `AppealPacketRenderer` sets it on pages and
//  `AppealPacketService` gathers it from a request. Nothing here touches
//  SwiftData, files or the screen, so every line can be tested.
//

import Foundation

// MARK: - Input

/// Everything the packet says, as values safe to hand off the main actor.
nonisolated struct AppealPacketInput: Sendable {
    /// The appeal on the request for the chosen venue, when there is one.
    struct AppealFacts: Sendable, Equatable {
        var status: String
        var deniedOn: Date
        var fileBy: Date?
        var filedOn: Date?
        var docketNumber: String = ""
    }

    /// One dated line of the chronology: a timeline entry or a message.
    struct ChronologyEntry: Sendable, Equatable {
        var date: Date
        var title: String
        var detail: String = ""
        /// Position in `exhibits` of the document this line is about.
        var exhibitIndex: Int?
    }

    struct Exemption: Sendable, Equatable {
        var name: String
        var citation: String = ""
        /// The custodian's stated basis.
        var basis: String = ""
        var claimedOn: Date
        var outcome: String
    }

    struct Release: Sendable, Equatable {
        var receivedOn: Date
        var pagesInFull: Int
        var pagesInPart: Int
        var pagesWithheld: Int
        var note: String = ""
    }

    struct Exhibit: Sendable {
        enum Kind: String, Sendable { case document, email }

        var kind: Kind
        var name: String
        /// What it is: "Response Letter", or who a message is from and to.
        var detail: String = ""
        var date: Date
        /// The file whose pages go in the packet; nil when it can't be
        /// located.
        var contentURL: URL?
        /// The file the recorded fingerprint describes, when that is a
        /// different file (an unpacked portfolio keeps its original).
        var originalURL: URL?
        /// The fingerprint recorded when the file was filed; empty if none.
        var recordedSHA256: String = ""
    }

    var profile: AppealPacketProfile
    var lawName: String
    var lawCitation: String

    var title: String
    var referenceNumber: String = ""
    var confirmationNumber: String = ""
    var agencyName: String = ""
    var custodianName: String = ""
    var requesterName: String = ""
    var requestText: String = ""
    var statusName: String = ""
    var submissionMethod: String = ""
    var recipient: String = ""

    var submittedOn: Date?
    var receivedByAgencyOn: Date?
    /// The deadline the law set.
    var statutoryDueOn: Date?
    /// The deadline in force, after extensions and manual changes.
    var dueOn: Date?

    var appeal: AppealFacts?
    /// Oldest first.
    var chronology: [ChronologyEntry] = []
    var exemptions: [Exemption] = []
    var releases: [Release] = []
    /// "312 pages: 200 in full, 100 in part, 12 withheld (4%)".
    var releaseSummary: String = ""
    /// In the order they appear, oldest first.
    var exhibits: [Exhibit] = []
    var timelineSeal: EvidencePackageInput.TimelineSealSummary

    var createdAt: Date
    var appVersion: String
    /// Decides which calendar day a moment falls on.
    var calendar: Calendar = .current
    var locale: Locale = .current
}

// MARK: - Exhibits as they ended up

/// One exhibit as it stands in the finished packet.
nonisolated struct AppealPacketExhibitEntry: Sendable, Equatable {
    /// "A", "B", … "Z", "AA".
    var label: String
    var name: String
    var detail: String
    var date: Date
    /// The file's fingerprint now; empty when it couldn't be read.
    var sha256: String
    /// How that compares with the fingerprint taken when it was filed.
    var status: EvidenceManifest.Entry.Status
    /// The packet page its cover page is on, counted from 1; nil until
    /// the pages are laid out.
    var firstPage: Int?
    /// Pages of the exhibit itself, after its cover page. Zero when the
    /// file is not in the packet.
    var pageCount: Int
    /// Why the file is not in the packet; empty when it is.
    var leftOutBecause: String

    var isIncluded: Bool { leftOutBecause.isEmpty }

    /// "Pages 12–15", "Page 12", or why it isn't there.
    var pagesText: String {
        guard isIncluded else { return "Not in this file. \(leftOutBecause)" }
        guard let firstPage else { return "" }
        let last = firstPage + pageCount
        return last == firstPage ? "Page \(firstPage)" : "Pages \(firstPage)–\(last)"
    }

    var fingerprintText: String {
        switch status {
        case .verified: "Matches the fingerprint taken when it was filed."
        case .changed: "DIFFERS from the fingerprint taken when it was filed."
        case .unrecorded: "No fingerprint was taken when it was filed; this one was taken when the packet was made."
        case .missing: "The file could not be found."
        }
    }
}

/// What making a packet produced.
nonisolated struct AppealPacketResult: Sendable, Equatable {
    var pageCount: Int
    var exhibits: [AppealPacketExhibitEntry]
    /// SHA-256 of the finished PDF.
    var fingerprint: String

    var includedExhibits: Int { exhibits.count(where: \.isIncluded) }
    var leftOut: [AppealPacketExhibitEntry] { exhibits.filter { !$0.isIncluded } }
}

nonisolated enum AppealPacketError: Error, LocalizedError, Equatable {
    case couldNotWrite(String)

    var errorDescription: String? {
        switch self {
        case .couldNotWrite(let detail): "The appeal packet could not be written: \(detail)"
        }
    }
}

// MARK: - Contents

/// The front of the packet, section by section.
nonisolated struct AppealPacketOutline: Sendable, Equatable {
    enum Block: Sendable, Equatable {
        /// Running text.
        case paragraph(String)
        /// A label and its value on one line.
        case field(label: String, value: String)
        /// A dated or lettered line: what leads it, what it says, and
        /// quieter detail beneath.
        case entry(lead: String, text: String, detail: String)
        /// Small print.
        case note(String)
        /// A SHA-256 value, set so every character can be read.
        case fingerprint(String)
    }

    struct Section: Sendable, Equatable, Identifiable {
        /// Stable key: "summary", "request", "chronology", "exemptions",
        /// "releases", "exhibits", "about".
        var id: String
        var title: String
        var blocks: [Block]
    }

    /// "Supporting Record".
    var title: String
    /// The filing and where it goes: "Denial of Access Complaint ·
    /// Government Records Council".
    var subtitle: String
    var sections: [Section]
}

nonisolated enum AppealPacket {
    static let documentTitle = "Supporting Record"

    /// "A" for the first exhibit, then "B" … "Z", "AA", "AB" …
    static func exhibitLabel(_ index: Int) -> String {
        var number = max(index, 0)
        var label = ""
        repeat {
            let letter = Character(UnicodeScalar(UInt8(65 + number % 26)))
            label = String(letter) + label
            number = number / 26 - 1
        } while number >= 0
        return label
    }

    /// "Payroll records Appeal Packet 2026-12-02.pdf"
    static func suggestedFileName(title: String, now: Date = .now, timeZone: TimeZone = .current) -> String {
        let cleaned = title
            .map { "/:\\\0".contains($0) || $0.isNewline ? "-" : String($0) }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty || cleaned.hasPrefix(".") ? "Request" : String(cleaned.prefix(80))
        return "\(base) Appeal Packet \(BackupService.dayStamp(now, timeZone: timeZone)).pdf"
    }

    /// The line at the foot of every page the packet sets itself.
    static func footer(for input: AppealPacketInput) -> String {
        "\(input.title) · \(input.profile.filingName)"
    }

    /// The packet's sections, in order. Sections with nothing to say
    /// (no exemptions claimed, nothing released) are left out.
    static func outline(for input: AppealPacketInput, exhibits: [AppealPacketExhibitEntry]) -> AppealPacketOutline {
        let dates = Dates(calendar: input.calendar, locale: input.locale)
        var sections = [
            summary(input, exhibits: exhibits, dates: dates),
            request(input),
            chronology(input, exhibits: exhibits, dates: dates),
        ]
        if !input.exemptions.isEmpty {
            sections.append(exemptionLedger(input, dates: dates))
        }
        if !input.releases.isEmpty {
            sections.append(releaseLedger(input, dates: dates))
        }
        sections.append(exhibitIndex(exhibits, dates: dates))
        sections.append(about(input, exhibits: exhibits, dates: dates))

        let profile = input.profile
        return AppealPacketOutline(
            title: documentTitle,
            subtitle: [profile.filingName, profile.venueName].filter { !$0.isEmpty }.joined(separator: " · "),
            sections: sections
        )
    }

    // MARK: Sections

    private static func summary(
        _ input: AppealPacketInput, exhibits: [AppealPacketExhibitEntry], dates: Dates
    ) -> AppealPacketOutline.Section {
        let profile = input.profile
        var blocks: [AppealPacketOutline.Block] = []
        func add(_ label: String, _ value: String) {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { blocks.append(.field(label: label, value: trimmed)) }
        }

        add(profile.filerRole, input.requesterName)
        add(profile.respondentRole, [input.custodianName, input.agencyName].filter { !$0.isEmpty }.joined(separator: ", "))
        add("Brought under", profile.citation)
        add("Request", input.title)
        add("Reference no.", input.referenceNumber)
        add("Agency’s number", input.confirmationNumber)
        add("Law", [input.lawName, input.lawCitation].filter { !$0.isEmpty }.joined(separator: ", "))
        if let submitted = input.submittedOn {
            add("Submitted", [dates.long(submitted), input.submissionMethod.isEmpty ? "" : "by \(input.submissionMethod.lowercased())"]
                .filter { !$0.isEmpty }.joined(separator: " "))
        } else {
            add("Submitted", "Not yet submitted")
        }
        add("Sent to", input.recipient)
        if let received = input.receivedByAgencyOn {
            add("Received by agency", dates.long(received))
        }
        if let statutory = input.statutoryDueOn {
            add("Response due", dates.long(statutory))
        }
        if let due = input.dueOn, input.statutoryDueOn.map({ !dates.sameDay($0, due) }) ?? true {
            add(input.statutoryDueOn == nil ? "Response due" : "Due as extended", dates.long(due))
        }
        add("Status", input.statusName)
        if let appeal = input.appeal {
            add("Denial challenged", dates.long(appeal.deniedOn))
            if let fileBy = appeal.fileBy {
                add("File by", dates.long(fileBy))
            }
            if let filed = appeal.filedOn {
                add("Filed", dates.long(filed))
            }
            add("Docket no.", appeal.docketNumber)
            add("Appeal status", appeal.status)
        }
        let included = exhibits.count(where: \.isIncluded)
        add("Exhibits", exhibits.isEmpty
            ? "None"
            : included == exhibits.count
                ? "\(exhibits.count), all in this file"
                : "\(exhibits.count), \(included) in this file")
        add("Prepared", dates.long(input.createdAt))
        return .init(id: "summary", title: "Summary", blocks: blocks)
    }

    private static func request(_ input: AppealPacketInput) -> AppealPacketOutline.Section {
        let text = input.requestText.trimmingCharacters(in: .whitespacesAndNewlines)
        return .init(
            id: "request", title: "The Request",
            blocks: text.isEmpty
                ? [.note("No request text is recorded. The request as sent is among the exhibits, if it was filed there.")]
                : [.paragraph(text)]
        )
    }

    private static func chronology(
        _ input: AppealPacketInput, exhibits: [AppealPacketExhibitEntry], dates: Dates
    ) -> AppealPacketOutline.Section {
        let blocks = input.chronology.map { entry -> AppealPacketOutline.Block in
            var title = entry.title
            if let index = entry.exhibitIndex, exhibits.indices.contains(index) {
                title += " (Exhibit \(exhibits[index].label))"
            }
            return .entry(lead: dates.short(entry.date), text: title, detail: entry.detail)
        }
        return .init(
            id: "chronology", title: "Chronology",
            blocks: blocks.isEmpty ? [.note("Nothing is recorded on this request’s timeline.")] : blocks
        )
    }

    private static func exemptionLedger(_ input: AppealPacketInput, dates: Dates) -> AppealPacketOutline.Section {
        .init(id: "exemptions", title: "Exemptions Claimed", blocks: input.exemptions.map { claim -> AppealPacketOutline.Block in
            var detail = [claim.citation, claim.basis.isEmpty ? "" : "Stated basis: \(claim.basis)"]
                .filter { !$0.isEmpty }
            detail.append(claim.outcome)
            return .entry(lead: dates.short(claim.claimedOn), text: claim.name, detail: detail.joined(separator: "\n"))
        })
    }

    private static func releaseLedger(_ input: AppealPacketInput, dates: Dates) -> AppealPacketOutline.Section {
        var blocks = input.releases.map { release -> AppealPacketOutline.Block in
            .entry(
                lead: dates.short(release.receivedOn),
                text: "\(release.pagesInFull.formatted()) in full, \(release.pagesInPart.formatted()) in part, \(release.pagesWithheld.formatted()) withheld",
                detail: release.note
            )
        }
        if !input.releaseSummary.isEmpty {
            blocks.append(.note("In all: \(input.releaseSummary)."))
        }
        return .init(id: "releases", title: "Records Released (pages)", blocks: blocks)
    }

    private static func exhibitIndex(_ exhibits: [AppealPacketExhibitEntry], dates: Dates) -> AppealPacketOutline.Section {
        guard !exhibits.isEmpty else {
            return .init(id: "exhibits", title: "Exhibit Index", blocks: [.note("No exhibits were chosen for this packet.")])
        }
        return .init(id: "exhibits", title: "Exhibit Index", blocks: exhibits.map { exhibit -> AppealPacketOutline.Block in
            .entry(
                lead: "Exhibit \(exhibit.label)",
                text: exhibit.name,
                detail: [exhibit.detail, dates.long(exhibit.date), exhibit.pagesText]
                    .filter { !$0.isEmpty }.joined(separator: "\n")
            )
        })
    }

    private static func about(
        _ input: AppealPacketInput, exhibits: [AppealPacketExhibitEntry], dates: Dates
    ) -> AppealPacketOutline.Section {
        var blocks: [AppealPacketOutline.Block] = [
            .note("Prepared \(dates.long(input.createdAt)) with Custodian \(input.appVersion) from the requester’s own records. The exhibits are the files as the requester holds them; their pages are not altered, and page numbers in the index count the pages of this file. The summary and chronology are the requester’s record of events, not a statement by the agency."),
        ]
        let seal = input.timelineSeal
        if seal.sealedEntries > 0 {
            var text = "Each timeline entry was sealed when it was written (a SHA-256 over the entry and the seal before it). \(seal.sealedEntries) entr\(seal.sealedEntries == 1 ? "y is" : "ies are") sealed"
            text += seal.intact
                ? ", and every one matched its seal when this packet was made."
                : ". Entries \(seal.altered.map(String.init).joined(separator: ", ")) DID NOT MATCH their seals when this packet was made."
            if !seal.removed.isEmpty {
                text += " Entries \(seal.removed.map(String.init).joined(separator: ", ")) were removed after they were sealed."
            }
            text += " The newest seal:"
            blocks.append(.note(text))
            blocks.append(.fingerprint(seal.newestSeal))
        }
        let fingerprinted = exhibits.filter { !$0.sha256.isEmpty }
        if !fingerprinted.isEmpty {
            blocks.append(.note("SHA-256 fingerprints of the exhibit files, which anyone can check with “shasum -a 256” against the files themselves:"))
            for exhibit in fingerprinted {
                blocks.append(.entry(lead: "Exhibit \(exhibit.label)", text: exhibit.fingerprintText, detail: ""))
                blocks.append(.fingerprint(exhibit.sha256))
            }
        }
        return .init(id: "about", title: "About This Record", blocks: blocks)
    }

    // MARK: Dates

    /// Dates by calendar day in the packet's own time zone.
    struct Dates: Sendable {
        var calendar: Calendar
        var locale: Locale

        /// "November 2, 2026"
        func long(_ date: Date) -> String {
            date.formatted(Date.FormatStyle(
                date: .long, time: .omitted, locale: locale, calendar: calendar, timeZone: calendar.timeZone
            ))
        }

        /// "Nov 2, 2026"
        func short(_ date: Date) -> String {
            date.formatted(Date.FormatStyle(
                date: .abbreviated, time: .omitted, locale: locale, calendar: calendar, timeZone: calendar.timeZone
            ))
        }

        /// "Nov 2, 2026 at 3:24 PM"
        func moment(_ date: Date) -> String {
            date.formatted(Date.FormatStyle(
                date: .abbreviated, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone
            ))
        }

        func sameDay(_ first: Date, _ second: Date) -> Bool {
            calendar.isDate(first, inSameDayAs: second)
        }
    }
}
