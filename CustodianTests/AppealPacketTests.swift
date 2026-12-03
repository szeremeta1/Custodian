//
//  AppealPacketTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The appeal packet is one PDF a tribunal can rely on: the venue's own
//  words on the summary, events on the right calendar day and in order,
//  every exhibit where the index says it is, and an honest account of
//  what could not go in. Every name and document is invented.
//

import AppKit
import Foundation
import PDFKit
import SwiftData
import Testing
@testable import Custodian

// MARK: - Fixtures

private enum PacketFixture {
    static var eastern: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    static func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        eastern.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    static var grc: AppealPacketProfile {
        let law = NewJerseyOPRA()
        return law.appealPacketProfile(for: law.appealOptions.first { $0.id == "nj-grc" })
    }

    static func input(
        profile: AppealPacketProfile = grc,
        exhibits: [AppealPacketInput.Exhibit] = []
    ) -> AppealPacketInput {
        var input = AppealPacketInput(
            profile: profile, lawName: "New Jersey Open Public Records Act", lawCitation: "N.J.S.A. 47:1A-1 et seq.",
            title: "Payroll records",
            timelineSeal: .init(newestSeal: "", sealedEntries: 0, intact: true, altered: [], removed: []),
            createdAt: date(2026, 12, 2), appVersion: "9.9"
        )
        input.agencyName = "Township of Example"
        input.custodianName = "Pat Clerk"
        input.requesterName = "Jordan Example"
        input.requestText = "All overtime records for 2025."
        input.statusName = "Denied"
        input.submissionMethod = "Email"
        input.submittedOn = date(2026, 11, 2)
        input.statutoryDueOn = date(2026, 11, 12)
        input.dueOn = date(2026, 11, 12)
        input.chronology = [
            .init(date: date(2026, 11, 2), title: "Submitted", detail: "Sent by email"),
            .init(date: date(2026, 11, 20), title: "Denied", detail: "Custodian cited the personnel exemption."),
        ]
        input.exhibits = exhibits
        input.calendar = eastern
        input.locale = Locale(identifier: "en_US")
        return input
    }

    static func entry(
        _ label: String, name: String = "denial.pdf", firstPage: Int? = nil, pageCount: Int = 1,
        leftOutBecause: String = ""
    ) -> AppealPacketExhibitEntry {
        AppealPacketExhibitEntry(
            label: label, name: name, detail: "Denial", date: date(2026, 11, 20), sha256: String(repeating: "a", count: 64),
            status: .verified, firstPage: firstPage, pageCount: pageCount, leftOutBecause: leftOutBecause
        )
    }
}

private extension AppealPacketOutline {
    func blocks(_ id: String) -> [Block] {
        sections.first { $0.id == id }?.blocks ?? []
    }
}

// MARK: - Law providers

@Suite("Appeal packet: each law's wording")
struct AppealPacketProfileTests {
    @Test("A GRC complaint has a Complainant and a Custodian of Record")
    func grc() {
        let profile = PacketFixture.grc
        #expect(profile.filingName == "Denial of Access Complaint")
        #expect(profile.venueName == "Government Records Council")
        #expect(profile.filerRole == "Complainant")
        #expect(profile.respondentRole == "Custodian of Record")
        #expect(profile.citation == "N.J.S.A. 47:1A-6")
        #expect(!profile.filingNotes.isEmpty)
    }

    @Test("A FOIA appeal is a requester against an agency; district court is a plaintiff against a defendant")
    func foia() {
        let law = FederalFOIA()
        let appeal = law.appealPacketProfile(for: law.appealOptions.first { $0.id == "foia-agency-appeal" })
        #expect(appeal.filingName == "Freedom of Information Act Appeal")
        #expect(appeal.filerRole == "Requester")
        #expect(appeal.respondentRole == "Agency")

        let court = law.appealPacketProfile(for: law.appealOptions.first { $0.id == "foia-district-court" })
        #expect(court.filingName == "Complaint")
        #expect(court.filerRole == "Plaintiff")
        #expect(court.respondentRole == "Defendant")
        #expect(court.citation == "5 U.S.C. § 552(a)(4)(B)")
    }

