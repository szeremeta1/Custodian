//
//  ResponseIntakeTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Response intake: an agency's reply is read on this Mac and turned
//  into proposals (acknowledged, extension, stated due date, fee,
//  exemptions, pages, outcome). Nothing is applied until the user says
//  so, and what is applied goes through the workflow service. Every
//  letter, agency and figure here is invented.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

private let calendar = Calendar.current

private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

// MARK: - Dates in running text

@Suite("Response intake: dates in a letter")
struct ReplyDateFinderTests {
    private func days(in text: String) -> [Date] {
        ReplyDateFinder.dates(in: text, calendar: calendar).map(\.date)
    }

    @Test("Written-out, abbreviated, day-first, numeric and ISO dates are all found")
    func formats() {
        #expect(days(in: "We will respond on or before March 24, 2027.") == [date(2027, 3, 24)])
        #expect(days(in: "Dated Sept. 3rd, 2027") == [date(2027, 9, 3)])
        #expect(days(in: "received 4 March 2027 by this office") == [date(2027, 3, 4)])
        #expect(days(in: "Date: 3/15/2027") == [date(2027, 3, 15)])
        #expect(days(in: "Date: 03-15-27") == [date(2027, 3, 15)])
        #expect(days(in: "due 2027-06-30.") == [date(2027, 6, 30)])
    }

    @Test("Dates come back in the order they appear, and impossible ones are left out")
    func orderAndValidity() {
        #expect(days(in: "Sent March 3, 2027; answered April 1, 2027.") == [date(2027, 3, 3), date(2027, 4, 1)])
        #expect(days(in: "File 13/45/2027 and February 31, 2027").isEmpty)
        #expect(days(in: "N.J.S.A. 47:1A-1.1 and 5 U.S.C. § 552(b)(6)").isEmpty)
    }
}

// MARK: - Exemptions a letter cites

@Suite("Response intake: exemptions a letter cites")
struct ExemptionFinderTests {
    private let foia = FederalFOIA().exemptionCatalog
    private let opra = NewJerseyOPRA().exemptionCatalog

    private func ids(_ text: String, _ catalog: [ExemptionDescriptor]) -> [String] {
        ExemptionFinder.cited(in: text, catalog: catalog).map(\.id)
    }

    @Test("FOIA exemptions are found by subsection, by number and by full citation")
    func federal() {
        #expect(ids("Portions are withheld under (b)(5).", foia) == ["foia-b5"])
        #expect(ids("We applied Exemptions 6 and 7(C) to names.", foia) == ["foia-b6", "foia-b7"])
        #expect(ids("withheld pursuant to 5 U.S.C. § 552(b)(4)", foia) == ["foia-b4"])
        #expect(ids("Exemption 5 protects this draft; see also 5 U.S.C. 552 (b) (6).", foia) == ["foia-b5", "foia-b6"])
    }

    @Test("An exemption is listed once however often the letter names it")
    func once() {
        #expect(ids("Exemption 6 applies. Under (b)(6) and 5 U.S.C. § 552(b)(6), names are withheld.", foia) == ["foia-b6"])
    }

    @Test("OPRA exemptions, which share one citation, are found by name")
    func newJersey() {
        let text = "The memo is exempt as advisory, consultative, or deliberative material and is attorney-client privileged."
        #expect(ids(text, opra) == ["opra-acd", "opra-attorney-client"])
    }

    @Test("A letter that names no exemption finds none")
    func none() {
        #expect(ids("We received your request on March 3, 2027 under N.J.S.A. 47:1A-1 et seq.", opra).isEmpty)
        #expect(ids("Your request was received under 5 U.S.C. § 552.", foia).isEmpty)
    }

    @Test("A provider answers for its own catalog")
    func provider() {
        #expect(FederalFOIA().exemptionsCited(in: "withheld under Exemption 4").map(\.id) == ["foia-b4"])
    }
}

// MARK: - Counting an extension through the engine

