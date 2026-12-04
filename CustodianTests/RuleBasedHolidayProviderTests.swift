//
//  RuleBasedHolidayProviderTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The table-driven holiday calendar every state calendar is built on, and
//  laws with no fixed response deadline. The strongest check: the federal
//  and New Jersey calendars, rewritten as rule tables, produce exactly the
//  hand-written providers' dates for a span of years.
//

import Foundation
import Testing
@testable import Custodian

private let calendar = Calendar(identifier: .gregorian)

private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

private func dates(_ provider: some HolidayProvider, _ year: Int) -> [Date] {
    provider.holidays(observedIn: year, calendar: calendar).map(\.date)
}

private let federalRules: [HolidayRule] = [
    HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
    HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
    HolidayRule("Washington's Birthday", .nthWeekday(3, weekday: 2, month: 2)),
    HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
    HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2021)),
    HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
    HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
    HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
    HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
    HolidayRule("Thanksgiving Day", .thanksgiving),
    HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
    // Executive Order 14371 closed executive departments and agencies.
    HolidayRule("Executive-order closure", .explicit([HolidayExplicitDate(year: 2025, month: 12, day: 24)]), observance: .none),
    HolidayRule("Executive-order closure", .explicit([HolidayExplicitDate(year: 2025, month: 12, day: 26)]), observance: .none),
]

private let newJerseyRules: [HolidayRule] = [
    HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
    HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
    HolidayRule("Presidents Day", .nthWeekday(3, weekday: 2, month: 2)),
    HolidayRule("Good Friday", .goodFriday),
    HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
    HolidayRule("Juneteenth", .nthWeekday(3, weekday: 6, month: 6), years: .from(2021)),
    HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
    HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
    HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
    HolidayRule("Election Day", .generalElectionDay),
    HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
    HolidayRule("Thanksgiving Day", .thanksgiving),
    // County and municipal offices close; counted for every agency.
    HolidayRule("Day after Thanksgiving", .dayAfterThanksgiving, observance: .none),
    HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
]

@Suite("Rule-based holiday calendar")
struct RuleBasedHolidayProviderTests {

    @Test("The federal calendar as rules matches FederalHolidayProvider, 2015–2035")
    func matchesFederalProvider() {
        let rules = RuleBasedHolidayProvider(regionName: "test-federal-rules", rules: federalRules)
        for year in 2015...2035 {
            #expect(dates(rules, year) == dates(FederalHolidayProvider(), year), "year \(year)")
        }
    }

    @Test("The New Jersey calendar as rules matches NewJerseyHolidayProvider, 2015–2035")
    func matchesNewJerseyProvider() {
        let rules = RuleBasedHolidayProvider(regionName: "test-nj-rules", rules: newJerseyRules)
        for year in 2015...2035 {
            #expect(dates(rules, year) == dates(NewJerseyHolidayProvider(), year), "year \(year)")
        }
    }