    @Test("A law that doesn't word its own venues gets wording from its terminology")
    func standard() {
        let law = PennsylvaniaRTKL()
        let venue = law.appealOptions.first
        let profile = law.appealPacketProfile(for: venue)
        #expect(profile.filingName == "\(law.terminology.statuteShortName) Appeal")
        #expect(profile.respondentRole == law.terminology.custodianTitle)
        #expect(profile.venueName == venue?.name)
        #expect(profile.citation == law.citation)
    }

    @Test("Every law words every one of its venues, and the case where none is chosen")
    func everyLaw() {
        for law in LawRegistry.standard().all {
            let venues: [AppealVenue?] = law.appealOptions.map(Optional.some) + [nil]
            for venue in venues {
                let profile = law.appealPacketProfile(for: venue)
                #expect(!profile.filingName.isEmpty, "\(law.id)")
                #expect(!profile.filerRole.isEmpty, "\(law.id)")
                #expect(!profile.respondentRole.isEmpty, "\(law.id)")
                #expect(profile.venueName == (venue?.name ?? ""), "\(law.id)")
            }
        }
    }
}

// MARK: - Contents

@Suite("Appeal packet: contents")
struct AppealPacketOutlineTests {
    @Test("Sections come in filing order, and a ledger with nothing in it is left out")
    func sections() {
        var input = PacketFixture.input()
        #expect(AppealPacket.outline(for: input, exhibits: []).sections.map(\.id)
            == ["summary", "request", "chronology", "exhibits", "about"])