@Suite("Response intake: counting a window from a date")
@MainActor
struct ExtensionWindowTests {
    private let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)

    @Test("Business days skip the weekend; calendar days roll a weekend end to Monday")
    func windows() {
        // Friday March 5, 2027.
        let friday = date(2027, 3, 5)
        #expect(engine.date(byAdding: .businessDays(5), to: friday, lawID: NewJerseyOPRA.lawID) == date(2027, 3, 12))
        #expect(engine.date(byAdding: .calendarDays(10), to: friday, lawID: NewJerseyOPRA.lawID) == date(2027, 3, 15))
        #expect(engine.date(byAdding: .calendarDays(8), to: friday, lawID: NewJerseyOPRA.lawID) == date(2027, 3, 15))
        #expect(engine.date(byAdding: .noFixedDeadline, to: friday, lawID: NewJerseyOPRA.lawID) == nil)
    }
}

// MARK: - Reading a reply

@Suite("Response intake: what a reply proposes")
@MainActor
struct ReplyReaderTests {
    private let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)
    private var reader: ReplyReader { ReplyReader(deadlineEngine: engine) }
    private let today = date(2027, 7, 1)

    /// A request filed on `filed` and still waiting, with nothing recorded.
    private func facts(law: String = NewJerseyOPRA.lawID, filed: Date? = date(2027, 3, 3)) -> ReplyFacts {
        let due = filed.flatMap { engine.statutoryDueDate(forSubmissionOn: $0, lawID: law) }
        return ReplyFacts(
            lawID: law, submittedAt: filed, statutoryDueAt: due, effectiveDueAt: due,
            statusKey: BuiltInStatus.submitted.rawValue
        )
    }

    private func read(_ text: String, name: String = "letter.pdf", facts: ReplyFacts, sent: Date? = nil) -> ReplyReading {
        reader.read(ReplyDocument(name: name, text: text, date: sent), facts: facts, today: today)
    }

    @Test("An acknowledgement proposes marking the request acknowledged on the letter's date")
    func acknowledgement() {
        let reading = read("""
            March 4, 2027

            Dear Requester:

            This office acknowledges receipt of your Open Public Records Act request. \
            It has been assigned tracking number 2027-118.
            """, facts: facts())
        #expect(reading.replyDate == date(2027, 3, 4))
        #expect(reading.proposals.map(\.change) == [.acknowledge])
        #expect(reading.proposals.first?.evidence.contains("acknowledges receipt") == true)
    }

    @Test("An email's sent date is the reply date")
    func emailDate() {
        let reading = read("We have received your request.", name: "Re: OPRA request", facts: facts(), sent: date(2027, 3, 5))
        #expect(reading.replyDate == date(2027, 3, 5))
        #expect(reading.proposals.map(\.change) == [.acknowledge])
    }

    @Test("An extension letter that names a date proposes that date")
    func extensionWithDate() {
        let reading = read("""
            March 10, 2027
            Re: OPRA request
            The Township requires an extension of time to respond to your request. \
            We will respond on or before March 24, 2027.
            """, facts: facts())
        #expect(reading.proposals.map(\.change) == [.extend(until: date(2027, 3, 24), tierID: "")])
    }

    @Test("An extension under a statutory tier takes the tier's date from the deadline engine")
    func extensionWithTier() throws {
        let filed = date(2027, 3, 22)
        let reading = read("""
            April 5, 2027
            Due to unusual circumstances, namely the need to search for records at field facilities, \
            we are extending the time limit to respond to your request by ten additional working days \
            pursuant to 5 U.S.C. § 552(a)(6)(B).
            """, facts: facts(law: FederalFOIA.lawID, filed: filed))
        let tier = try #require(FederalFOIA().extensionTiers.first { $0.id == "foia-unusual" })
        let expected = try #require(engine.extensionDueDate(
            forSubmissionOn: filed, tier: tier, lawID: FederalFOIA.lawID, noticeOn: date(2027, 4, 5)
        ))
        #expect(reading.proposals.map(\.change) == [.extend(until: expected, tierID: "foia-unusual")])
    }

    @Test("An extension given only as a number of days is counted from the current due date by the engine")
    func extensionByDays() throws {
        let request = facts()
        let due = try #require(request.effectiveDueAt)
        let business = read("March 10, 2027. We need an additional five (5) business days to respond.", facts: request)
        let expectedBusiness = try #require(engine.date(byAdding: .businessDays(5), to: due, lawID: NewJerseyOPRA.lawID))
        #expect(business.proposals.map(\.change) == [.extend(until: expectedBusiness, tierID: "")])

        let calendarDays = read("March 10, 2027. The custodian requests an extension of 14 calendar days.", facts: request)
        let expectedCalendar = try #require(engine.date(byAdding: .calendarDays(14), to: due, lawID: NewJerseyOPRA.lawID))
        #expect(calendarDays.proposals.map(\.change) == [.extend(until: expectedCalendar, tierID: "")])
    }

    @Test("A date the agency expects to finish by is proposed as its stated due date, not as an extension")
    func statedDue() {
        let reading = read(
            "April 2, 2027. We anticipate completing the processing of your request by June 30, 2027.",
            facts: facts(law: FederalFOIA.lawID)
        )
        #expect(reading.proposals.map(\.change) == [.statedDue(date(2027, 6, 30))])
    }

    @Test("An invoice proposes the amount due as a charged fee; an estimate as an estimated one")
    func fees() {
        let invoice = read("""
            INVOICE
            Date: 3/15/2027
            Special service charge for 4 hours of review.
            Total due: $86.50
            Payment is due before the records are released.
            """, name: "Invoice 4471.pdf", facts: facts())
        #expect(invoice.replyDate == date(2027, 3, 15))
        #expect(invoice.proposals.map(\.change) == [.fee(amount: Decimal(string: "86.50")!, kind: .charged)])

        let estimate = read(
            "March 16, 2027. We estimate the cost of fulfilling your request. Estimated cost: $240.00. Please confirm.",
            facts: facts()
        )
        #expect(estimate.proposals.map(\.change) == [.fee(amount: 240, kind: .estimated)])
    }

    @Test("A denial proposes the exemptions it cites and a Denied outcome")
    func denial() {
        let reading = read("""
            May 3, 2027
            This is the final response to your request. Your request is denied in full. The records are \
            withheld in their entirety pursuant to Exemption 5, which protects deliberative process \
            material, and 5 U.S.C. § 552(b)(6).
            """, facts: facts(law: FederalFOIA.lawID))
        #expect(reading.proposals.map(\.change) == [
            .exemption(code: "foia-b5", name: "(b)(5) Deliberative process / privileges"),
            .exemption(code: "foia-b6", name: "(b)(6) Personal privacy"),
            .respond(.denied),
        ])
    }

    @Test("A no-records letter proposes No Responsive Records")
    func noRecords() {
        let reading = read(
            "March 9, 2027. A search was conducted and no responsive records were located.",
            facts: facts()
        )
        #expect(reading.proposals.map(\.change) == [.respond(.noRecords)])
    }

    @Test("A release letter proposes its page counts, the exemption it cites and Records Provided")
    func release() {
        let reading = read("""
            June 1, 2027
            We reviewed 57 pages. 40 pages are released in full, 12 pages are released in part, and \
            5 pages are withheld in full pursuant to Exemption 6. This completes our response to your request.
            """, facts: facts(law: FederalFOIA.lawID))
        #expect(reading.proposals.map(\.change) == [
            .exemption(code: "foia-b6", name: "(b)(6) Personal privacy"),
            .release(inFull: 40, inPart: 12, withheld: 5),
            .respond(.complete),
        ])
    }

    @Test("An interim release proposes a partial response, which keeps the request open")
    func interimRelease() {
        let reading = read(
            "June 1, 2027. This is our first interim release. Enclosed please find 120 pages released in full.",
            facts: facts(law: FederalFOIA.lawID)
        )
        #expect(reading.proposals.map(\.change) == [.release(inFull: 120, inPart: 0, withheld: 0), .respond(.partial)])
    }

    @Test("Nothing is proposed that the request already records")
    func alreadyRecorded() {
        var request = facts(law: FederalFOIA.lawID)
        request.acknowledgedAt = date(2027, 3, 4)
        request.feeAmounts = [Decimal(string: "86.50")!]
        request.exemptionCodes = ["foia-b6"]
        request.extendedDueAt = date(2027, 5, 14)
        let reading = read("""
            April 1, 2027
            We acknowledge receipt of your request. We require an extension until May 14, 2027. \
            Names are withheld under Exemption 6. Total due: $86.50
            """, facts: request)
        #expect(reading.proposals.isEmpty)
    }

    @Test("A resolved request is offered no new outcome, and a draft no acknowledgement or outcome")
    func resolvedAndDraft() {
        var resolved = facts()
        resolved.isResolved = true
        resolved.statusKey = BuiltInStatus.denied.rawValue
        #expect(read("March 9, 2027. Your request is denied.", facts: resolved).proposals.isEmpty)

        let draft = facts(filed: nil)
        #expect(read("March 9, 2027. We acknowledge receipt. Your request is denied.", facts: draft).proposals.isEmpty)
    }

    @Test("The banner's line names one reply, or counts several")
    func summary() {
        let one = ReplyReading(documentName: "Denial letter.pdf", kind: .denial, replyDate: today, proposals: [
            ReplyProposal(id: "respond", change: .respond(.denied), evidence: ""),
        ])
        var two = one
        two.proposals.append(ReplyProposal(id: "acknowledge", change: .acknowledge, evidence: ""))
        #expect(ReplyReading.summary(of: [one]) == "“Denial letter.pdf” suggests 1 update")
        #expect(ReplyReading.summary(of: [two]) == "“Denial letter.pdf” suggests 2 updates")
        #expect(ReplyReading.summary(of: [one, two]) == "2 replies suggest 3 updates")
    }

    @Test("Released records with no letter in them propose nothing")
    func plainRecords() {
        let reading = read("""
            MINUTES OF THE REGULAR MEETING OF THE TOWNSHIP COUNCIL
            February 2, 2027
            Roll call. Present: five members. The meeting was called to order at 7:00 PM. \
            Resolution 2027-14 authorizing payment of bills in the amount of $41,220.18 was adopted.
            """, name: "Minutes 2027-02-02.pdf", facts: facts())
        #expect(reading.proposals.isEmpty)
    }
}

