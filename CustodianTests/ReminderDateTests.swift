//
//  ReminderDateTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Deadline notifications must agree with the badges: a "due in 2 days"
//  alert fires on the day the badge reads "2 days left", which is counted
//  in business days and never lands on a weekend or holiday.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Deadline reminder dates")
@MainActor
struct ReminderDateTests {
    private let calendar = Calendar(identifier: .gregorian)

    private func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day)))
    }

    private var engine: DeadlineEngine {
        DeadlineEngine(lawRegistry: .standard(), calendar: calendar)
    }

    @Test("A Monday deadline warns on Thursday, not Saturday", arguments: [1, 2, 3, 5])
    func dueSoonSkipsWeekend(leadDays: Int) throws {
        let due = try date(2026, 12, 7) // Monday
        let reminder = try #require(engine.dueSoonReminderDate(for: due, leadDays: leadDays, lawID: NewJerseyOPRA.lawID))
        let badge = engine.assess(dueDate: due, deadlineApplies: true, lawID: NewJerseyOPRA.lawID, asOf: reminder)
        #expect(badge.phase == .pending(businessDaysRemaining: leadDays))
        #expect(BusinessDayCalculator(calendar: calendar, holidayProvider: NewJerseyHolidayProvider()).isBusinessDay(reminder))
    }

    @Test("Christmas is skipped when counting back")
    func dueSoonSkipsHoliday() throws {
        let due = try date(2026, 12, 28) // Monday after Christmas (Friday)
        let reminder = try #require(engine.dueSoonReminderDate(for: due, leadDays: 2, lawID: NewJerseyOPRA.lawID))
        #expect(reminder == (try date(2026, 12, 23)))
    }

    @Test("Overdue alert fires the first day the deadline has passed")
    func overdueIsDayAfter() throws {
        let due = try date(2026, 12, 4) // Friday
        let reminder = engine.overdueReminderDate(for: due)
        #expect(reminder == (try date(2026, 12, 5)))
        let badge = engine.assess(dueDate: due, deadlineApplies: true, lawID: NewJerseyOPRA.lawID, asOf: reminder)
        #expect(badge.isOverdue)
    }
}