        input.exemptions = [.init(name: "Personnel records", citation: "N.J.S.A. 47:1A-10", basis: "Personnel file", claimedOn: PacketFixture.date(2026, 11, 20), outcome: "Pending")]
        input.releases = [.init(receivedOn: PacketFixture.date(2026, 11, 20), pagesInFull: 2, pagesInPart: 1, pagesWithheld: 9)]
        let outline = AppealPacket.outline(for: input, exhibits: [])
        #expect(outline.sections.map(\.id)
            == ["summary", "request", "chronology", "exemptions", "releases", "exhibits", "about"])
        #expect(outline.blocks("exemptions") == [.entry(
            lead: "Nov 20, 2026", text: "Personnel records",
            detail: "N.J.S.A. 47:1A-10\nStated basis: Personnel file\nPending"
        )])
        #expect(outline.blocks("releases").first == .entry(lead: "Nov 20, 2026", text: "2 in full, 1 in part, 9 withheld", detail: ""))
    }

    @Test("The summary names the two sides in the venue's own words")
    func venueWording() {
        let outline = AppealPacket.outline(for: PacketFixture.input(), exhibits: [])
        #expect(outline.title == "Supporting Record")
        #expect(outline.subtitle == "Denial of Access Complaint · Government Records Council")
        let summary = outline.blocks("summary")
        #expect(summary.contains(.field(label: "Complainant", value: "Jordan Example")))
        #expect(summary.contains(.field(label: "Custodian of Record", value: "Pat Clerk, Township of Example")))
        #expect(summary.contains(.field(label: "Brought under", value: "N.J.S.A. 47:1A-6")))

        let law = FederalFOIA()
        let foia = AppealPacket.outline(
            for: PacketFixture.input(profile: law.appealPacketProfile(for: law.appealOptions.first)), exhibits: []
        )
        #expect(foia.blocks("summary").contains(.field(label: "Requester", value: "Jordan Example")))
        #expect(foia.blocks("summary").contains(.field(label: "Agency", value: "Pat Clerk, Township of Example")))
    }

    @Test("A date is the calendar day in the user's time zone, not the day in Greenwich")
    func calendarDays() {
        var input = PacketFixture.input()
        // 11:30 pm in New Jersey is already the next day in UTC.
        input.submittedOn = PacketFixture.date(2026, 11, 2, hour: 23, minute: 30)
        input.chronology = [.init(date: PacketFixture.date(2026, 11, 2, hour: 23, minute: 30), title: "Submitted")]
        let outline = AppealPacket.outline(for: input, exhibits: [])
        #expect(outline.blocks("summary").contains(.field(label: "Submitted", value: "November 2, 2026 by email")))
        #expect(outline.blocks("chronology") == [.entry(lead: "Nov 2, 2026", text: "Submitted", detail: "")])
    }

    @Test("The extended deadline is shown only when it differs from the one the law set")
    func extendedDeadline() {
        var input = PacketFixture.input()
        var summary = AppealPacket.outline(for: input, exhibits: []).blocks("summary")
        #expect(summary.contains(.field(label: "Response due", value: "November 12, 2026")))
        #expect(!summary.contains(.field(label: "Due as extended", value: "November 12, 2026")))

        input.dueOn = PacketFixture.date(2026, 11, 30)
        summary = AppealPacket.outline(for: input, exhibits: []).blocks("summary")
        #expect(summary.contains(.field(label: "Response due", value: "November 12, 2026")))
        #expect(summary.contains(.field(label: "Due as extended", value: "November 30, 2026")))
    }

    @Test("The appeal's dates and docket number are on the summary")
    func appealFacts() {
        var input = PacketFixture.input()
        input.appeal = .init(
            status: "Filed", deniedOn: PacketFixture.date(2026, 11, 20), fileBy: PacketFixture.date(2027, 1, 4),
            filedOn: PacketFixture.date(2026, 12, 1), docketNumber: "2026-311"
        )
        let summary = AppealPacket.outline(for: input, exhibits: []).blocks("summary")
        #expect(summary.contains(.field(label: "Denial challenged", value: "November 20, 2026")))
        #expect(summary.contains(.field(label: "File by", value: "January 4, 2027")))
        #expect(summary.contains(.field(label: "Filed", value: "December 1, 2026")))
        #expect(summary.contains(.field(label: "Docket no.", value: "2026-311")))
    }

    @Test("The chronology cites a message's exhibit by its letter")
    func exhibitCitations() {
        var input = PacketFixture.input()
        input.chronology.append(.init(
            date: PacketFixture.date(2026, 11, 20, hour: 15), title: "Email received: Denial",
            detail: "From records@example.gov", exhibitIndex: 1
        ))
        let outline = AppealPacket.outline(for: input, exhibits: [PacketFixture.entry("A"), PacketFixture.entry("B")])
        #expect(outline.blocks("chronology").last == .entry(
            lead: "Nov 20, 2026", text: "Email received: Denial (Exhibit B)", detail: "From records@example.gov"
        ))
    }

    @Test("Exhibit letters run A to Z, then AA")
    func exhibitLetters() {
        #expect(AppealPacket.exhibitLabel(0) == "A")
        #expect(AppealPacket.exhibitLabel(25) == "Z")
        #expect(AppealPacket.exhibitLabel(26) == "AA")
        #expect(AppealPacket.exhibitLabel(27) == "AB")
        #expect(AppealPacket.exhibitLabel(51) == "AZ")
        #expect(AppealPacket.exhibitLabel(52) == "BA")
        #expect(AppealPacket.exhibitLabel(701) == "ZZ")
        #expect(AppealPacket.exhibitLabel(702) == "AAA")
    }

    @Test("The index gives each exhibit's pages, or says why it isn't in the file")
    func index() {
        let outline = AppealPacket.outline(for: PacketFixture.input(), exhibits: [
            PacketFixture.entry("A", firstPage: 5, pageCount: 3),
            PacketFixture.entry("B", name: "budget.xlsx", pageCount: 0, leftOutBecause: "Send it with the packet."),
        ])
        #expect(outline.blocks("exhibits") == [
            .entry(lead: "Exhibit A", text: "denial.pdf", detail: "Denial\nNovember 20, 2026\nPages 5–8"),
            .entry(lead: "Exhibit B", text: "budget.xlsx", detail: "Denial\nNovember 20, 2026\nNot in this file. Send it with the packet."),
        ])
        #expect(outline.blocks("summary").contains(.field(label: "Exhibits", value: "2, 1 in this file")))
        // Both fingerprints are printed, in or out of the file.
        let printed = outline.blocks("about").filter { $0 == .fingerprint(String(repeating: "a", count: 64)) }
        #expect(printed.count == 2)
    }

    @Test("The file name carries the request's title and the local day")
    func fileName() {
        let name = AppealPacket.suggestedFileName(
            title: "Payroll: 2025/overtime", now: PacketFixture.date(2026, 12, 2, hour: 23, minute: 30),
            timeZone: PacketFixture.eastern.timeZone
        )
        #expect(name == "Payroll- 2025-overtime Appeal Packet 2026-12-02.pdf")
    }
}