// MARK: - Applying what the user accepted

@Suite("Response intake: applying accepted proposals")
@MainActor
struct ResponseIntakeApplyTests {
    private let environment = makeImportEnvironment()
    private var context: ModelContext { environment.modelContainer.mainContext }
    private var workflow: RequestWorkflowService { environment.workflow }
    private var intake: ResponseIntakeService { environment.intake }

    private func filedRequest(_ title: String, law: String = NewJerseyOPRA.lawID, on filed: Date = date(2027, 3, 3)) -> RecordsRequest {
        let request = workflow.createRequest(title: title, in: nil, agency: nil, context: context)
        request.lawID = law
        workflow.markSubmitted(request, on: filed, method: .email, context: context)
        return request
    }

    private func reading(_ changes: [ReplyChange], on day: Date, name: String = "Reply.pdf") -> ReplyReading {
        ReplyReading(
            documentName: name, kind: .responseLetter, replyDate: day,
            proposals: changes.enumerated().map { ReplyProposal(id: "p\($0.offset)", change: $0.element, evidence: "") }
        )
    }

    @Test("The facts a reply is read against come from the request")
    func factsFromRequest() {
        let request = filedRequest("Overtime records")
        workflow.addFee(amount: 12, kind: .charged, note: "", to: request, context: context)
        workflow.recordExemption(code: "opra-acd", name: "Advisory, consultative, or deliberative", on: request, context: context)
        let facts = intake.facts(for: request)
        #expect(facts.lawID == NewJerseyOPRA.lawID)
        #expect(facts.submittedAt == date(2027, 3, 3))
        #expect(facts.effectiveDueAt == request.effectiveDueDate)
        #expect(facts.feeAmounts == [12])
        #expect(facts.exemptionCodes == ["opra-acd"])
        #expect(!facts.isResolved)
    }

