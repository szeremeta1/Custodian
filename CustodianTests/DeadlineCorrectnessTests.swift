//
//  DeadlineCorrectnessTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The rules a due date has to get right, for every law Custodian counts:
//
//  1. The day of receipt is day zero. A request that arrives on a
//     weekend, a holiday or a day the office is closed is received on
//     the next business day.
//  2. Weekends, the law's holidays and the agency's own closed days are
//     not business days.
//  3. The response is due by the END of the due date: a request is not
//     overdue, and not to be chased, until the next business day.
//  4. A manual override wins; otherwise the due date is the extended (or
//     statutory) date, or a later date the agency itself gave.
//
//  Regression (December 3, 2026): a New Jersey township received an OPRA
//  request on Thursday, November 19, 2026 and was closed November 26 and
//  27. Custodian counted November 27 as a business day, showed the
//  request due December 1 and overdue from December 2, and a follow-up
//  went out the morning of December 3, the day the township's own
//  receipt gave as the due date. The cases below marked "real" are dates
//  from real receipts, with nothing but the dates kept.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

private let calendar = Calendar(identifier: .gregorian)

private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

/// "2026-11-19" → that day.
private func day(_ iso: String) -> Date {
    let parts = iso.split(separator: "-").compactMap { Int($0) }
    return date(parts[0], parts[1], parts[2])
}

struct DueDateCase: Sendable, CustomTestStringConvertible {
    var law: String
    var received: String
    var due: String
    var why: String
    var closedDays = ""

    var testDescription: String { "\(law) received \(received) → \(due) (\(why))" }
}