// MARK: - The PDF

@Suite("Appeal packet: the PDF")
@MainActor
struct AppealPacketRendererTests {
    private func exhibit(
        _ name: String, _ data: Data, in folder: ScratchFolder,
        kind: AppealPacketInput.Exhibit.Kind = .document, recorded: String? = nil
    ) throws -> AppealPacketInput.Exhibit {
        let url = try folder.write("source/\(UUID().uuidString)/\(name)", data)
        return AppealPacketInput.Exhibit(
            kind: kind, name: name, detail: "", date: PacketFixture.date(2026, 11, 20),
            contentURL: url, originalURL: nil, recordedSHA256: recorded ?? FileHasher.sha256(of: data)
        )
    }

    private func letter(_ body: String) throws -> Data {
        try #require(PDFRenderer.renderLetter(title: "Letter", body: body))
    }

    private func text(of document: PDFDocument, page: Int) -> String {
        document.page(at: page - 1)?.string ?? ""
    }

    private func write(_ input: AppealPacketInput, in folder: ScratchFolder) throws -> (AppealPacketResult, PDFDocument, URL) {
        let destination = folder.url.appending(path: "packet.pdf")
        let result = try AppealPacketRenderer.write(input, to: destination)
        let document = try #require(PDFDocument(url: destination))
        return (result, document, destination)
    }

    @Test("The packet is one PDF: the front, then each exhibit behind a cover page, on the pages the index gives")
    func wholePacket() throws {
        let folder = try ScratchFolder("Packet")
        let missing = AppealPacketInput.Exhibit(
            kind: .document, name: "lost.pdf", date: PacketFixture.date(2026, 11, 21),
            contentURL: folder.url.appending(path: "nowhere/lost.pdf")
        )
        let input = PacketFixture.input(exhibits: [
            try exhibit("denial.pdf", try letter("DENIALTOKEN: the request is denied."), in: folder),
            try exhibit("notes.txt", Data("CALLTOKEN: clerk promised a reply by Friday.".utf8), in: folder, recorded: ""),
            try exhibit("budget.xlsx", Data("not a real spreadsheet".utf8), in: folder),
            missing,
        ])
        let (result, document, destination) = try write(input, in: folder)

        #expect(result.pageCount == document.pageCount)
        let fingerprint = try FileHasher.sha256(ofFileAt: destination)
        #expect(result.fingerprint == fingerprint)
        #expect(result.exhibits.map(\.label) == ["A", "B", "C", "D"])
        #expect(result.exhibits.map(\.isIncluded) == [true, true, false, false])
        #expect(result.exhibits.map(\.status) == [.verified, .unrecorded, .verified, .missing])
        #expect(result.includedExhibits == 2)

        let front = text(of: document, page: 1)
        #expect(front.contains("Supporting Record"))
        #expect(front.contains("Denial of Access Complaint"))
        #expect(front.contains("Complainant"))
        #expect(front.contains("Page 1 of \(document.pageCount)"))

        let first = try #require(result.exhibits[0].firstPage)
        #expect(text(of: document, page: first).contains("Exhibit A"))
        #expect(text(of: document, page: first + 1).contains("DENIALTOKEN"))
        let second = try #require(result.exhibits[1].firstPage)
        #expect(second == first + 2)
        #expect(text(of: document, page: second).contains("Exhibit B"))
        #expect(text(of: document, page: second + 1).contains("CALLTOKEN"))
        #expect(result.exhibits[2].firstPage == nil)
        #expect(document.pageCount == first - 1 + 4)

        let wholeFront = (1..<first).map { text(of: document, page: $0) }.joined(separator: "\n")
        #expect(wholeFront.contains("Exhibit Index"))
        #expect(wholeFront.contains("Not in this file"))
        #expect(wholeFront.contains("All overtime records for 2025."))
        // Every exhibit letter is in the index, in or out of the file.
        for label in ["Exhibit A", "Exhibit B", "Exhibit C", "Exhibit D"] {
            #expect(wholeFront.contains(label))
        }
    }

