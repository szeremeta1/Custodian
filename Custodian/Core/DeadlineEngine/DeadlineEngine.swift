//
//  DeadlineEngine.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Turns raw dates into deadline assessments the UI can render directly:
//  countdowns, urgency levels, and overdue states. All jurisdiction detail
//  is delegated to the law provider's holiday calendar and response period.
//

import Foundation

/// A snapshot of where a request stands relative to its deadline.
nonisolated struct DeadlineAssessment: Sendable, Equatable {
    enum Phase: Equatable, Sendable {
        /// No deadline is running (draft, completed, closed, …).
        case inactive
        /// Submitted; due date in the future.
        case pending(businessDaysRemaining: Int)
        case dueToday
        case overdue(businessDaysOverdue: Int)
    }

    enum Urgency: Int, Sendable, Comparable {
        case none = 0
        case onTrack
        case approaching
        case dueToday
        case overdue

        static func < (lhs: Urgency, rhs: Urgency) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    /// Where we stand beside the legal clock: whether a past-due request
    /// is ours to chase, or waiting on an answer to a chase we sent.
    enum Standing: Equatable, Sendable {
        /// Nothing beside the clock: an overdue phase is ours to act on.
        case none
        /// Past due, but we chased after the due date (`lastChase`) and
        /// are waiting until `until`, the next follow-up date.
        /// `agencyRepliedAt` is the agency's answer since the chase, if any.
        case chased(lastChase: Date, until: Date?, agencyRepliedAt: Date?)
        /// No statute gives the agency a deadline (a request under no
        /// law Custodian knows, or a law with no fixed period); a date it
        /// gave is an estimate, not a due date. `followUp` is the
        /// follow-up date set by hand, if any.
        case noLegalDeadline(followUp: Date?)
    }

    var phase: Phase
    var dueDate: Date?
    var standing: Standing = .none

    static let inactive = DeadlineAssessment(phase: .inactive, dueDate: nil)

    var urgency: Urgency {
        if case .chased = standing { return .onTrack }
        switch phase {
        case .inactive: return .none
        case .pending(let days): return days <= 2 ? .approaching : .onTrack
        case .dueToday: return .dueToday
        case .overdue: return .overdue
        }
    }

    /// The response deadline has passed, whether or not we have chased
    /// since: the legal fact reports and scorecards count.
    var isPastDue: Bool {
        if case .overdue = phase { return true }
        return false
    }

    /// Overdue and ours to act on: past due with nothing sent since the
    /// due date, or chased with the next follow-up date come and no
    /// answer. The Overdue tile, Needs Attention, the Overdue filter, the
    /// Dock badge and the menu bar count this.
    var isOverdue: Bool {
        guard isPastDue else { return false }
        if case .chased = standing { return false }
        return true
    }

    /// Past due, chased after the due date, and waiting for the answer:
    /// shown, but not counted as overdue.
    var isChasedWaiting: Bool {
        if case .chased = standing { return true }
        return false
    }

    var hasNoLegalDeadline: Bool {
        if case .noLegalDeadline = standing { return true }
        return false
    }

    /// Short label for badges: "5 days left", "Due today", "3 days over",
    /// "Chased, waiting to Dec 22", "No legal deadline".
    var countdownText: String? {
        switch standing {
        case .none:
            break
        case .chased(_, let until, let replied):
            if replied != nil, let until {
                return "Chased, answered; follow up \(Self.shortDay(until))"
            }
            return until.map { "Chased, waiting to \(Self.shortDay($0))" } ?? "Chased, waiting"
        case .noLegalDeadline(let followUp):
            return followUp.map { "No legal deadline · follow up \(Self.shortDay($0))" } ?? "No legal deadline"
        }
        return switch phase {
        case .inactive:
            nil
        case .pending(let days):
            days == 1 ? "1 day left" : "\(days) days left"
        case .dueToday:
            "Due today"
        case .overdue(let days):
            switch days {
            case 0: "Past due"
            case 1: "1 day over"
            default: "\(days) days over"
            }
        }
    }

    /// Longer sentence for detail views.
    var summaryText: String? {
        switch standing {
        case .none:
            break
        case .chased(let lastChase, let until, let replied):
            var text = "Past due"
            if let dueDate { text += " since \(Self.shortDay(dueDate))" }
            if case .overdue(let days) = phase, days > 0 {
                text += " (\(days) business day\(days == 1 ? "" : "s"))"
            }
            text += ", chased \(Self.shortDay(lastChase))"
            if let replied { text += "; the agency answered \(Self.shortDay(replied))" }
            if let until { text += replied == nil ? " — waiting until \(Self.shortDay(until))." : " — follow up \(Self.shortDay(until))." }
            else { text += " — waiting for an answer." }
            return text
        case .noLegalDeadline(let followUp):
            let base = "No law gives this request a response deadline, so it is never overdue."
            return followUp.map { base + " Follow up \(Self.shortDay($0))." } ?? base
        }
        return switch phase {
        case .inactive:
            nil
        case .pending(let days):
            days == 1
                ? "The response is due in 1 business day."
                : "The response is due in \(days) business days."
        case .dueToday:
            "The response is due today."
        case .overdue(let days):
            switch days {
            case 0: "The response deadline has passed."
            case 1: "The response is 1 business day overdue."
            default: "The response is \(days) business days overdue."
            }
        }
    }

    /// "Dec 22": the day a chase waits until, short enough for a badge.
    private static func shortDay(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }
}

/// Central deadline authority. Owned by `AppEnvironment`.
@MainActor
struct DeadlineEngine {
    let lawRegistry: LawRegistry
    var calendar: Calendar

    /// Defaults to the autoupdating calendar so a time-zone change (travel)
    /// moves "today" for deadlines exactly as it does for every other date
    /// the app shows; a snapshot of `.current` would keep the old zone.
    init(lawRegistry: LawRegistry, calendar: Calendar = .autoupdatingCurrent) {
        self.lawRegistry = lawRegistry
        self.calendar = calendar
    }

    /// The statutory response due date for a request the agency received
    /// on `date` under the given law, or nil for unknown law identifiers
    /// and for laws with no fixed deadline. `closures` are the agency's
    /// own closed days (see `AgencyClosures`).
    func statutoryDueDate(forSubmissionOn date: Date, lawID: String, closures: AgencyClosures = .none) -> Date? {
        guard let law = lawRegistry.law(id: lawID) else { return nil }
        return law.responseDueDate(forSubmissionOn: date, calendar: calendar, closures: closures)
    }

    /// The statutory due date for a request from the day its clock
    /// starts, on its law's calendar and its agency's own closed days.
    func statutoryDueDate(for request: RecordsRequest) -> Date? {
        guard let start = request.clockStartDate else { return nil }
        return statutoryDueDate(forSubmissionOn: start, lawID: request.lawID, closures: request.agencyClosures)
    }

    /// The holiday calendar business days are counted on for a law and an
    /// agency's own closed days. A request under no law Custodian knows
    /// (an enquiry to a foreign archive, a company) counts plain weekdays.
    func holidayProvider(lawID: String, closures: AgencyClosures = .none) -> any HolidayProvider {
        let base: any HolidayProvider = lawRegistry.law(id: lawID)?.holidayProvider ?? WeekendsOnlyHolidayProvider()
        return base.adding(closures)
    }

    /// Business-day arithmetic for a law and an agency's closed days.
    func calculator(lawID: String, closures: AgencyClosures = .none) -> BusinessDayCalculator {
        BusinessDayCalculator(calendar: calendar, holidayProvider: holidayProvider(lawID: lawID, closures: closures))
    }

    /// The response due date once a statutory extension tier is invoked:
    /// the tier's window counted from its anchor — the submission date, the
    /// custodian's notice (`noticeOn`), or the original statutory deadline.
    /// A notice-anchored tier without a notice date falls back to the
    /// original deadline, the latest a timely notice could have arrived.
    func extensionDueDate(
        forSubmissionOn date: Date,
        tier: ExtensionTier,
        lawID: String,
        noticeOn: Date? = nil,
        closures: AgencyClosures = .none
    ) -> Date? {
        guard lawRegistry.law(id: lawID) != nil else { return nil }
        let start: Date
        switch tier.anchor {
        case .submission:
            start = date
        case .notice:
            guard let anchor = noticeOn ?? statutoryDueDate(forSubmissionOn: date, lawID: lawID, closures: closures) else { return nil }
            start = anchor
        case .originalDeadline:
            guard let anchor = statutoryDueDate(forSubmissionOn: date, lawID: lawID, closures: closures) else { return nil }
            start = anchor
        }
        return self.date(adding: tier.window, to: start, holidayProvider: holidayProvider(lawID: lawID, closures: closures))
    }

    /// Pure assessment from raw facts — also the unit-testable core.
    func assess(
        dueDate: Date?,
        deadlineApplies: Bool,
        lawID: String,
        closures: AgencyClosures = .none,
        asOf now: Date = .now
    ) -> DeadlineAssessment {
        guard deadlineApplies, let dueDate else { return .inactive }

        let today = calendar.startOfDay(for: now)
        let due = calendar.startOfDay(for: dueDate)

        if today == due {
            return DeadlineAssessment(phase: .dueToday, dueDate: dueDate)
        }

        let calculator = self.calculator(lawID: lawID, closures: closures)

        if today < due {
            let remaining = calculator.businessDays(from: today, to: due)
            return DeadlineAssessment(phase: .pending(businessDaysRemaining: max(remaining, 0)), dueDate: dueDate)
        } else {
            // On the weekend right after a Friday deadline, zero business
            // days have elapsed — report "past due", not "1 day over".
            let over = calculator.businessDays(from: due, to: today)
            return DeadlineAssessment(phase: .overdue(businessDaysOverdue: max(over, 0)), dueDate: dueDate)
        }
    }

    /// Whether a request's response deadline is running: its status has a
    /// deadline, and its clock isn't stopped. The one rule every badge,
    /// count, list and reminder uses.
    func deadlineRuns(for request: RecordsRequest, statusCatalog: StatusCatalog) -> Bool {
        statusCatalog.deadlineApplies(to: request.statusKey) && request.openClockPause == nil
    }

    /// Whether a law gives a request a response deadline: a statutory,
    /// extended or hand-set due date, or a law with a fixed response
    /// period. A request under no law Custodian knows ("other"), or under
    /// a law with no fixed period, has none: a date its agency gave is an
    /// estimate to follow up on, never a deadline to be overdue against.
    func hasLegalDeadline(_ request: RecordsRequest) -> Bool {
        if request.overrideDueAt != nil || request.extendedDueAt != nil || request.statutoryDueAt != nil { return true }
        guard let law = lawRegistry.law(id: request.lawID) else { return false }
        if case .noFixedDeadline = law.responsePeriod { return false }
        return true
    }

    /// Assessment for a request, using its effective due date and whether
    /// its deadline is running (`deadlineRuns`). Beside the legal phase it
    /// says where we stand (`DeadlineAssessment.Standing`): a past-due
    /// request we chased after its due date waits, not overdue, until its
    /// next follow-up date comes with no answer from the agency; a request
    /// no law gives a deadline has none.
    func assessment(
        for request: RecordsRequest,
        statusCatalog: StatusCatalog,
        asOf now: Date = .now
    ) -> DeadlineAssessment {
        let runs = deadlineRuns(for: request, statusCatalog: statusCatalog)
        guard runs else { return .inactive }
        guard hasLegalDeadline(request) else {
            return DeadlineAssessment(phase: .inactive, dueDate: nil, standing: .noLegalDeadline(followUp: request.followUpOverrideAt))
        }
        var assessment = assess(
            dueDate: request.effectiveDueDate,
            deadlineApplies: true,
            lawID: request.lawID,
            closures: request.agencyClosures,
            asOf: now
        )
        guard assessment.isPastDue, let due = assessment.dueDate,
              let chase = request.lastChase(afterDay: due, calendar: calendar) else { return assessment }

        let until = followUpDate(for: request, statusCatalog: statusCatalog)
        let replied = request.lastReplyAt.flatMap { calendar.startOfDay(for: $0) >= calendar.startOfDay(for: chase) ? $0 : nil }
        let followUpHasCome = until.map { calendar.startOfDay(for: $0) <= calendar.startOfDay(for: now) } ?? false
        // The next follow-up date has come and the agency never answered
        // the chase: it is overdue again, and ours to chase.
        if followUpHasCome, replied == nil { return assessment }
        assessment.standing = .chased(lastChase: chase, until: until, agencyRepliedAt: replied)
        return assessment
    }

    // MARK: End of day

    /// The first day a request can fairly be chased or called late: the
    /// business day after its due date. The agency has until the end of
    /// the due date itself, so a follow-up on that day is a day early.
    /// Nil when the request has no due date.
    func earliestChaseDate(for request: RecordsRequest) -> Date? {
        guard let due = request.effectiveDueDate else { return nil }
        return calculator(lawID: request.lawID, closures: request.agencyClosures).addingBusinessDays(1, to: due)
    }

    /// Whether the response deadline has passed: today is after the due
    /// date. On the due date itself the agency still has the rest of the
    /// day, so this is false.
    func isPastDue(_ request: RecordsRequest, statusCatalog: StatusCatalog, asOf now: Date = .now) -> Bool {
        assessment(for: request, statusCatalog: statusCatalog, asOf: now).isOverdue
    }

    // MARK: Stopped clocks

    /// The business days a clock stopped on `start` and restarted on `end`
    /// lost: business days after `start` up to and including `end`, on the
    /// law's holiday calendar. Zero when `end` isn't after `start`.
    func businessDaysPaused(from start: Date, to end: Date, lawID: String, closures: AgencyClosures = .none) -> Int {
        let calculator = self.calculator(lawID: lawID, closures: closures)
        return max(calculator.businessDays(from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end)), 0)
    }

    /// `date` moved `count` business days later on the law's calendar.
    func shifting(_ date: Date, byBusinessDays count: Int, lawID: String, closures: AgencyClosures = .none) -> Date {
        guard count > 0 else { return date }
        return calculator(lawID: lawID, closures: closures).addingBusinessDays(count, to: date)
    }

    /// The deadline to file an appeal, measured from the denial date under
    /// the venue's statutory window. Nil when the venue has no fixed window
    /// (e.g. Rhode Island agency-head review), whether given as nil or `.noFixedDeadline`.
    /// Calendar-day windows are limitations periods —
    /// intermediate weekends and holidays count — but under the last-day
    /// rule (NJ R. 1:3-1; Fed. R. Civ. P. 6(a)(1)(C)) a final day landing
    /// on a weekend or legal holiday extends to the next business day.
    /// Business-day windows use the law's holiday calendar throughout.
    func appealFilingDeadline(deniedOn: Date, window: ResponsePeriod?, lawID: String) -> Date? {
        guard let window else { return nil }
        return date(adding: window, to: deniedOn, holidayProvider: holidayProvider(lawID: lawID))
    }

    /// `window` counted from `start` on the law's calendar: how far an
    /// extension stated as a number of days ("an additional ten business
    /// days") moves a due date. Nil for an unknown law or a window with no
    /// fixed length.
    func date(byAdding window: ResponsePeriod, to start: Date, lawID: String, closures: AgencyClosures = .none) -> Date? {
        guard lawRegistry.law(id: lawID) != nil else { return nil }
        return date(adding: window, to: start, holidayProvider: holidayProvider(lawID: lawID, closures: closures))
    }

    /// `window` counted from `start` (day zero). Calendar-day windows count
    /// every day but move a final weekend or holiday to the next business
    /// day; business-day windows skip weekends and holidays throughout.
    private func date(adding window: ResponsePeriod, to start: Date, holidayProvider: any HolidayProvider) -> Date? {
        let day = calendar.startOfDay(for: start)
        let calculator = BusinessDayCalculator(calendar: calendar, holidayProvider: holidayProvider)
        switch window {
        case .calendarDays(let count):
            guard let raw = calendar.date(byAdding: .day, value: count, to: day) else { return nil }
            return calculator.nextBusinessDay(onOrAfter: raw)
        case .businessDays(let count):
            return calculator.addingBusinessDays(count, to: day)
        case .noFixedDeadline:
            return nil
        }
    }

    // MARK: Reminders

    /// The day to warn that a response is `leadDays` business days away:
    /// the day its badge first reads "\(leadDays) days left". Never a
    /// weekend or holiday. Nil when no warning is wanted.
    func dueSoonReminderDate(for dueDate: Date, leadDays: Int, lawID: String) -> Date? {
        guard leadDays > 0 else { return nil }
        return calculator(lawID: lawID).subtractingBusinessDays(leadDays, from: dueDate)
    }

    /// An appeal's filing window is counted in calendar days (see
    /// `appealFilingDeadline`), so its warning is too — matching
    /// `AppealFilingBadge`.
    func appealReminderDate(for deadline: Date, leadDays: Int) -> Date? {
        guard leadDays > 0 else { return nil }
        return calendar.date(byAdding: .day, value: -leadDays, to: calendar.startOfDay(for: deadline))
    }

    /// The first day a deadline has passed.
    func overdueReminderDate(for dueDate: Date) -> Date {
        let day = calendar.startOfDay(for: dueDate)
        return calendar.date(byAdding: .day, value: 1, to: day) ?? day
    }

    /// Upcoming holidays for a law's jurisdiction — surfaced in the UI so
    /// deadline math is never a black box.
    func upcomingHolidays(lawID: String, from date: Date = .now, limit: Int = 6) -> [Holiday] {
        guard let law = lawRegistry.law(id: lawID) else { return [] }
        let year = calendar.component(.year, from: date)
        let holidays = law.holidayProvider.holidays(observedIn: year, calendar: calendar)
            + law.holidayProvider.holidays(observedIn: year + 1, calendar: calendar)
        let today = calendar.startOfDay(for: date)
        return Array(holidays.filter { $0.date >= today }.prefix(limit))
    }
}