@Suite("Day zero, business days and holidays")
@MainActor
struct DueDateRuleTests {
    let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)

    nonisolated static let cases: [DueDateCase] = [
        // New Jersey OPRA: 7 business days.
        DueDateCase(law: "us-nj-opra", received: "2026-11-19", due: "2026-12-02", why: "the regression: November 26 and 27 are closed"),
        DueDateCase(law: "us-nj-opra", received: "2026-11-20", due: "2026-12-03", why: "Friday before Thanksgiving week"),
        DueDateCase(law: "us-nj-opra", received: "2026-11-21", due: "2026-12-04", why: "real: sent on a Saturday, received Monday; two agencies' receipts say December 4"),
        DueDateCase(law: "us-nj-opra", received: "2026-11-22", due: "2026-12-04", why: "Sunday: received Monday"),
        DueDateCase(law: "us-nj-opra", received: "2026-11-23", due: "2026-12-04", why: "Monday of Thanksgiving week"),
        DueDateCase(law: "us-nj-opra", received: "2026-11-26", due: "2026-12-09", why: "Thanksgiving: received Monday, November 30"),
        DueDateCase(law: "us-nj-opra", received: "2026-11-27", due: "2026-12-09", why: "day after Thanksgiving: received Monday"),
        DueDateCase(law: "us-nj-opra", received: "2026-11-28", due: "2026-12-09", why: "real: sent on a Saturday; the agency's receipt says December 9"),
        DueDateCase(law: "us-nj-opra", received: "2026-12-01", due: "2026-12-10", why: "real: an ordinary week; two receipts say December 10"),
        DueDateCase(law: "us-nj-opra", received: "2026-12-02", due: "2026-12-11", why: "an ordinary week"),
        DueDateCase(law: "us-nj-opra", received: "2026-12-16", due: "2026-12-28", why: "Christmas Day is skipped"),
        DueDateCase(law: "us-nj-opra", received: "2026-12-16", due: "2026-12-29", why: "the agency is also closed December 24", closedDays: "2026-12-24 Christmas Eve"),
        DueDateCase(law: "us-nj-opra", received: "2026-10-28", due: "2026-11-09", why: "Election Day is a State holiday"),
        DueDateCase(law: "us-nj-opra", received: "2027-12-22", due: "2028-01-04", why: "Christmas observed December 24, New Year's Day observed December 31"),
        DueDateCase(law: "us-nj-opra", received: "2026-06-25", due: "2026-07-07", why: "Independence Day observed Friday, July 3"),
        // Federal FOIA: 20 working days.
        DueDateCase(law: "us-foia", received: "2026-11-19", due: "2026-12-18", why: "Thanksgiving is skipped; the Friday after is a working day"),
        DueDateCase(law: "us-foia", received: "2026-11-21", due: "2026-12-22", why: "Saturday: received Monday"),
        DueDateCase(law: "us-foia", received: "2026-11-22", due: "2026-12-22", why: "Sunday: received Monday"),
        DueDateCase(law: "us-foia", received: "2026-11-28", due: "2026-12-29", why: "Saturday: received Monday; Christmas Day skipped"),
        DueDateCase(law: "us-foia", received: "2026-12-01", due: "2026-12-30", why: "Christmas Day skipped"),
        DueDateCase(law: "us-foia", received: "2026-12-02", due: "2026-12-31", why: "Christmas Day skipped"),
        DueDateCase(law: "us-foia", received: "2025-12-01", due: "2026-01-02", why: "December 24 and 26, 2025 closed by executive order"),
        DueDateCase(law: "us-foia", received: "2026-11-05", due: "2026-12-07", why: "Veterans Day and Thanksgiving skipped"),
        DueDateCase(law: "us-foia", received: "2027-12-03", due: "2028-01-04", why: "Christmas observed December 24, New Year's Day observed December 31, 2027"),
        // UK Freedom of Information Act 2000: 20 working days.
        DueDateCase(law: "uk-foia", received: "2026-11-13", due: "2026-12-14", why: "real: the authority's own date; St Andrew's Day is not a working day"),
        DueDateCase(law: "uk-foia", received: "2026-11-16", due: "2026-12-15", why: "real: the authority's own date; St Andrew's Day is not a working day"),
        DueDateCase(law: "uk-foia", received: "2026-11-19", due: "2026-12-18", why: "St Andrew's Day skipped"),
        DueDateCase(law: "uk-foia", received: "2026-11-07", due: "2026-12-08", why: "Saturday: received Monday"),
        DueDateCase(law: "uk-foia", received: "2026-12-07", due: "2027-01-08", why: "Christmas, Boxing Day substitute, New Year's Day and Scotland's January 4 skipped"),
        DueDateCase(law: "uk-foia", received: "2026-03-20", due: "2026-04-21", why: "Good Friday and Easter Monday skipped"),
        // Other laws, to show the rules are the engine's and not one law's.
        DueDateCase(law: "us-ma-prl", received: "2026-12-01", due: "2026-12-15", why: "Massachusetts: 10 business days"),
        DueDateCase(law: "us-ma-prl", received: "2026-11-28", due: "2026-12-14", why: "Massachusetts: Saturday is received Monday"),
        DueDateCase(law: "us-il-foia", received: "2026-12-01", due: "2026-12-08", why: "Illinois: 5 business days"),
        DueDateCase(law: "us-il-foia", received: "2026-12-05", due: "2026-12-14", why: "Illinois: Saturday is received Monday"),
        DueDateCase(law: "us-la-prl", received: "2026-12-01", due: "2026-12-04", why: "Louisiana: 3 business days"),
        DueDateCase(law: "us-wy-pra", received: "2026-12-01", due: "2026-12-31", why: "Wyoming: 30 calendar days"),
    ]

    @Test("Statutory due dates", arguments: cases)
    func dueDate(_ item: DueDateCase) {
        let due = engine.statutoryDueDate(
            forSubmissionOn: day(item.received), lawID: item.law, closures: AgencyClosures(text: item.closedDays)
        )
        #expect(due == day(item.due), "\(item.testDescription); got \(due.map { "\($0)" } ?? "nil")")
    }

    @Test("The hour a request arrives doesn't change its day")
    func timeOfDayIgnored() {
        let noon = engine.statutoryDueDate(forSubmissionOn: date(2026, 11, 19, hour: 12, minute: 58), lawID: NewJerseyOPRA.lawID)
        let late = engine.statutoryDueDate(forSubmissionOn: date(2026, 11, 19, hour: 23, minute: 59), lawID: NewJerseyOPRA.lawID)
        #expect(noon == date(2026, 12, 2))
        #expect(late == date(2026, 12, 2))
    }

    @Test("A request under no statute has no due date")
    func otherLawHasNoDueDate() {
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 12, 2), lawID: LawRegistry.otherLawID) == nil)
        #expect(LawRegistry.standard().accepts(lawID: LawRegistry.otherLawID))
        #expect(LawRegistry.standard().accepts(lawID: UnitedKingdomFOIA.lawID))
        #expect(!LawRegistry.standard().accepts(lawID: "us-atlantis"))
    }

    @Test("Every law with a business-day period starts a weekend receipt on Monday")
    func everyLawDayZero() {
        // Saturday, March 6, 2027 and Monday, March 8, 2027: no holiday near either.
        for law in LawRegistry.standard().all {
            guard case .businessDays = law.responsePeriod else { continue }
            let saturday = engine.statutoryDueDate(forSubmissionOn: date(2027, 3, 6), lawID: law.id)
            let monday = engine.statutoryDueDate(forSubmissionOn: date(2027, 3, 8), lawID: law.id)
            #expect(saturday == monday, "\(law.id)")
        }
    }

    @Test("Every law's due date is a business day, and never before the day of receipt")
    func everyLawDueOnBusinessDay() {
        for law in LawRegistry.standard().all {
            let calculator = BusinessDayCalculator(calendar: calendar, holidayProvider: law.holidayProvider)
            for offset in stride(from: 0, to: 400, by: 3) {
                let received = calendar.date(byAdding: .day, value: offset, to: date(2026, 11, 1))!
                guard let due = engine.statutoryDueDate(forSubmissionOn: received, lawID: law.id) else { continue }
                #expect(calculator.isBusinessDay(due), "\(law.id) received \(received)")
                #expect(due >= calendar.startOfDay(for: received), "\(law.id) received \(received)")
            }
        }
    }
}