    @Test("The PDF has a bookmark for every section and every exhibit in it")
    func bookmarks() throws {
        let folder = try ScratchFolder("Packet")
        let input = PacketFixture.input(exhibits: [
            try exhibit("denial.pdf", try letter("The request is denied."), in: folder),
        ])
        let (result, document, _) = try write(input, in: folder)
        let root = try #require(document.outlineRoot)
        let labels = (0..<root.numberOfChildren).compactMap { root.child(at: $0)?.label }
        #expect(labels == ["Summary", "The Request", "Chronology", "Exhibit Index", "About This Record", "Exhibit A: denial.pdf"])

        let exhibit = try #require(root.child(at: 5)?.destination?.page)
        #expect(document.index(for: exhibit) + 1 == result.exhibits[0].firstPage)
    }

    @Test("A long chronology runs onto more pages, and the index still points at the right page")
    func longChronology() throws {
        let folder = try ScratchFolder("Packet")
        var input = PacketFixture.input(exhibits: [
            try exhibit("denial.pdf", try letter("DENIALTOKEN: the request is denied."), in: folder),
        ])
        input.chronology = (0..<220).map { index in
            AppealPacketInput.ChronologyEntry(
                date: PacketFixture.date(2026, 11, 2).addingTimeInterval(Double(index) * 3600),
                title: "Follow-up call \(index)", detail: "No answer."
            )
        }
        let (result, document, _) = try write(input, in: folder)
        let first = try #require(result.exhibits[0].firstPage)
        #expect(first > 4)
        #expect(text(of: document, page: first).contains("Exhibit A"))
        #expect(text(of: document, page: first + 1).contains("DENIALTOKEN"))
        #expect(document.pageCount == first + 1)
        let wholeFront = (1..<first).map { text(of: document, page: $0) }.joined(separator: "\n")
        #expect(wholeFront.contains("Pages \(first)–\(first + 1)"))
        #expect(wholeFront.contains("Follow-up call 219"))
        // Every page the packet sets is US Letter.
        for index in 0..<first {
            let page = try #require(document.page(at: index))
            #expect(page.bounds(for: .mediaBox).size == AppealPacketRenderer.pageSize)
        }
    }

    @Test("An exhibit that changed since it was filed is called out, not hidden")
    func changedExhibit() throws {
        let folder = try ScratchFolder("Packet")
        let input = PacketFixture.input(exhibits: [
            try exhibit(
                "denial.pdf", try letter("The request is denied."), in: folder,
                recorded: FileHasher.sha256(of: Data("what was filed".utf8))
            ),
        ])
        let (result, document, _) = try write(input, in: folder)
        #expect(result.exhibits[0].status == .changed)
        #expect(result.exhibits[0].isIncluded)
        let first = try #require(result.exhibits[0].firstPage)
        #expect(text(of: document, page: first).contains("DIFFERS"))
    }

    @Test("A saved email is set on pages with who sent it and its whole text, not the preview")
    func email() throws {
        let folder = try ScratchFolder("Packet")
        let body = String(repeating: "The custodian writes at length about the request. ", count: 40) + "TAILTOKEN"
        let message = testEmail(subject: "Denial of your request", messageID: "denial@example.gov", body: body)
        let input = PacketFixture.input(exhibits: [
            try exhibit("Denial of your request", message, in: folder, kind: .email),
        ])
        let (result, document, _) = try write(input, in: folder)
        let entry = result.exhibits[0]
        #expect(entry.isIncluded)
        #expect(entry.status == .verified)
        let first = try #require(entry.firstPage)
        let pages = (first...(first + entry.pageCount)).map { text(of: document, page: $0) }.joined(separator: "\n")
        #expect(pages.contains("records@example.gov"))
        #expect(pages.contains("Denial of your request"))
        #expect(pages.contains("TAILTOKEN"))
        #expect(document.pageCount == first + entry.pageCount)
    }

