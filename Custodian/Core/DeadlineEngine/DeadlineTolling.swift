//
//  DeadlineTolling.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Stopping and restarting a statutory clock. Laws that allow it publish
//  `TollingRule`s (FOIA: one request for information, and fee
//  clarification as needed, 5 U.S.C. § 552(a)(6)(A)(ii)); the clock
//  restarts when the agency receives the requester's answer. Pure date
//  arithmetic over a BusinessDayCalculator, like FollowUpPolicy.
//

import Foundation

nonisolated enum DeadlineTolling {
    /// The due date once a clock that was stopped on `tolledOn` restarts
    /// on `resumedOn`. The business days still left when the clock
    /// stopped (those strictly after `tolledOn`, through `dueDate`) run
    /// again from `resumedOn`, which is day zero like a submission day.
    ///
    /// Returns `dueDate` unchanged when tolling can't apply: the clock
    /// had already run out when the agency asked, or the requester
    /// answered on or before the day the clock stopped.
    static func resumedDueDate(
        dueDate: Date,
        tolledOn: Date,
        resumedOn: Date,
        calculator: BusinessDayCalculator
    ) -> Date {
        let calendar = calculator.calendar
        let due = calendar.startOfDay(for: dueDate)
        let stop = calendar.startOfDay(for: tolledOn)
        let restart = calendar.startOfDay(for: resumedOn)
        guard stop < due, restart > stop else { return due }

        let remaining = calculator.businessDays(from: stop, to: due)
        return calculator.addingBusinessDays(max(remaining, 0), to: restart)
    }

    /// Business days the clock was stopped: those strictly after
    /// `tolledOn`, through `resumedOn`. Zero when the dates are reversed.
    static func tolledBusinessDays(
        tolledOn: Date,
        resumedOn: Date,
        calculator: BusinessDayCalculator
    ) -> Int {
        max(calculator.businessDays(from: tolledOn, to: resumedOn), 0)
    }
}

extension DeadlineEngine {
    /// The response due date after the agency stopped the clock on
    /// `tolledOn` and restarted it on `resumedOn`, counted on the law's
    /// holiday calendar.
    func tolledDueDate(dueDate: Date, tolledOn: Date, resumedOn: Date, lawID: String) -> Date {
        DeadlineTolling.resumedDueDate(
            dueDate: dueDate,
            tolledOn: tolledOn,
            resumedOn: resumedOn,
            calculator: calculator(lawID: lawID)
        )
    }

    /// Business days the clock was stopped, on the law's calendar.
    func tolledBusinessDays(tolledOn: Date, resumedOn: Date, lawID: String) -> Int {
        DeadlineTolling.tolledBusinessDays(
            tolledOn: tolledOn,
            resumedOn: resumedOn,
            calculator: calculator(lawID: lawID)
        )
    }

    private func calculator(lawID: String) -> BusinessDayCalculator {
        let provider = lawRegistry.law(id: lawID)?.holidayProvider ?? NewJerseyHolidayProvider()
        return BusinessDayCalculator(calendar: calendar, holidayProvider: provider)
    }
}