    @Test("Accepted proposals are written through the workflow, dated the day of the reply")
    func appliesThroughWorkflow() {
        let request = filedRequest("Body camera footage", law: FederalFOIA.lawID)
        let reply = reading([
            .acknowledge,
            .fee(amount: Decimal(string: "86.50")!, kind: .charged),
            .exemption(code: "foia-b6", name: "(b)(6) Personal privacy"),
            .release(inFull: 40, inPart: 12, withheld: 5),
            .respond(.complete),
        ], on: date(2027, 3, 10))

        let applied = intake.apply(reply.proposals, from: reply, to: request, context: context)

        #expect(applied == 5)
        #expect(request.acknowledgedAt == date(2027, 3, 10))
        #expect(request.feeList.map(\.amount) == [Decimal(string: "86.50")!])
        #expect(request.feeList.first?.kind == .charged)
        #expect(request.feeList.first?.note == "From “Reply.pdf”")
        #expect(request.exemptionList.map(\.code) == ["foia-b6"])
        #expect(request.exemptionList.first?.claimedOn == date(2027, 3, 10))
        #expect(request.releaseList.map(\.pagesReleasedInFull) == [40])
        #expect(request.releaseList.map(\.pagesReleasedInPart) == [12])
        #expect(request.releaseList.map(\.pagesWithheld) == [5])
        #expect(request.statusKey == BuiltInStatus.completed.rawValue)
        #expect(request.completedAt == date(2027, 3, 10))
        let kinds = Set(request.eventList.map(\.kind))
        #expect(kinds.isSuperset(of: [.acknowledged, .feeRecorded, .releaseRecorded, .completed]))
    }