    @Test("An image goes in as a page")
    func image() throws {
        let folder = try ScratchFolder("Packet")
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 30, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        let input = PacketFixture.input(exhibits: [try exhibit("counter.png", png, in: folder)])
        let (result, document, _) = try write(input, in: folder)
        #expect(result.exhibits[0].isIncluded)
        #expect(result.exhibits[0].pageCount == 1)
        let first = try #require(result.exhibits[0].firstPage)
        #expect(document.pageCount == first + 1)
    }

    @Test("A packet with no exhibits is still a packet")
    func noExhibits() throws {
        let folder = try ScratchFolder("Packet")
        let (result, document, _) = try write(PacketFixture.input(), in: folder)
        #expect(result.exhibits.isEmpty)
        #expect(document.pageCount == result.pageCount)
        let whole = (1...document.pageCount).map { text(of: document, page: $0) }.joined(separator: "\n")
        #expect(whole.contains("No exhibits were chosen"))
    }
}

// MARK: - From a request

@Suite("Appeal packet: from a request")
@MainActor
struct AppealPacketServiceTests {
    private func deniedRequest(in environment: AppEnvironment) async throws -> RecordsRequest {
        let context = environment.modelContainer.mainContext
        environment.settings.requesterName = "Jordan Example"
        let request = environment.workflow.createRequest(title: "Payroll records", in: nil, agency: nil, context: context)
        request.requestText = "All overtime records for 2025."
        environment.workflow.markSubmitted(request, on: PacketFixture.date(2026, 11, 2), method: .email, context: context)
        await environment.workflow.attachData(
            Data("Access is denied.".utf8), fileName: "denial.txt", to: request, context: context
        )
        await environment.workflow.attachData(
            testEmail(subject: "Denial", messageID: "denial@example.gov", date: "Fri, 20 Nov 2026 10:00:00 -0500"),
            fileName: "denial.eml", to: request, context: context
        )
        let venue = try #require(environment.appealPackets.venues(for: request).first { $0.id == "nj-grc" })
        _ = environment.workflow.startAppeal(for: request, venue: venue, deniedOn: PacketFixture.date(2026, 11, 20), context: context)
        _ = environment.workflow.recordExemption(
            code: "opra-personnel", name: "Personnel records", on: request, detail: "Personnel file",
            claimedOn: PacketFixture.date(2026, 11, 20), context: context
        )
        return request
    }

    @Test("The packet takes its wording from the request's law and its facts from the request")
    func input() async throws {
        let environment = makeImportEnvironment()
        let request = try await deniedRequest(in: environment)
        let packets = environment.appealPackets
        let venue = try #require(packets.suggestedVenue(for: request))
        #expect(venue.id == "nj-grc")

        let input = packets.input(for: request, venue: venue)
        #expect(input.profile.filingName == "Denial of Access Complaint")
        #expect(input.requesterName == "Jordan Example")
        #expect(input.requestText == "All overtime records for 2025.")
        #expect(input.submittedOn == PacketFixture.date(2026, 11, 2))
        #expect(input.appeal?.deniedOn == PacketFixture.date(2026, 11, 20))
        #expect(input.appeal?.fileBy == request.currentAppeal?.filingDeadline)
        #expect(input.exemptions.map(\.name) == ["Personnel records"])
        #expect(input.exhibits.count == 2)
        #expect(input.timelineSeal.sealedEntries > 0)
        #expect(input.timelineSeal.intact)

        // Oldest first, and the message cites its own exhibit.
        #expect(input.chronology.map(\.date) == input.chronology.map(\.date).sorted())
        let message = try #require(input.chronology.first { $0.title == "Email received: Denial" })
        let index = try #require(message.exhibitIndex)
        #expect(input.exhibits[index].kind == .email)
        // Bookkeeping stays out: the files are exhibits, not events.
        let kept = Set(request.eventList.filter { !ReportingService.bookkeepingKinds.contains($0.kind) }.map(\.title))
        for entry in input.chronology where entry.exhibitIndex == nil {
            #expect(kept.contains(entry.title))
        }
        #expect(input.chronology.contains { $0.title == "Submitted" })
    }