@Suite("An agency's own closed days")
@MainActor
struct AgencyClosureTests {
    let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)

    @Test("The text form: one day per line, a name optional")
    func parsing() {
        let closures = AgencyClosures(text: "2026-12-24 Christmas Eve\n2026-11-27: Day after Thanksgiving, 2026-12-24\n\n 2027-01-04 ")
        #expect(closures.days.map(\.isoDay) == ["2026-11-27", "2026-12-24", "2027-01-04"])
        #expect(closures.days.map(\.name) == ["Day after Thanksgiving", "Christmas Eve", ""])
        #expect(AgencyClosures(text: closures.text) == closures)
        #expect(AgencyClosures(text: "").isEmpty)
    }

    @Test("Lines that aren't real dates are reported, not guessed at")
    func unreadable() {
        #expect(AgencyClosures.unreadableLines(in: "2026-02-30\nnext Friday\n2026-12-24\n12/24/2026\n2026-12-24x") == ["2026-02-30", "next Friday", "12/24/2026", "2026-12-24x"])
        #expect(AgencyClosures(text: "2026-02-30\nnext Friday").isEmpty)
        #expect(AgencyClosures.unreadableLines(in: "2026-12-24 Christmas Eve").isEmpty)
    }

    @Test("A closed day is not a business day for that agency only")
    func closedDayIsSkipped() {
        let closed = AgencyClosures(text: "2026-12-07 Water main break")
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 12, 2), lawID: NewJerseyOPRA.lawID) == date(2026, 12, 11))
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 12, 2), lawID: NewJerseyOPRA.lawID, closures: closed) == date(2026, 12, 14))
        // And a request that arrives on the closed day is received the next day.
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 12, 7), lawID: NewJerseyOPRA.lawID, closures: closed) == date(2026, 12, 17))
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 12, 7), lawID: NewJerseyOPRA.lawID) == date(2026, 12, 16))
    }

    @Test("Closed days count for FOIA, UK and calendar-day laws too")
    func otherLaws() {
        let closed = AgencyClosures(text: "2026-12-18\n2026-12-31")
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 11, 19), lawID: FederalFOIA.lawID, closures: closed) == date(2026, 12, 21))
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 11, 19), lawID: UnitedKingdomFOIA.lawID, closures: closed) == date(2026, 12, 21))
        // Wyoming's 30 calendar days end December 31; closed that day and January 1.
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 12, 1), lawID: WyomingPRA.lawID, closures: closed) == date(2027, 1, 4))
    }

    @Test("A request takes its agency's closed days")
    func requestUsesAgencyClosures() {
        let agency = Agency(name: "Township of Example")
        agency.closedDays = "2026-12-07 Water main break"
        let request = RecordsRequest(title: "Minutes", agency: agency)
        request.submittedAt = date(2026, 12, 2)
        #expect(request.agencyClosures.days.map(\.isoDay) == ["2026-12-07"])
        #expect(engine.statutoryDueDate(for: request) == date(2026, 12, 14))
        request.agencyReceivedAt = date(2026, 12, 3)
        #expect(engine.statutoryDueDate(for: request) == date(2026, 12, 15))
        #expect(RecordsRequest(title: "No agency").agencyClosures.isEmpty)
    }

    @Test("Business days remaining and overdue leave the closed day out")
    func assessmentUsesClosures() {
        let closed = AgencyClosures(text: "2026-12-07")
        let pending = engine.assess(dueDate: date(2026, 12, 8), deadlineApplies: true, lawID: NewJerseyOPRA.lawID, closures: closed, asOf: date(2026, 12, 4, hour: 9))
        #expect(pending.phase == .pending(businessDaysRemaining: 1))
        let overdue = engine.assess(dueDate: date(2026, 12, 4), deadlineApplies: true, lawID: NewJerseyOPRA.lawID, closures: closed, asOf: date(2026, 12, 8, hour: 9))
        #expect(overdue.phase == .overdue(businessDaysOverdue: 1))
    }
}