    @Test("An accepted extension moves the due date and records the tier and the notice date")
    func appliesExtension() throws {
        let filed = date(2027, 3, 22)
        let request = filedRequest("Contract file", law: FederalFOIA.lawID, on: filed)
        let tier = try #require(FederalFOIA().extensionTiers.first)
        let until = try #require(environment.deadlineEngine.extensionDueDate(
            forSubmissionOn: filed, tier: tier, lawID: FederalFOIA.lawID, noticeOn: date(2027, 4, 5)
        ))
        let reply = reading([.extend(until: until, tierID: tier.id)], on: date(2027, 4, 5))

        intake.apply(reply.proposals, from: reply, to: request, context: context)

        #expect(request.extendedDueAt == until)
        #expect(request.effectiveDueDate == until)
        #expect(request.extensionTierID == tier.id)
        #expect(request.extensionNoticeOn == date(2027, 4, 5))
        #expect(request.statusKey == BuiltInStatus.extensionGranted.rawValue)
    }

    @Test("An accepted stated due date is kept beside the statutory one, with a timeline entry")
    func appliesStatedDue() {
        let request = filedRequest("Inspection reports")
        let statutory = request.statutoryDueAt
        let reply = reading([.statedDue(date(2027, 6, 30))], on: date(2027, 4, 2))

        intake.apply(reply.proposals, from: reply, to: request, context: context)

        #expect(request.agencyStatedDueAt == date(2027, 6, 30))
        #expect(request.statutoryDueAt == statutory)
        #expect(request.eventList.contains { $0.title == "Agency Stated a Due Date" })
    }

    @Test("Only what was accepted is applied; accepting nothing changes nothing")
    func onlyAccepted() {
        let request = filedRequest("Payroll ledger")
        let reply = reading([.acknowledge, .respond(.denied)], on: date(2027, 3, 9))
        let eventsBefore = request.eventList.count

        #expect(intake.apply([], from: reply, to: request, context: context) == 0)
        #expect(request.eventList.count == eventsBefore)
        #expect(request.statusKey == BuiltInStatus.submitted.rawValue)

        intake.apply([reply.proposals[0]], from: reply, to: request, context: context)
        #expect(request.statusKey == BuiltInStatus.acknowledged.rawValue)
        #expect(request.completedAt == nil)
    }

    @Test("The review sheet starts with nothing ticked and applies ticked changes as corrected")
    func reviewModel() {
        let request = filedRequest("Meeting recordings")
        let reply = reading([.fee(amount: Decimal(string: "86.50")!, kind: .charged), .respond(.denied)], on: date(2027, 3, 9))
        let empty = reading([], on: date(2027, 3, 9), name: "Minutes.pdf")
        let model = ReplyReviewModel(readings: [reply, empty])

        // A reply that proposes nothing has nothing to review.
        #expect(model.replies.count == 1)
        #expect(model.acceptedCount == 0)
        #expect(!model.canApply)

        model.replies[0].items[0].isAccepted = true
        model.replies[0].items[0].amount = 90
        model.replies[0].items[0].feeKind = .estimated
        model.replies[0].replyDate = date(2027, 3, 8)
        #expect(model.acceptedCount == 1)
        #expect(model.canApply)

        model.replies[0].items[0].amount = 0
        #expect(!model.canApply)
        model.replies[0].items[0].amount = 90

        #expect(model.apply(to: request, intake: intake, context: context) == 1)
        #expect(request.feeList.map(\.amount) == [90])
        #expect(request.feeList.first?.kind == .estimated)
        #expect(request.feeList.first?.incurredAt == date(2027, 3, 8))
        // The outcome wasn't ticked.
        #expect(request.statusKey == BuiltInStatus.submitted.rawValue)
    }

    @Test("Each kind of change reads plainly in the sheet")
    func wording() {
        let laws = environment.lawRegistry
        #expect(ReplyWording.title(for: .acknowledge, lawID: FederalFOIA.lawID, laws: laws) == "Mark acknowledged")
        #expect(ReplyWording.title(for: .respond(.noRecords), lawID: FederalFOIA.lawID, laws: laws)
            == "Record the response: No Responsive Records")
        #expect(ReplyWording.title(for: .release(inFull: 40, inPart: 12, withheld: 5), lawID: FederalFOIA.lawID, laws: laws)
            == "Record pages: 40 in full, 12 in part, 5 withheld")
        #expect(ReplyWording.title(for: .extend(until: date(2027, 4, 30), tierID: "foia-unusual"), lawID: FederalFOIA.lawID, laws: laws)
            .hasSuffix(": Unusual circumstances"))
    }

    @Test("Setting the agency's stated due date by hand logs it and can be cleared")
    func statedDueWorkflow() {
        let request = filedRequest("Bid tabulations")
        workflow.setAgencyStatedDueDate(request, to: date(2027, 5, 1), context: context)
        #expect(request.agencyStatedDueAt == date(2027, 5, 1))
        workflow.setAgencyStatedDueDate(request, to: nil, context: context)
        #expect(request.agencyStatedDueAt == nil)
    }
}

