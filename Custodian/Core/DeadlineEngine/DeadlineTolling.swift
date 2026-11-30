//
//  DeadlineTolling.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Stopping and restarting a statutory clock. FOIA lets an agency toll
//  its twenty working days once to ask the requester for information,
//  and as often as needed to clarify fees; the clock restarts when the
//  agency receives the requester's answer (5 U.S.C. § 552(a)(6)(A)(ii)).
//  Pure date arithmetic over a BusinessDayCalculator, like FollowUpPolicy.
//

import Foundation

nonisolated enum DeadlineTolling {
    /// Why the agency stopped the clock. Stable raw values: they appear in
    /// timeline text and assistant output, never in the store.
    enum Reason: String, CaseIterable, Sendable, Identifiable {
        /// § 552(a)(6)(A)(ii)(I): one request for information.
        case informationRequest = "information-request"
        /// § 552(a)(6)(A)(ii)(II): clarifying fee assessment, as needed.
        case feeClarification = "fee-clarification"

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .informationRequest: "Request for information"
            case .feeClarification: "Fee clarification"
            }
        }

        var citation: String {
            switch self {
            case .informationRequest: "5 U.S.C. § 552(a)(6)(A)(ii)(I)"
            case .feeClarification: "5 U.S.C. § 552(a)(6)(A)(ii)(II)"
            }
        }
    }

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