@Suite("Which date is the due date")
@MainActor
struct DueDatePrecedenceTests {
    private func request(statutory: Date?, extended: Date? = nil, stated: Date? = nil, override: Date? = nil) -> RecordsRequest {
        let request = RecordsRequest(title: "Minutes")
        request.lawID = NewJerseyOPRA.lawID
        request.statusKey = BuiltInStatus.acknowledged.rawValue
        request.submittedAt = date(2026, 11, 19)
        request.statutoryDueAt = statutory
        request.extendedDueAt = extended
        request.agencyStatedDueAt = stated
        request.overrideDueAt = override
        return request
    }

    @Test("The statutory date, when nothing else is recorded")
    func statutory() {
        let r = request(statutory: date(2026, 12, 2))
        #expect(r.effectiveDueDate == date(2026, 12, 2))
        #expect(r.dueDateBasis == .statutory)
        #expect(request(statutory: nil).effectiveDueDate == nil)
        #expect(request(statutory: nil).dueDateBasis == nil)
    }

    @Test("A later date the agency gave is the due date; an earlier one never shortens it")
    func agencyStated() {
        let later = request(statutory: date(2026, 12, 2), stated: date(2026, 12, 3))
        #expect(later.effectiveDueDate == date(2026, 12, 3))
        #expect(later.dueDateBasis == .agencyStated)
        let earlier = request(statutory: date(2026, 12, 2), stated: date(2026, 11, 30))
        #expect(earlier.effectiveDueDate == date(2026, 12, 2))
        #expect(earlier.dueDateBasis == .statutory)
        let same = request(statutory: date(2026, 12, 2), stated: date(2026, 12, 2))
        #expect(same.dueDateBasis == .statutory)
        // Under no statute, the agency's date is the only one.
        let onlyStated = request(statutory: nil, stated: date(2026, 12, 15))
        #expect(onlyStated.effectiveDueDate == date(2026, 12, 15))
        #expect(onlyStated.dueDateBasis == .agencyStated)
    }

    @Test("An extension replaces the statutory date; a still later agency date wins over it")
    func extended() {
        let r = request(statutory: date(2026, 12, 2), extended: date(2026, 12, 15), stated: date(2026, 12, 3))
        #expect(r.effectiveDueDate == date(2026, 12, 15))
        #expect(r.dueDateBasis == .extension)
        let later = request(statutory: date(2026, 12, 2), extended: date(2026, 12, 10), stated: date(2026, 12, 18))
        #expect(later.effectiveDueDate == date(2026, 12, 18))
        #expect(later.dueDateBasis == .agencyStated)
    }

    @Test("A date set by hand wins over everything")
    func manualOverride() {
        let r = request(statutory: date(2026, 12, 2), extended: date(2026, 12, 15), stated: date(2026, 12, 18), override: date(2026, 12, 8))
        #expect(r.effectiveDueDate == date(2026, 12, 8))
        #expect(r.dueDateBasis == .manualOverride)
    }
}

