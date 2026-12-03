//
//  PublishedHolidayTables.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The holiday calendars as the governments published them, 2025 through
//  2028. The providers compute holidays from rules for any year; these
//  tables pin those rules to the official lists (CustodianTests:
//  DeadlineHolidayTableTests) and carry the one-off closures no rule can
//  predict, which the providers read from here. Extend them each year
//  when the new calendars come out. An agency's own closures (a town
//  hall shut for a local holiday) are data on the agency instead: see
//  AgencyClosures.
//

import Foundation

nonisolated enum PublishedHolidayTables {
    struct Entry: Sendable, Hashable {
        let year: Int
        let month: Int
        let day: Int
        let name: String

        init(_ year: Int, _ month: Int, _ day: Int, _ name: String) {
            self.year = year
            self.month = month
            self.day = day
            self.name = name
        }
    }

    /// New Jersey State holidays as observed by State offices: the red
    /// "Holiday-Day Observed" days of the State's payroll calendars
    /// (OMB-Centralized Payroll):
    /// - 2025: https://nj.gov/treasury/omb/payroll/pdf/calendar2025.pdf (produced 11/15/2024)
    /// - 2026: https://www.nj.gov/treasury/omb/pdf/Calendar2026.pdf (produced 9/30/2025)
    /// - 2027: https://www.nj.gov/treasury/omb/payroll/pdf/calendar2027.pdf (produced 9/23/2026)
    /// - 2028: not yet published (the State issues each calendar the
    ///   September before). The 2028 rows are N.J.S.A. 36:1-1 applied
    ///   with the State's observance rule (N.J.A.C. 4A:6-2.4(c)); check
    ///   them against the 2028 calendar when it comes out.
    /// Statutes: N.J.S.A. 36:1-1, 11A:6-24.1.
    static let newJerseyStateOffices: [Entry] = [
        Entry(2025, 1, 1, "New Year's Day"), Entry(2025, 1, 20, "Martin Luther King Jr. Day"),
        Entry(2025, 2, 17, "Presidents Day"), Entry(2025, 4, 18, "Good Friday"), Entry(2025, 5, 26, "Memorial Day"),
        Entry(2025, 6, 20, "Juneteenth"), Entry(2025, 7, 4, "Independence Day"), Entry(2025, 9, 1, "Labor Day"),
        Entry(2025, 10, 13, "Columbus Day"), Entry(2025, 11, 4, "Election Day"), Entry(2025, 11, 11, "Veterans Day"),
        Entry(2025, 11, 27, "Thanksgiving Day"), Entry(2025, 12, 25, "Christmas Day"),

        Entry(2026, 1, 1, "New Year's Day"), Entry(2026, 1, 19, "Martin Luther King Jr. Day"),
        Entry(2026, 2, 16, "Presidents Day"), Entry(2026, 4, 3, "Good Friday"), Entry(2026, 5, 25, "Memorial Day"),
        Entry(2026, 6, 19, "Juneteenth"), Entry(2026, 7, 3, "Independence Day"), Entry(2026, 9, 7, "Labor Day"),
        Entry(2026, 10, 12, "Columbus Day"), Entry(2026, 11, 3, "Election Day"), Entry(2026, 11, 11, "Veterans Day"),
        Entry(2026, 11, 26, "Thanksgiving Day"), Entry(2026, 12, 25, "Christmas Day"),

        Entry(2027, 1, 1, "New Year's Day"), Entry(2027, 1, 18, "Martin Luther King Jr. Day"),
        Entry(2027, 2, 15, "Presidents Day"), Entry(2027, 3, 26, "Good Friday"), Entry(2027, 5, 31, "Memorial Day"),
        Entry(2027, 6, 18, "Juneteenth"), Entry(2027, 7, 5, "Independence Day"), Entry(2027, 9, 6, "Labor Day"),
        Entry(2027, 10, 11, "Columbus Day"), Entry(2027, 11, 2, "Election Day"), Entry(2027, 11, 11, "Veterans Day"),
        Entry(2027, 11, 25, "Thanksgiving Day"), Entry(2027, 12, 24, "Christmas Day"),
        Entry(2027, 12, 31, "New Year's Day"),

        Entry(2028, 1, 17, "Martin Luther King Jr. Day"),
        Entry(2028, 2, 21, "Presidents Day"), Entry(2028, 4, 14, "Good Friday"), Entry(2028, 5, 29, "Memorial Day"),
        Entry(2028, 6, 16, "Juneteenth"), Entry(2028, 7, 4, "Independence Day"), Entry(2028, 9, 4, "Labor Day"),
        Entry(2028, 10, 9, "Columbus Day"), Entry(2028, 11, 7, "Election Day"), Entry(2028, 11, 10, "Veterans Day"),
        Entry(2028, 11, 23, "Thanksgiving Day"), Entry(2028, 12, 25, "Christmas Day"),
    ]

    /// The Friday after Thanksgiving. It is a working day on the State
    /// payroll calendars above, but New Jersey's counties and
    /// municipalities close (county holiday schedules list it as a
    /// county holiday), and most OPRA requests go to them. Treating it as
    /// closed for every New Jersey agency makes a State agency's date one
    /// business day conservative: a follow-up can come a day late, never
    /// a day early.
    static let newJerseyLocalClosures: [Entry] = [
        Entry(2025, 11, 28, "Day after Thanksgiving"),
        Entry(2026, 11, 27, "Day after Thanksgiving"),
        Entry(2027, 11, 26, "Day after Thanksgiving"),
        Entry(2028, 11, 24, "Day after Thanksgiving"),
    ]

    /// Federal legal public holidays (5 U.S.C. § 6103) as observed, from
    /// OPM (2025 through 2028, read December 3, 2026):
    /// https://www.opm.gov/policy-data-oversight/pay-leave/federal-holidays/
    /// New Year's Day 2028 is a Saturday, so it is observed Friday,
    /// December 31, 2027.
    static let federal: [Entry] = [
        Entry(2025, 1, 1, "New Year's Day"), Entry(2025, 1, 20, "Birthday of Martin Luther King, Jr."),
        Entry(2025, 2, 17, "Washington's Birthday"), Entry(2025, 5, 26, "Memorial Day"),
        Entry(2025, 6, 19, "Juneteenth National Independence Day"), Entry(2025, 7, 4, "Independence Day"),
        Entry(2025, 9, 1, "Labor Day"), Entry(2025, 10, 13, "Columbus Day"), Entry(2025, 11, 11, "Veterans Day"),
        Entry(2025, 11, 27, "Thanksgiving Day"), Entry(2025, 12, 25, "Christmas Day"),

        Entry(2026, 1, 1, "New Year's Day"), Entry(2026, 1, 19, "Birthday of Martin Luther King, Jr."),
        Entry(2026, 2, 16, "Washington's Birthday"), Entry(2026, 5, 25, "Memorial Day"),
        Entry(2026, 6, 19, "Juneteenth National Independence Day"), Entry(2026, 7, 3, "Independence Day"),
        Entry(2026, 9, 7, "Labor Day"), Entry(2026, 10, 12, "Columbus Day"), Entry(2026, 11, 11, "Veterans Day"),
        Entry(2026, 11, 26, "Thanksgiving Day"), Entry(2026, 12, 25, "Christmas Day"),

        Entry(2027, 1, 1, "New Year's Day"), Entry(2027, 1, 18, "Birthday of Martin Luther King, Jr."),
        Entry(2027, 2, 15, "Washington's Birthday"), Entry(2027, 5, 31, "Memorial Day"),
        Entry(2027, 6, 18, "Juneteenth National Independence Day"), Entry(2027, 7, 5, "Independence Day"),
        Entry(2027, 9, 6, "Labor Day"), Entry(2027, 10, 11, "Columbus Day"), Entry(2027, 11, 11, "Veterans Day"),
        Entry(2027, 11, 25, "Thanksgiving Day"), Entry(2027, 12, 24, "Christmas Day"),
        Entry(2027, 12, 31, "New Year's Day"),

        Entry(2028, 1, 17, "Birthday of Martin Luther King, Jr."),
        Entry(2028, 2, 21, "Washington's Birthday"), Entry(2028, 5, 29, "Memorial Day"),
        Entry(2028, 6, 19, "Juneteenth National Independence Day"), Entry(2028, 7, 4, "Independence Day"),
        Entry(2028, 9, 4, "Labor Day"), Entry(2028, 10, 9, "Columbus Day"), Entry(2028, 11, 10, "Veterans Day"),
        Entry(2028, 11, 23, "Thanksgiving Day"), Entry(2028, 12, 25, "Christmas Day"),
    ]

    /// Whole-government closures by executive order: not legal public
    /// holidays, but FOIA offices are shut, so they are not working days.
    /// - Executive Order 14371 (December 18, 2025): executive departments
    ///   and agencies closed December 24 and December 26, 2025.
    ///   https://www.whitehouse.gov/presidential-actions/2025/12/providing-for-the-closure-of-executive-departments-and-agencies-of-the-federal-government-on-december-24-2025-and-december-26-2025/
    /// No such order for 2026 had been issued as of December 3, 2026.
    static let federalExecutiveOrderClosures: [Entry] = [
        Entry(2025, 12, 24, "Executive-order closure"),
        Entry(2025, 12, 26, "Executive-order closure"),
    ]

    /// United Kingdom bank holidays, 2025 through 2028: every day that is
    /// a bank holiday in any part of the United Kingdom (England and
    /// Wales, Scotland or Northern Ireland), substitute days included.
    /// Freedom of Information Act 2000, s. 10(6) leaves all of them out
    /// of a "working day", wherever the authority is. From the
    /// government's own list, read December 3, 2026:
    /// https://www.gov.uk/bank-holidays.json
    /// A day off in only part of the country says where.
    static let unitedKingdom: [Entry] = [
        Entry(2025, 1, 1, "New Year's Day"),
        Entry(2025, 1, 2, "2nd January (Scotland)"),
        Entry(2025, 3, 17, "St Patrick's Day (Northern Ireland)"),
        Entry(2025, 4, 18, "Good Friday"),
        Entry(2025, 4, 21, "Easter Monday (England and Wales, Northern Ireland)"),
        Entry(2025, 5, 5, "Early May bank holiday"),
        Entry(2025, 5, 26, "Spring bank holiday"),
        Entry(2025, 7, 14, "Battle of the Boyne (Orangemen's Day) (Northern Ireland)"),
        Entry(2025, 8, 4, "Summer bank holiday (Scotland)"),
        Entry(2025, 8, 25, "Summer bank holiday (England and Wales, Northern Ireland)"),
        Entry(2025, 12, 1, "St Andrew's Day (Scotland)"),
        Entry(2025, 12, 25, "Christmas Day"),
        Entry(2025, 12, 26, "Boxing Day"),
        Entry(2026, 1, 1, "New Year's Day"),
        Entry(2026, 1, 2, "2nd January (Scotland)"),
        Entry(2026, 3, 17, "St Patrick's Day (Northern Ireland)"),
        Entry(2026, 4, 3, "Good Friday"),
        Entry(2026, 4, 6, "Easter Monday (England and Wales, Northern Ireland)"),
        Entry(2026, 5, 4, "Early May bank holiday"),
        Entry(2026, 5, 25, "Spring bank holiday"),
        Entry(2026, 6, 15, "World Cup bank holiday (Scotland)"),
        Entry(2026, 7, 13, "Battle of the Boyne (Orangemen's Day) (Northern Ireland)"),
        Entry(2026, 8, 3, "Summer bank holiday (Scotland)"),
        Entry(2026, 8, 31, "Summer bank holiday (England and Wales, Northern Ireland)"),
        Entry(2026, 11, 30, "St Andrew's Day (Scotland)"),
        Entry(2026, 12, 25, "Christmas Day"),
        Entry(2026, 12, 28, "Boxing Day"),
        Entry(2027, 1, 1, "New Year's Day"),
        Entry(2027, 1, 4, "2nd January (Scotland)"),
        Entry(2027, 3, 17, "St Patrick's Day (Northern Ireland)"),
        Entry(2027, 3, 26, "Good Friday"),
        Entry(2027, 3, 29, "Easter Monday (England and Wales, Northern Ireland)"),
        Entry(2027, 5, 3, "Early May bank holiday"),
        Entry(2027, 5, 31, "Spring bank holiday"),
        Entry(2027, 7, 12, "Battle of the Boyne (Orangemen's Day) (Northern Ireland)"),
        Entry(2027, 8, 2, "Summer bank holiday (Scotland)"),
        Entry(2027, 8, 30, "Summer bank holiday (England and Wales, Northern Ireland)"),
        Entry(2027, 11, 30, "St Andrew's Day (Scotland)"),
        Entry(2027, 12, 27, "Christmas Day"),
        Entry(2027, 12, 28, "Boxing Day"),
        Entry(2028, 1, 3, "New Year's Day"),
        Entry(2028, 1, 4, "2nd January (Scotland)"),
        Entry(2028, 3, 17, "St Patrick's Day (Northern Ireland)"),
        Entry(2028, 4, 14, "Good Friday"),
        Entry(2028, 4, 17, "Easter Monday (England and Wales, Northern Ireland)"),
        Entry(2028, 5, 1, "Early May bank holiday"),
        Entry(2028, 5, 29, "Spring bank holiday"),
        Entry(2028, 7, 12, "Battle of the Boyne (Orangemen's Day) (Northern Ireland)"),
        Entry(2028, 8, 7, "Summer bank holiday (Scotland)"),
        Entry(2028, 8, 28, "Summer bank holiday (England and Wales, Northern Ireland)"),
        Entry(2028, 11, 30, "St Andrew's Day (Scotland)"),
        Entry(2028, 12, 25, "Christmas Day"),
        Entry(2028, 12, 26, "Boxing Day"),
    ]

    /// The years the tables above cover.
    static let years = 2025...2028

    /// Entries of `table` as holidays observed in `year`.
    static func holidays(_ table: [Entry], observedIn year: Int, calendar: Calendar) -> [Holiday] {
        table.filter { $0.year == year }.compactMap { entry in
            calendar.date(from: DateComponents(year: entry.year, month: entry.month, day: entry.day))
                .map { Holiday(name: entry.name, date: calendar.startOfDay(for: $0)) }
        }
    }
}