    @Test("Released records start unticked; the user's own choice of exhibits wins")
    func suggestions() async throws {
        let environment = makeImportEnvironment()
        let request = try await deniedRequest(in: environment)
        let context = environment.modelContainer.mainContext
        await environment.workflow.attachData(Data("Page 1 of the records.".utf8), fileName: "records.txt", to: request, context: context)
        let released = try #require(request.attachmentList.first { $0.fileName == "records.txt" })
        released.documentKind = .recordsReleased

        let packets = environment.appealPackets
        let candidates = packets.candidates(for: request)
        #expect(candidates.count == 3)
        let candidate = try #require(candidates.first { $0.id == released.persistentModelID })
        #expect(!candidate.isSuggested)
        #expect(candidates.map(\.exhibit.date) == candidates.map(\.exhibit.date).sorted())

        let venue = packets.suggestedVenue(for: request)
        #expect(packets.input(for: request, venue: venue).exhibits.count == 2)
        #expect(packets.input(for: request, venue: venue, exhibitIDs: [released.persistentModelID]).exhibits.map(\.name) == ["records.txt"])
        #expect(packets.input(for: request, venue: venue, exhibitIDs: []).exhibits.isEmpty)
    }

    @Test("Exporting writes the PDF, notes its fingerprint on the timeline, and changes nothing else")
    func export() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let request = try await deniedRequest(in: environment)
        let packets = environment.appealPackets
        let venue = packets.suggestedVenue(for: request)
        let attachment = try #require(request.attachmentList.first)
        let stored = environment.attachmentStore.url(forRelativePath: attachment.relativePath)
        let before = try Data(contentsOf: stored)
        let eventsBefore = request.eventList.count
        let counts = [request.attachmentList.count, request.emailList.count, request.appealList.count, request.exemptionList.count]

        let folder = try ScratchFolder("Packet")
        let destination = folder.url.appending(path: "packet.pdf")
        let result = try await packets.export(request, venue: venue, to: destination, context: context)

        let document = try #require(PDFDocument(url: destination))
        #expect(document.pageCount == result.pageCount)
        #expect(result.includedExhibits == 2)
        #expect(result.exhibits.allSatisfy { $0.status == .verified })

        #expect(request.eventList.count == eventsBefore + 1)
        let event = try #require(request.eventList.first { $0.title == AppealPacketService.exportEventTitle })
        #expect(event.detail.contains(result.fingerprint))
        #expect(event.detail.contains("Denial of Access Complaint"))
        let after = try Data(contentsOf: stored)
        #expect(after == before)
        #expect(attachment.sha256 == FileHasher.sha256(of: before))
        #expect([request.attachmentList.count, request.emailList.count, request.appealList.count, request.exemptionList.count] == counts)

        // The note about an export is not an event in the case: the next
        // packet's chronology leaves it out.
        let next = packets.input(for: request, venue: venue)
        #expect(!next.chronology.contains { $0.title == AppealPacketService.exportEventTitle })
        let report = await environment.integrity.verify(request: request, context: context)
        #expect(report.isClean)
    }

    @Test("A request under a law with no venues still gets a packet")
    func noVenue() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: "Unknown law", in: nil, agency: nil, context: context)
        request.lawID = "not-a-law"
        let packets = environment.appealPackets
        #expect(packets.venues(for: request).isEmpty)
        #expect(packets.suggestedVenue(for: request) == nil)
        let input = packets.input(for: request, venue: nil)
        #expect(input.profile.filingName == "Appeal")
        #expect(input.appeal == nil)
    }
}