@Suite("Due by the end of the day")
@MainActor
struct EndOfDayTests {
    let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)
    let catalog = StatusCatalog()

    /// The regression request: statutory date as the engine now counts
    /// it, and the township's own date one day later.
    private func regression() -> RecordsRequest {
        let request = RecordsRequest(title: "Former airport records")
        request.lawID = NewJerseyOPRA.lawID
        request.statusKey = BuiltInStatus.acknowledged.rawValue
        request.submittedAt = date(2026, 11, 19, hour: 10, minute: 53)
        request.statutoryDueAt = engine.statutoryDueDate(for: request)
        request.agencyStatedDueAt = date(2026, 12, 3)
        return request
    }

    @Test("The regression request is due December 3 and not overdue at any hour of that day")
    func notOverdueOnTheDueDate() {
        let r = regression()
        #expect(r.statutoryDueAt == date(2026, 12, 2))
        #expect(r.effectiveDueDate == date(2026, 12, 3))
        #expect(engine.assessment(for: r, statusCatalog: catalog, asOf: date(2026, 12, 1, hour: 12)).phase == .pending(businessDaysRemaining: 2))
        #expect(engine.assessment(for: r, statusCatalog: catalog, asOf: date(2026, 12, 2, hour: 12)).phase == .pending(businessDaysRemaining: 1))
        for (hour, minute) in [(0, 0), (9, 16), (17, 0), (23, 59)] {
            let now = date(2026, 12, 3, hour: hour, minute: minute)
            #expect(engine.assessment(for: r, statusCatalog: catalog, asOf: now).phase == .dueToday)
            #expect(!engine.isPastDue(r, statusCatalog: catalog, asOf: now))
            #expect(!engine.isFollowUpDue(for: r, statusCatalog: catalog, asOf: now))
        }
    }

    @Test("It is overdue, and may be chased, from the next business day")
    func overdueTheNextDay() {
        let r = regression()
        #expect(engine.earliestChaseDate(for: r) == date(2026, 12, 4))
        #expect(engine.followUpDate(for: r, statusCatalog: catalog) == date(2026, 12, 4))
        let next = date(2026, 12, 4, hour: 0, minute: 1)
        #expect(engine.assessment(for: r, statusCatalog: catalog, asOf: next).phase == .overdue(businessDaysOverdue: 1))
        #expect(engine.isPastDue(r, statusCatalog: catalog, asOf: next))
        #expect(engine.isFollowUpDue(for: r, statusCatalog: catalog, asOf: next))
    }

    @Test("A due date on a Friday is chased on Monday, or later when Monday is a holiday")
    func chaseSkipsWeekendsAndHolidays() {
        let r = RecordsRequest(title: "Minutes")
        r.lawID = NewJerseyOPRA.lawID
        r.statusKey = BuiltInStatus.submitted.rawValue
        r.submittedAt = date(2026, 11, 23)
        r.statutoryDueAt = date(2026, 12, 4)
        #expect(engine.earliestChaseDate(for: r) == date(2026, 12, 7))
        // Due Wednesday, November 25: Thursday and Friday are closed.
        r.statutoryDueAt = date(2026, 11, 25)
        #expect(engine.earliestChaseDate(for: r) == date(2026, 11, 30))
        // Over the weekend after a Friday due date it is past due by no business days.
        r.statutoryDueAt = date(2026, 12, 4)
        #expect(engine.assessment(for: r, statusCatalog: catalog, asOf: date(2026, 12, 5, hour: 12)).phase == .overdue(businessDaysOverdue: 0))
    }

    @Test("The agency's own closed day pushes the chase out too")
    func chaseSkipsAgencyClosure() {
        let agency = Agency(name: "Township of Example")
        agency.closedDays = "2026-12-04"
        let r = RecordsRequest(title: "Minutes", agency: agency)
        r.lawID = NewJerseyOPRA.lawID
        r.statusKey = BuiltInStatus.submitted.rawValue
        r.submittedAt = date(2026, 11, 23)
        r.statutoryDueAt = date(2026, 12, 3)
        #expect(engine.earliestChaseDate(for: r) == date(2026, 12, 7))
    }

    @Test("A request with no due date has no chase date from the deadline")
    func noDueDate() {
        let r = RecordsRequest(title: "Parish registers")
        r.lawID = LawRegistry.otherLawID
        r.statusKey = BuiltInStatus.submitted.rawValue
        r.submittedAt = date(2026, 11, 10)
        #expect(engine.earliestChaseDate(for: r) == nil)
        #expect(engine.assessment(for: r, statusCatalog: catalog, asOf: date(2027, 3, 1)).phase == .inactive)
        // An enquiry is followed up twenty weekdays after the last contact.
        #expect(engine.followUpDate(for: r, statusCatalog: catalog) == date(2026, 12, 8))
    }
}