    @Test("Nearest-weekday observance: Saturday → Friday, crossing the year boundary")
    func nearestWeekday() {
        let provider = RuleBasedHolidayProvider(regionName: "test-nearest", rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        ])
        // January 1, 2022 was a Saturday: observed Friday, December 31, 2021
        // (2021's own New Year's Day was a Friday).
        #expect(dates(provider, 2021) == [date(2021, 1, 1), date(2021, 12, 31)])
        #expect(dates(provider, 2022).isEmpty)
        // January 1, 2023 was a Sunday: observed Monday, January 2.
        #expect(dates(provider, 2023) == [date(2023, 1, 2)])
    }

    @Test("Sunday-to-Monday observance leaves a Saturday holiday on Saturday")
    func sundayToMonday() {
        let provider = RuleBasedHolidayProvider(regionName: "test-sunday-only", rules: [
            HolidayRule("Independence Day", .fixed(month: 7, day: 4), observance: .sundayToMonday),
        ])
        #expect(dates(provider, 2026) == [date(2026, 7, 4)])   // Saturday: not moved
        #expect(dates(provider, 2027) == [date(2027, 7, 5)])   // Sunday → Monday
        #expect(dates(provider, 2025) == [date(2025, 7, 4)])   // Friday
    }

    @Test("Following-Monday observance moves both weekend days to Monday")
    func followingMonday() {
        let provider = RuleBasedHolidayProvider(regionName: "test-following-monday", rules: [
            HolidayRule("Independence Day", .fixed(month: 7, day: 4), observance: .followingMonday),
        ])
        #expect(dates(provider, 2026) == [date(2026, 7, 6)])   // Saturday → Monday
        #expect(dates(provider, 2027) == [date(2027, 7, 5)])   // Sunday → Monday
    }

    @Test("No observance leaves weekend holidays on the weekend")
    func noObservance() {
        let provider = RuleBasedHolidayProvider(regionName: "test-no-shift", rules: [
            HolidayRule("Independence Day", .fixed(month: 7, day: 4), observance: .none),
        ])
        #expect(dates(provider, 2026) == [date(2026, 7, 4)])
        #expect(dates(provider, 2027) == [date(2027, 7, 4)])
    }

    @Test("Year ranges: from, through and between")
    func yearRanges() {
        let provider = RuleBasedHolidayProvider(regionName: "test-ranges", rules: [
            HolidayRule("New", .fixed(month: 3, day: 3), years: .from(2024)),
            HolidayRule("Old", .fixed(month: 4, day: 4), years: .through(2019)),
            HolidayRule("Window", .fixed(month: 5, day: 5), years: .between(2020, 2021)),
        ])
        #expect(dates(provider, 2023).isEmpty)
        #expect(dates(provider, 2024) == [date(2024, 3, 4)])   // March 3, 2024 is a Sunday
        #expect(dates(provider, 2019) == [date(2019, 4, 4)])
        #expect(dates(provider, 2020) == [date(2020, 5, 5)])
        #expect(dates(provider, 2021) == [date(2021, 5, 5)])
        #expect(dates(provider, 2022).isEmpty)
    }

    @Test("Even-year election day and an every-four-years holiday")
    func cycles() {
        let provider = RuleBasedHolidayProvider(regionName: "test-cycles", rules: [
            HolidayRule("Election Day", .generalElectionDay, years: .evenYears),
            HolidayRule("Inauguration Day", .fixed(month: 1, day: 20),
                        observance: .sundayToMonday, years: .every(4, from: 2025)),
        ])
        #expect(dates(provider, 2026) == [date(2026, 11, 3)])
        #expect(dates(provider, 2027).isEmpty)
        #expect(dates(provider, 2028) == [date(2028, 11, 7)])
        #expect(dates(provider, 2025) == [date(2025, 1, 20)])
        // January 20, 2029 is a Saturday; Sunday-to-Monday leaves it there.
        #expect(dates(provider, 2029) == [date(2029, 1, 20)])
        #expect(dates(provider, 2024) == [date(2024, 11, 5)])   // election only; 2024 is before the cycle anchor
    }

    @Test("Easter offsets, offsets from other rules and the day after Thanksgiving")
    func offsets() {
        let provider = RuleBasedHolidayProvider(regionName: "test-offsets", rules: [
            HolidayRule("Good Friday", .goodFriday),
            HolidayRule("Mardi Gras", .easterOffset(days: -47)),
            HolidayRule("Day after Thanksgiving", .dayAfterThanksgiving),
        ])
        // Easter 2026 is April 5.
        #expect(dates(provider, 2026) == [date(2026, 2, 17), date(2026, 4, 3), date(2026, 11, 27)])
    }

    @Test("Weekday-conditional holiday only appears on the listed weekdays")
    func weekdayCondition() {
        let provider = RuleBasedHolidayProvider(regionName: "test-weekday-only", rules: [
            HolidayRule("Christmas Eve", .fixed(month: 12, day: 24), observance: .none,
                        onlyOnWeekdays: [2, 3, 4, 5, 6]),
        ])
        #expect(dates(provider, 2026) == [date(2026, 12, 24)])   // Thursday
        #expect(dates(provider, 2022).isEmpty)                    // Saturday
    }

    @Test("Explicit per-year dates")
    func explicitDates() {
        let provider = RuleBasedHolidayProvider(regionName: "test-explicit", rules: [
            HolidayRule("Proclaimed day", .explicit([
                HolidayExplicitDate(year: 2026, month: 12, day: 28),
                HolidayExplicitDate(year: 2027, month: 4, day: 26),
            ])),
        ])
        #expect(dates(provider, 2026) == [date(2026, 12, 28)])
        #expect(dates(provider, 2027) == [date(2027, 4, 26)])
        #expect(dates(provider, 2028).isEmpty)
    }

    @Test("Business-day arithmetic skips rule-based holidays")
    func businessDays() {
        let provider = RuleBasedHolidayProvider(regionName: "test-arith", rules: [
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Day after Thanksgiving", .dayAfterThanksgiving),
        ])
        let calculator = BusinessDayCalculator(calendar: calendar, holidayProvider: provider)
        // Wednesday, Nov 25, 2026 + 1 business day skips Thu, Fri and the weekend.
        #expect(calculator.addingBusinessDays(1, to: date(2026, 11, 25)) == date(2026, 11, 30))
    }
}

