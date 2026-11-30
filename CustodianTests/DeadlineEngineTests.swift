//
//  DeadlineEngineTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Business-day arithmetic, the New Jersey holiday calendar, and deadline
//  assessments. Dates are fixed so results never drift with the clock.
//

import Foundation
import Testing
@testable import Custodian

private let calendar = Calendar(identifier: .gregorian)

private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

// MARK: - New Jersey holidays

@Suite("New Jersey holiday calendar")
struct NewJerseyHolidayTests {
    let provider = NewJerseyHolidayProvider()

    private func holidayDates(_ year: Int) -> Set<Date> {
        Set(provider.holidays(observedIn: year, calendar: calendar).map(\.date))
    }

    @Test("Fixed holidays present in 2026")
    func fixedHolidays2026() {
        let dates = holidayDates(2026)
        #expect(dates.contains(date(2026, 1, 1)))    // New Year's Day (Thursday)
        #expect(!dates.contains(date(2026, 2, 12)))  // Lincoln's Birthday: offices open (36:1-1(d))
        #expect(dates.contains(date(2026, 12, 25)))  // Christmas (Friday)
        #expect(dates.contains(date(2026, 11, 11)))  // Veterans Day (Wednesday)
    }

    @Test("Independence Day 2026 falls on Saturday and is observed Friday July 3")
    func julyFourthObservation() {
        let dates = holidayDates(2026)
        #expect(dates.contains(date(2026, 7, 3)))
        #expect(!dates.contains(date(2026, 7, 4)))
    }

    @Test("New Year's Day 2022 (Saturday) is observed on December 31, 2021")
    func newYearCrossesYearBoundary() {
        let dates2021 = holidayDates(2021)
        #expect(dates2021.contains(date(2021, 12, 31)))
    }

    @Test("Floating holidays land correctly in 2026")
    func floatingHolidays2026() {
        let dates = holidayDates(2026)
        #expect(dates.contains(date(2026, 1, 19)))   // MLK: third Monday of January
        #expect(dates.contains(date(2026, 5, 25)))   // Memorial Day: last Monday of May
        #expect(dates.contains(date(2026, 9, 7)))    // Labor Day: first Monday of September
        #expect(dates.contains(date(2026, 11, 3)))   // Election Day: Tuesday after first Monday
        #expect(dates.contains(date(2026, 11, 26)))  // Thanksgiving: fourth Thursday
    }

    @Test("Good Friday 2026 is April 3 (Easter April 5)")
    func goodFriday() {
        #expect(holidayDates(2026).contains(date(2026, 4, 3)))
    }

    @Test("New Jersey observes Juneteenth on the third Friday of June")
    func juneteenthThirdFriday() {
        // 2025: third Friday is June 20 (the federal holiday is June 19).
        let dates = holidayDates(2025)
        #expect(dates.contains(date(2025, 6, 20)))
        #expect(!dates.contains(date(2025, 6, 19)))
    }
}

// MARK: - Business-day arithmetic

@Suite("Business day calculator")
struct BusinessDayCalculatorTests {
    let calculator = BusinessDayCalculator(
        calendar: calendar,
        holidayProvider: NewJerseyHolidayProvider()
    )

    @Test("One business day after a Friday is Monday")
    func skipsWeekend() {
        // Friday, June 5, 2026 → Monday, June 8, 2026
        #expect(calculator.addingBusinessDays(1, to: date(2026, 6, 5)) == date(2026, 6, 8))
    }

    @Test("Counting skips an observed holiday")
    func skipsHoliday() {
        // Thursday, July 2, 2026 + 1 business day: Friday July 3 is the
        // observed Independence Day, so the answer is Monday July 6.
        #expect(calculator.addingBusinessDays(1, to: date(2026, 7, 2)) == date(2026, 7, 6))
    }

    @Test("The start date itself is never counted")
    func startDateIsDayZero() {
        // Monday + 1 = Tuesday, even though Monday is a business day.
        #expect(calculator.addingBusinessDays(1, to: date(2026, 6, 1)) == date(2026, 6, 2))
    }