@Suite("Existing libraries are recounted once")
@MainActor
struct DeadlineRecountFixupTests {
    private func request(_ title: String, filed: Date, due: Date?, status: BuiltInStatus = .acknowledged, law: String = NewJerseyOPRA.lawID, in context: ModelContext) -> RecordsRequest {
        let request = RecordsRequest(title: title)
        request.lawID = law
        request.statusKey = status.rawValue
        request.submittedAt = filed
        request.statutoryDueAt = due
        context.insert(request)
        return request
    }

    @Test("An open request's stale due date moves later; nothing else changes, and it happens once")
    func recount() throws {
        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        let defaults = UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)")!
        let local = Calendar.current
        func on(_ year: Int, _ month: Int, _ day: Int) -> Date {
            local.date(from: DateComponents(year: year, month: month, day: day))!
        }

        // Counted by an earlier version: November 27 as a business day,
        // and a Saturday as day zero.
        let stale = request("Stale, open", filed: on(2026, 11, 19), due: on(2026, 12, 1), in: context)
        let saturday = request("Sent on a Saturday", filed: on(2026, 11, 21), due: on(2026, 12, 21), status: .submitted, law: FederalFOIA.lawID, in: context)
        // Already later than the count (the agency's own date, imported): kept.
        let later = request("Imported with a later date", filed: on(2026, 11, 19), due: on(2026, 12, 15), in: context)
        // Resolved: its history was measured against the date it had.
        let done = request("Completed", filed: on(2026, 11, 19), due: on(2026, 12, 1), status: .completed, in: context)
        done.completedAt = on(2026, 11, 30)
        // No stored date, and a law with no clock: left alone.
        let none = request("No date stored", filed: on(2026, 11, 19), due: nil, in: context)
        let other = request("Archive enquiry", filed: on(2026, 11, 19), due: nil, status: .submitted, law: LawRegistry.otherLawID, in: context)
        let draft = RecordsRequest(title: "Draft")
        context.insert(draft)
        // An agency's own closed day counts in the recount.
        let agency = Agency(name: "Township of Example")
        agency.closedDays = "2026-12-01"
        context.insert(agency)
        let closed = request("Agency closed a day", filed: on(2026, 11, 19), due: on(2026, 12, 1), in: context)
        closed.agency = agency
        try context.save()
        let rows = try context.fetchCount(FetchDescriptor<RecordsRequest>())
        let events = try context.fetchCount(FetchDescriptor<TimelineEvent>())

        SeedService.seedIfNeeded(context: context, defaults: defaults)

        #expect(stale.statutoryDueAt == on(2026, 12, 2))
        #expect(saturday.statutoryDueAt == on(2026, 12, 22))
        #expect(later.statutoryDueAt == on(2026, 12, 15))
        #expect(done.statutoryDueAt == on(2026, 12, 1))
        #expect(none.statutoryDueAt == nil)
        #expect(other.statutoryDueAt == nil)
        #expect(draft.statutoryDueAt == nil)
        #expect(closed.statutoryDueAt == on(2026, 12, 3))
        #expect(try context.fetchCount(FetchDescriptor<RecordsRequest>()) == rows)
        #expect(try context.fetchCount(FetchDescriptor<TimelineEvent>()) == events)

        // Once only: a date changed by hand afterwards is not touched again.
        stale.statutoryDueAt = on(2026, 11, 30)
        SeedService.seedIfNeeded(context: context, defaults: defaults)
        #expect(stale.statutoryDueAt == on(2026, 11, 30))
    }
}