// MARK: - Dropping a reply on a request

@Suite("Response intake: a reply dropped on a request")
@MainActor
struct ResponseIntakeDropTests {
    private let environment = makeImportEnvironment()
    private var context: ModelContext { environment.modelContainer.mainContext }
    private var intake: ResponseIntakeService { environment.intake }

    private func filedRequest() -> RecordsRequest {
        let request = environment.workflow.createRequest(title: "Dispatch logs", in: nil, agency: nil, context: context)
        environment.workflow.markSubmitted(request, on: date(2027, 3, 3), method: .email, context: context)
        return request
    }

    private func temporaryFile(named name: String, _ contents: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "intake-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name)
        try Data(contents.utf8).write(to: url)
        return url
    }

    /// Waits for text recognition of the request's attachments to finish.
    private func waitForText(on request: RecordsRequest) async throws {
        for _ in 0..<400 {
            if request.attachmentList.allSatisfy({ $0.ocrState == .completed || $0.ocrState == .failed }) { return }
            try await Task.sleep(for: .milliseconds(25))
        }
    }

    @Test("A dropped email is filed as before, and its proposals wait for the user: nothing is applied")
    func droppedEmail() async throws {
        let request = filedRequest()
        let url = try temporaryFile(named: "Re OPRA request.eml", """
            From: clerk@example.gov\r
            To: requester@example.org\r
            Subject: Re: OPRA request\r
            Date: Thu, 04 Mar 2027 15:00:00 +0000\r
            \r
            This office acknowledges receipt of your request. A special service charge applies. Total due: $35.00\r

            """)

        await intake.attachReplies([url], to: request, context: context)

        #expect(request.emailList.count == 1)
        let suggestions = intake.suggestions(for: request)
        #expect(suggestions.count == 1)
        #expect(suggestions.first?.documentName == "Re: OPRA request")
        #expect(suggestions.first?.proposals.map(\.change) == [.acknowledge, .fee(amount: 35, kind: .charged)])
        // Reading proposes; it never writes.
        #expect(request.statusKey == BuiltInStatus.submitted.rawValue)
        #expect(request.acknowledgedAt == nil)
        #expect(request.feeList.isEmpty)
    }

