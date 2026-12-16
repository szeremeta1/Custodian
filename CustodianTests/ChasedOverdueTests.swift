//
//  ChasedOverdueTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  "Overdue" means it is our move: the agency is past its due date and
//  nothing has gone out from us since, or the date we set to chase again
//  has come with no answer. A request we chased after its due date waits,
//  shown but not alarmed, until its next follow-up date. A request no
//  statute gives a deadline never computes an overdue at all. The
//  scenarios are invented, shaped like the ones that filled the Overdue
//  tile with requests that had all been chased: a long-late federal
//  request in mediation, a late appeal given ten working days by a final
//  notice, a federal request answered "in processing" after a status
//  inquiry, and municipal requests chased the day after an extension ran
//  out. Every date is pinned, so nothing drifts with the clock.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

private func makeTestEnvironment() -> AppEnvironment {
    let suite = "CustodianTests-\(UUID().uuidString)"
    let store = UserDefaults(suiteName: suite) ?? .standard
    let settings = AppSettings(store: store)
    settings.notificationsEnabled = false
    return AppEnvironment(
        settings: settings,
        modelContainer: PersistenceController.makeInMemoryContainer(),
        attachmentStore: .makeEphemeral(),
        defaults: store
    )
}

private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 10, minute: Int = 0) throws -> Date {
    try #require(Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
}

private func sameDay(_ lhs: Date?, _ rhs: Date) -> Bool {
    guard let lhs else { return false }
    return Calendar.current.isDate(lhs, inSameDayAs: rhs)
}

@Suite("Chased, past due and no legal deadline")
@MainActor
struct ChasedOverdueTests {
    /// Wednesday, December 16, 2026: the day the Overdue tile showed ten
    /// requests that had all been chased.
    private func reportDay() throws -> Date { try day(2026, 12, 16, hour: 15) }