    @Test("Signed distance in business days")
    func signedDistance() {
        #expect(calculator.businessDays(from: date(2026, 6, 1), to: date(2026, 6, 8)) == 5)
        #expect(calculator.businessDays(from: date(2026, 6, 8), to: date(2026, 6, 1)) == -5)
        #expect(calculator.businessDays(from: date(2026, 6, 1), to: date(2026, 6, 1)) == 0)
    }

    @Test("Weekend days and holidays are not business days")
    func classification() {
        #expect(!calculator.isBusinessDay(date(2026, 6, 6)))  // Saturday
        #expect(!calculator.isBusinessDay(date(2026, 7, 3)))  // observed July 4th
        #expect(calculator.isBusinessDay(date(2026, 6, 3)))   // Wednesday
    }

    @Test("Lincoln's Birthday is a State business day; Presidents Day isn't")
    func lincolnsBirthdayCounts() {
        // N.J.S.A. 36:1-1(d): State offices open on February 12. Monday
        // Feb 9, 2026 + 7 business days skips only Mon Feb 16 (Presidents
        // Day) → Thursday Feb 19.
        #expect(calculator.addingBusinessDays(7, to: date(2026, 2, 9)) == date(2026, 2, 19))
    }

    @Test("Weekends stay Saturday/Sunday regardless of the region's locale")
    func weekendIsLocaleIndependent() {
        // A region whose conventional weekend is Friday/Saturday must not
        // move statutory business days.
        var regional = Calendar(identifier: .gregorian)
        regional.locale = Locale(identifier: "ar_SA")
        let calculator = BusinessDayCalculator(
            calendar: regional,
            holidayProvider: NewJerseyHolidayProvider()
        )
        #expect(calculator.isBusinessDay(date(2026, 6, 5)))   // Friday
        #expect(!calculator.isBusinessDay(date(2026, 6, 7)))  // Sunday
    }
}

// MARK: - Deadline engine

@Suite("Deadline engine")
@MainActor
struct DeadlineEngineTests {
    let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)

    @Test("OPRA statutory due date: seven business days, day of receipt is day zero")
    func opraSevenBusinessDays() {
        // Submitted Monday, June 1, 2026 → due Wednesday, June 10, 2026.
        let due = engine.statutoryDueDate(forSubmissionOn: date(2026, 6, 1), lawID: NewJerseyOPRA.lawID)
        #expect(due == date(2026, 6, 10))
    }

    @Test("Unknown law identifiers produce no due date")
    func unknownLaw() {
        #expect(engine.statutoryDueDate(forSubmissionOn: .now, lawID: "us-zz-unknown") == nil)
    }

    @Test("Assessment phases: pending, due today, overdue, inactive")
    func assessmentPhases() {
        let today = date(2026, 6, 10)

        let pending = engine.assess(
            dueDate: date(2026, 6, 12), deadlineApplies: true,
            lawID: NewJerseyOPRA.lawID, asOf: today
        )
        #expect(pending.phase == .pending(businessDaysRemaining: 2))
        #expect(pending.urgency == .approaching)

        let dueToday = engine.assess(
            dueDate: today, deadlineApplies: true,
            lawID: NewJerseyOPRA.lawID, asOf: today
        )
        #expect(dueToday.phase == .dueToday)

        let overdue = engine.assess(
            dueDate: date(2026, 6, 5), deadlineApplies: true,
            lawID: NewJerseyOPRA.lawID, asOf: today
        )
        #expect(overdue.phase == .overdue(businessDaysOverdue: 3))
        #expect(overdue.isOverdue)

        let inactive = engine.assess(
            dueDate: date(2026, 6, 5), deadlineApplies: false,
            lawID: NewJerseyOPRA.lawID, asOf: today
        )
        #expect(inactive.phase == .inactive)
        #expect(inactive.countdownText == nil)
    }

    @Test("The weekend after a Friday deadline is past due, not '1 day over'")
    func weekendAfterDeadline() {
        // Due Friday June 12, 2026; assessed Saturday June 13. No business
        // day has elapsed yet.
        let assessment = engine.assess(
            dueDate: date(2026, 6, 12), deadlineApplies: true,
            lawID: NewJerseyOPRA.lawID, asOf: date(2026, 6, 13)
        )
        #expect(assessment.phase == .overdue(businessDaysOverdue: 0))
        #expect(assessment.isOverdue)
        #expect(assessment.countdownText == "Past due")
    }
}