    @Test("A dropped letter is read once its text is recognized")
    func droppedLetter() async throws {
        let request = filedRequest()
        let url = try temporaryFile(named: "Denial letter.txt", "March 9, 2027\nYour request is denied. The records are exempt as criminal investigatory records.")

        await intake.attachReplies([url], to: request, context: context)
        try await waitForText(on: request)

        #expect(request.attachmentList.count == 1)
        let suggestions = intake.suggestions(for: request)
        #expect(suggestions.first?.documentName == "Denial letter.txt")
        #expect(suggestions.first?.proposals.map(\.change) == [
            .exemption(code: "opra-criminal-investigatory", name: "Criminal investigatory records"),
            .respond(.denied),
        ])
        #expect(request.statusKey == BuiltInStatus.submitted.rawValue)
    }

    @Test("Dropped records that propose nothing raise no suggestion")
    func droppedRecords() async throws {
        let request = filedRequest()
        let url = try temporaryFile(named: "Minutes.txt", "Minutes of the regular meeting. Roll call. The meeting was called to order.")

        await intake.attachReplies([url], to: request, context: context)
        try await waitForText(on: request)

        #expect(request.attachmentList.count == 1)
        #expect(intake.suggestions(for: request).isEmpty)
    }

    @Test("Applying or dismissing a suggestion takes it off the request")
    func clearing() async throws {
        let request = filedRequest()
        let url = try temporaryFile(named: "Ack.eml", """
            From: clerk@example.gov\r
            Subject: Received\r
            Date: Thu, 04 Mar 2027 15:00:00 +0000\r
            \r
            We have received your request.\r

            """)
        await intake.attachReplies([url], to: request, context: context)
        let reply = try #require(intake.suggestions(for: request).first)

        intake.apply(reply.proposals, from: reply, to: request, context: context)
        #expect(intake.suggestions(for: request).isEmpty)
        #expect(request.statusKey == BuiltInStatus.acknowledged.rawValue)

        await intake.attachReplies([try temporaryFile(named: "Ack 2.eml", """
            From: clerk@example.gov\r
            Subject: Fee\r
            Date: Fri, 05 Mar 2027 15:00:00 +0000\r
            \r
            Total due: $10.00\r

            """)], to: request, context: context)
        #expect(intake.suggestions(for: request).count == 1)
        intake.dismissSuggestions(for: request)
        #expect(intake.suggestions(for: request).isEmpty)
        #expect(request.feeList.isEmpty)
    }

    @Test("A filed document can be read again on demand")
    func readAgain() async throws {
        let request = filedRequest()
        let url = try temporaryFile(named: "Extension.txt", "March 8, 2027\nWe require an extension of time. We will respond by March 22, 2027.")
        await environment.workflow.attachFiles([url], to: request, context: context)
        try await waitForText(on: request)
        let attachment = try #require(request.attachmentList.first)

        // Filed without intake: nothing is waiting.
        #expect(intake.suggestions(for: request).isEmpty)
        let reply = try #require(intake.reading(of: attachment))
        #expect(reply.proposals.map(\.change) == [.extend(until: date(2027, 3, 22), tierID: "")])
    }
}