    private func submittedRequest(
        _ title: String,
        on date: Date,
        lawID: String,
        in environment: AppEnvironment
    ) -> RecordsRequest {
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: title, in: nil, agency: nil, context: context)
        request.lawID = lawID
        environment.workflow.markSubmitted(request, on: date, method: .email, context: context)
        return request
    }

    /// An email we sent the agency, filed on the request: the way a chase
    /// arrives through File → Import, a dropped .eml or the assistant's
    /// file_correspondence.
    @discardableResult
    private func fileSentEmail(_ subject: String, on date: Date, to request: RecordsRequest, in environment: AppEnvironment) -> EmailMessage {
        let context = environment.modelContainer.mainContext
        let email = EmailMessage(subject: subject, sender: "requester@example.com", recipients: "foia@agency.example")
        email.direction = .outgoing
        email.sentAt = date
        email.request = request
        context.insert(email)
        try? context.save()
        return email
    }

    // MARK: Chased after the due date

    @Test("A long-late federal request chased after its due date waits until the follow-up date, then is overdue again")
    func chasedAfterDueWaitsUntilFollowUp() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try reportDay()
        // Filed Aug 24: twenty working days end Tuesday, Sep 22.
        let request = submittedRequest("Visa records", on: try day(2026, 8, 24), lawID: FederalFOIA.lawID, in: environment)
        #expect(sameDay(request.effectiveDueDate, try day(2026, 9, 22)))
        environment.workflow.recordReply(request, kind: .other, on: try day(2026, 10, 28), summary: "Assigned; backlog.", context: context)

        // Nothing sent after the due date: overdue, 58 business days.
        let before = environment.agenda.assessment(for: request, asOf: now)
        #expect(before.isOverdue)
        #expect(before.phase == .overdue(businessDaysOverdue: 58))

        // Status inquiry Dec 8, then into mediation, waiting until Dec 21.
        fileSentEmail("Status of request", on: try day(2026, 12, 8, hour: 9, minute: 35), to: request, in: environment)
        environment.workflow.setFollowUpOverride(request, to: try day(2026, 12, 21), context: context)

        let after = environment.agenda.assessment(for: request, asOf: now)
        #expect(!after.isOverdue)
        // Still legally late: reports and the badge's days keep counting.
        #expect(after.phase == .overdue(businessDaysOverdue: 58))
        let agenda = environment.agenda.agenda(for: [request], asOf: now)
        #expect(agenda.overdue.isEmpty)
        #expect(agenda.followUpsDue.isEmpty)
        let metrics = DashboardMetrics(requests: [request], statusCatalog: environment.statusCatalog, agenda: agenda, now: now)
        #expect(metrics.overdue.isEmpty)

        // Dec 21 comes with no answer: overdue again, and time to chase.
        let followUpDay = try day(2026, 12, 21)
        #expect(environment.agenda.assessment(for: request, asOf: followUpDay).isOverdue)
        let later = environment.agenda.agenda(for: [request], asOf: followUpDay)
        #expect(later.overdue.map(\.request.uid) == [request.uid])
        #expect(later.followUpsDue.map(\.request.uid) == [request.uid])
    }

    @Test("A late appeal given ten working days by a final notice waits until Dec 30; its due date is the statutory Sep 22")
    func appealFinalNoticeWaitsTenWorkingDays() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try reportDay()
        let appeal = submittedRequest("Appeal of no-records answer", on: try day(2026, 8, 24), lawID: FederalFOIA.lawID, in: environment)

        // "58 days over" is business days: due Sep 22, the date the
        // agency's own twenty-working-day limit ended, not Oct 19.
        let legal = environment.agenda.assessment(for: appeal, asOf: now)
        #expect(sameDay(legal.dueDate, try day(2026, 9, 22)))
        #expect(legal.phase == .overdue(businessDaysOverdue: 58))

        fileSentEmail("Follow-up", on: try day(2026, 11, 5), to: appeal, in: environment)
        fileSentEmail("Second follow-up", on: try day(2026, 12, 2, hour: 14, minute: 40), to: appeal, in: environment)
        fileSentEmail("Final notice: ten working days", on: try day(2026, 12, 15, hour: 11, minute: 56), to: appeal, in: environment)
        environment.workflow.setFollowUpOverride(appeal, to: try day(2026, 12, 30), context: context)

        #expect(!environment.agenda.assessment(for: appeal, asOf: now).isOverdue)
        #expect(!environment.agenda.assessment(for: appeal, asOf: try day(2026, 12, 29)).isOverdue)
        #expect(environment.agenda.assessment(for: appeal, asOf: try day(2026, 12, 30)).isOverdue)
    }

    @Test("Without a date set by hand, a chase after the due date waits five business days")
    func chaseWithoutFollowUpDateWaitsFiveBusinessDays() throws {
        let environment = makeTestEnvironment()
        let now = try reportDay()
        let appeal = submittedRequest("Appeal", on: try day(2026, 8, 24), lawID: FederalFOIA.lawID, in: environment)
        fileSentEmail("Final notice", on: try day(2026, 12, 15, hour: 11, minute: 56), to: appeal, in: environment)

        let followUp = environment.deadlineEngine.followUpDate(for: appeal, statusCatalog: environment.statusCatalog)
        #expect(sameDay(followUp, try day(2026, 12, 22)))
        #expect(!environment.agenda.assessment(for: appeal, asOf: now).isOverdue)
        #expect(environment.agenda.assessment(for: appeal, asOf: try day(2026, 12, 22)).isOverdue)
    }

    @Test("A follow-up date set before the latest chase gives way to it")
    func staleFollowUpDateGivesWayToLaterChase() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try reportDay()
        let request = submittedRequest("Late request", on: try day(2026, 8, 24), lawID: FederalFOIA.lawID, in: environment)
        environment.workflow.setFollowUpOverride(request, to: try day(2026, 12, 10), context: context)
        fileSentEmail("Chase", on: try day(2026, 12, 15, hour: 10, minute: 31), to: request, in: environment)

        let followUp = environment.deadlineEngine.followUpDate(for: request, statusCatalog: environment.statusCatalog)
        #expect(sameDay(followUp, try day(2026, 12, 22)))
        #expect(!environment.agenda.assessment(for: request, asOf: now).isOverdue)
    }

    // MARK: Federal request answered "in processing"

    @Test("A federal request chased the day after its statutory date and answered 'in processing' is not overdue")
    func federalStatusInquiryAnswered() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try reportDay()
        // Filed Nov 5: twenty working days (Veterans Day and
        // Thanksgiving off) end Monday, Dec 7. "7 days over" on Dec 16 is
        // seven business days past that, not the Dec 9 reply.
        let request = submittedRequest("Bureau file", on: try day(2026, 11, 5), lawID: FederalFOIA.lawID, in: environment)
        #expect(sameDay(request.effectiveDueDate, try day(2026, 12, 7)))
        #expect(environment.agenda.assessment(for: request, asOf: now).phase == .overdue(businessDaysOverdue: 7))

        fileSentEmail("Status inquiry", on: try day(2026, 12, 8, hour: 14, minute: 18), to: request, in: environment)
        environment.workflow.recordReply(request, kind: .other, on: try day(2026, 12, 9, hour: 8, minute: 40), summary: "In initial processing; no estimate yet.", context: context)

        #expect(!environment.agenda.assessment(for: request, asOf: now).isOverdue)
        #expect(environment.agenda.agenda(for: [request], asOf: now).overdue.isEmpty)
        // The answer came after the clock ran out: the enquiry window
        // (twenty business days from the reply) before chasing again.
        let followUp = environment.deadlineEngine.followUpDate(for: request, statusCatalog: environment.statusCatalog)
        #expect(sameDay(followUp, try day(2027, 1, 8)))
    }

    // MARK: No legal deadline

    @Test("A request no statute governs never computes an overdue from a processing estimate")
    func noLegalDeadlineIsNeverOverdue() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try reportDay()
        let request = submittedRequest("Records, no statute", on: try day(2026, 11, 5), lawID: LawRegistry.otherLawID, in: environment)
        #expect(request.statutoryDueAt == nil)
        // The body gave a processing estimate. It isn't a legal deadline.
        environment.workflow.setAgencyStatedDueDate(request, to: try day(2026, 12, 9), context: context)

        let assessment = environment.agenda.assessment(for: request, asOf: now)
        #expect(!assessment.isOverdue)
        #expect(environment.agenda.agenda(for: [request], asOf: now).overdue.isEmpty)
        let metrics = DashboardMetrics(
            requests: [request],
            statusCatalog: environment.statusCatalog,
            agenda: environment.agenda.agenda(for: [request], asOf: now),
            now: now
        )
        #expect(metrics.overdue.isEmpty)
    }

    // MARK: Extensions

    @Test("An extension replaces the due date; chased the day after it ran out, the request waits")
    func extensionThenChase() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try reportDay()
        let request = submittedRequest("Police report", on: try day(2026, 11, 20), lawID: NewJerseyOPRA.lawID, in: environment)
        environment.workflow.grantExtension(request, until: try day(2026, 12, 15), note: "Staff shortage.", on: try day(2026, 12, 1), context: context)
        #expect(sameDay(request.effectiveDueDate, try day(2026, 12, 15)))

        // Nothing sent since Dec 15: one business day over, and overdue.
        let unchased = environment.agenda.assessment(for: request, asOf: now)
        #expect(unchased.phase == .overdue(businessDaysOverdue: 1))
        #expect(unchased.isOverdue)

        // A chase on the due date itself is early and doesn't count.
        fileSentEmail("Early reminder", on: try day(2026, 12, 15, hour: 16), to: request, in: environment)
        #expect(environment.agenda.assessment(for: request, asOf: now).isOverdue)

        // Chased at 10:49 on the first overdue day: waiting.
        fileSentEmail("Chase", on: try day(2026, 12, 16, hour: 10, minute: 49), to: request, in: environment)
        #expect(!environment.agenda.assessment(for: request, asOf: now).isOverdue)
        let followUp = environment.deadlineEngine.followUpDate(for: request, statusCatalog: environment.statusCatalog)
        #expect(sameDay(followUp, try day(2026, 12, 23)))
    }

    // MARK: Logging a follow-up

    @Test("Logging a follow-up after the due date sets the next date, and the request shows as chased, waiting")
    func logFollowUpSetsNextDate() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try reportDay()
        let request = submittedRequest("Visa records", on: try day(2026, 8, 24), lawID: FederalFOIA.lawID, in: environment)

        let next = environment.workflow.logFollowUp(
            request, channel: .mediation, summary: "Added to the mediation case.",
            on: try day(2026, 12, 15, hour: 10, minute: 31), nextFollowUp: try day(2026, 12, 21), context: context
        )
        #expect(sameDay(next, try day(2026, 12, 21)))
        #expect(sameDay(request.followUpOverrideAt, try day(2026, 12, 21)))
        let entry = try #require(request.eventList.first { $0.kind == .followUpSent })
        #expect(entry.detail.contains("Via mediation request."))

        let assessment = environment.agenda.assessment(for: request, asOf: now)
        #expect(assessment.isChasedWaiting)
        #expect(assessment.isPastDue)
        #expect(!assessment.isOverdue)
        #expect(assessment.urgency == .onTrack)
        guard case .chased(let lastChase, let until, let replied) = assessment.standing else {
            Issue.record("Expected a chased standing, got \(assessment.standing)")
            return
        }
        #expect(sameDay(lastChase, try day(2026, 12, 15)))
        #expect(sameDay(until, try day(2026, 12, 21)))
        #expect(replied == nil)
        #expect(assessment.countdownText?.hasPrefix("Chased, waiting to ") == true)
        #expect(assessment.summaryText?.contains("58 business days") == true)
        #expect(assessment.summaryText?.contains("waiting until") == true)

        let agenda = environment.agenda.agenda(for: [request], asOf: now)
        #expect(agenda.chasedWaiting.map(\.request.uid) == [request.uid])
        #expect(agenda.dueThisWeek.isEmpty)
        let metrics = DashboardMetrics(requests: [request], statusCatalog: environment.statusCatalog, agenda: agenda, now: now)
        #expect(metrics.overdue.isEmpty)
        #expect(metrics.chasedWaiting.map(\.uid) == [request.uid])
        #expect(!metrics.isCaughtUp || metrics.followUpsDue.isEmpty)
    }

    @Test("Logging a follow-up with no next date clears a manual date it has acted on")
    func logFollowUpClearsStaleDate() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = submittedRequest("Late request", on: try day(2026, 8, 24), lawID: FederalFOIA.lawID, in: environment)
        environment.workflow.setFollowUpOverride(request, to: try day(2026, 12, 10), context: context)

        let next = environment.workflow.logFollowUp(request, channel: .portal, on: try day(2026, 12, 15), context: context)
        #expect(request.followUpOverrideAt == nil)
        #expect(sameDay(next, try day(2026, 12, 22)))
    }

    @Test("A contact logged after the due date is a chase too")
    func contactLoggedIsAChase() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try reportDay()
        let request = submittedRequest("Police report", on: try day(2026, 11, 20), lawID: NewJerseyOPRA.lawID, in: environment)
        environment.workflow.grantExtension(request, until: try day(2026, 12, 14), context: context)
        #expect(environment.agenda.assessment(for: request, asOf: now).isOverdue)
        environment.workflow.logContact(request, method: .phone, person: "Records clerk", summary: "Asked for the records.", on: try day(2026, 12, 15), context: context)
        #expect(environment.agenda.assessment(for: request, asOf: now).isChasedWaiting)
    }

    @Test("An agency answer after the chase keeps the request off Overdue when its follow-up date comes")
    func agencyAnswerAfterChase() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = submittedRequest("Spill file", on: try day(2026, 11, 20), lawID: NewJerseyOPRA.lawID, in: environment)
        environment.workflow.setAgencyStatedDueDate(request, to: try day(2026, 12, 14), context: context)
        environment.workflow.logFollowUp(request, channel: .email, on: try day(2026, 12, 15, hour: 14, minute: 19), nextFollowUp: try day(2026, 12, 18), context: context)
        environment.workflow.recordReply(request, kind: .other, on: try day(2026, 12, 15, hour: 14, minute: 38), summary: "Still waiting on a file officer.", context: context)

        let followUpDay = try day(2026, 12, 18)
        let assessment = environment.agenda.assessment(for: request, asOf: followUpDay)
        #expect(!assessment.isOverdue)
        guard case .chased(_, _, let replied) = assessment.standing else {
            Issue.record("Expected a chased standing")
            return
        }
        #expect(sameDay(replied, try day(2026, 12, 15)))
        #expect(assessment.countdownText?.hasPrefix("Chased, answered; follow up ") == true)
        // Still the user's turn to follow up on that day.
        #expect(environment.agenda.agenda(for: [request], asOf: followUpDay).followUpsDue.map(\.request.uid) == [request.uid])
    }

    @Test("No legal deadline: said on the badge, never in Up Next, Due This Week or an overdue alert")
    func noLegalDeadlineShownAndNeverAlerted() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try reportDay()
        let request = submittedRequest("Records, no statute", on: try day(2026, 11, 5), lawID: LawRegistry.otherLawID, in: environment)
        environment.workflow.setAgencyStatedDueDate(request, to: try day(2026, 12, 18), context: context)

        let assessment = environment.agenda.assessment(for: request, asOf: now)
        #expect(assessment.hasNoLegalDeadline)
        #expect(assessment.countdownText == "No legal deadline")
        #expect(assessment.urgency == .none)
        let agenda = environment.agenda.agenda(for: [request], asOf: now)
        #expect(agenda.upNext.isEmpty)
        #expect(agenda.dueThisWeek.isEmpty)
        #expect(!environment.workflow.deadlineReminders(context: context).contains { $0.uid == request.uid && $0.kind == .response })

        // A follow-up date set by hand is what the badge shows then.
        environment.workflow.setFollowUpOverride(request, to: try day(2026, 12, 21), context: context)
        let withDate = environment.agenda.assessment(for: request, asOf: now)
        #expect(withDate.countdownText?.hasPrefix("No legal deadline · follow up ") == true)
        #expect(!withDate.isOverdue)
    }

    @Test("A later extension after a chase makes the request not yet due")
    func extensionAfterChase() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try reportDay()
        let request = submittedRequest("Permits", on: try day(2026, 11, 2), lawID: NewJerseyOPRA.lawID, in: environment)
        fileSentEmail("Chase", on: try day(2026, 11, 13), to: request, in: environment)
        environment.workflow.grantExtension(request, until: try day(2026, 12, 22), on: try day(2026, 11, 16), context: context)

        let assessment = environment.agenda.assessment(for: request, asOf: now)
        #expect(!assessment.isOverdue)
        #expect(assessment.phase == .pending(businessDaysRemaining: 4))
    }
}