// MARK: - No fixed deadline

nonisolated private struct NoDeadlineLaw: PublicRecordsLaw {
    var id: String { "test-no-deadline" }
    var displayName: String { "Test Reasonable-Time Act" }
    var citation: String { "Test § 1" }
    var jurisdiction: Jurisdiction { Jurisdiction(code: "US-TT", name: "Test", level: .state) }
    var terminology: LawTerminology {
        LawTerminology(statuteShortName: "TRA", requestNoun: "TRA Request", custodianTitle: "Custodian",
                       denialTerm: "Denial", appealVenues: [])
    }
    var responsePeriod: ResponsePeriod { .noFixedDeadline }
    var holidayProvider: any HolidayProvider { FederalHolidayProvider() }
    var submissionMethods: [SubmissionMethod] { [.email] }
    var forms: [FormDescriptor] { [] }
    var appealOptions: [AppealVenue] { [] }
    var appealGuidance: String { "" }
    var practiceNotes: [String] { [] }
    func validate(_ draft: RequestDraft) -> [ValidationIssue] { [] }
}

@Suite("Laws with no fixed deadline")
@MainActor
struct NoFixedDeadlineTests {
    let engine = DeadlineEngine(
        lawRegistry: LawRegistry(laws: [NoDeadlineLaw(), FederalFOIA()]),
        calendar: calendar
    )

    @Test("No due date is computed, so nothing counts down or goes overdue")
    func noDueDate() {
        #expect(NoDeadlineLaw().responseDueDate(forSubmissionOn: date(2026, 3, 2), calendar: calendar) == nil)
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 3, 2), lawID: "test-no-deadline") == nil)
        let assessment = engine.assess(
            dueDate: engine.statutoryDueDate(forSubmissionOn: date(2026, 3, 2), lawID: "test-no-deadline"),
            deadlineApplies: true,
            lawID: "test-no-deadline",
            asOf: date(2026, 12, 1)
        )
        #expect(assessment == .inactive)
    }

    @Test("A fixed-deadline law is unaffected")
    func fixedLawUnaffected() {
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 3, 2), lawID: FederalFOIA.lawID) != nil)
    }

    @Test("An appeal venue with no fixed window has no filing deadline")
    func appealWindow() {
        #expect(engine.appealFilingDeadline(deniedOn: date(2026, 3, 2), window: .noFixedDeadline,
                                            lawID: "test-no-deadline") == nil)
    }

    @Test("Display text")
    func displayText() {
        #expect(ResponsePeriod.noFixedDeadline.displayText == "No fixed deadline")
    }
}
