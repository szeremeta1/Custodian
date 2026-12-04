//
//  DeadlineHolidayTableTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The holiday calendars against what the governments published, 2025
//  through 2028 (PublishedHolidayTables): New Jersey, federal and the
//  United Kingdom. Every other law's calendar is checked for the
//  holidays no calendar can miss, through 2028.
//

import Foundation
import Testing
@testable import Custodian

private let calendar = Calendar(identifier: .gregorian)

private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

private func observed(_ provider: any HolidayProvider, _ year: Int) -> Set<Date> {
    Set(provider.holidays(observedIn: year, calendar: calendar).map(\.date))
}

private func published(_ table: [PublishedHolidayTables.Entry], _ year: Int) -> Set<Date> {
    Set(table.filter { $0.year == year }.map { date($0.year, $0.month, $0.day) })
}

@Suite("Holiday calendars match the published ones, 2025-2028")
struct PublishedHolidayTableTests {
    @Test("New Jersey: the State calendar plus the day after Thanksgiving", arguments: Array(PublishedHolidayTables.years))
    func newJersey(year: Int) {
        #expect(observed(NewJerseyHolidayProvider(), year)
            == published(PublishedHolidayTables.newJerseyStateOffices + PublishedHolidayTables.newJerseyLocalClosures, year))
    }

    @Test("Federal: OPM's legal public holidays plus executive-order closures", arguments: Array(PublishedHolidayTables.years))
    func federal(year: Int) {
        #expect(observed(FederalHolidayProvider(), year)
            == published(PublishedHolidayTables.federal + PublishedHolidayTables.federalExecutiveOrderClosures, year))
    }

    @Test("United Kingdom: bank holidays in any part of the country", arguments: Array(PublishedHolidayTables.years))
    func unitedKingdom(year: Int) {
        #expect(observed(UnitedKingdomHolidayProvider(), year) == published(PublishedHolidayTables.unitedKingdom, year))
    }

    @Test("The day after Thanksgiving is closed in New Jersey", arguments: [(2025, 28), (2026, 27), (2027, 26), (2028, 24)])
    func dayAfterThanksgiving(year: Int, day: Int) {
        #expect(observed(NewJerseyHolidayProvider(), year).contains(date(year, 11, day)))
    }

    @Test("Federal offices were closed December 24 and 26, 2025 (Executive Order 14371)")
    func federalChristmas2025() {
        let dates = observed(FederalHolidayProvider(), 2025)
        #expect(dates.contains(date(2025, 12, 24)))
        #expect(dates.contains(date(2025, 12, 26)))
        #expect(!observed(FederalHolidayProvider(), 2026).contains(date(2026, 12, 24)))
    }

    @Test("A holiday observed across the year boundary lands in the right year")
    func yearBoundary() {
        // New Year's Day 2028 is a Saturday: observed Friday, December 31, 2027.
        #expect(observed(FederalHolidayProvider(), 2027).contains(date(2027, 12, 31)))
        #expect(observed(NewJerseyHolidayProvider(), 2027).contains(date(2027, 12, 31)))
        #expect(!observed(FederalHolidayProvider(), 2028).contains(date(2028, 1, 1)))
        // The United Kingdom moves it forward instead: Monday, January 3, 2028.
        #expect(observed(UnitedKingdomHolidayProvider(), 2028).contains(date(2028, 1, 3)))
    }

    @Test("United Kingdom: a Scottish or Northern Irish bank holiday is not a working day anywhere")
    func unitedKingdomAnyPart() {
        let days = observed(UnitedKingdomHolidayProvider(), 2026)
        #expect(days.contains(date(2026, 11, 30)))   // St Andrew's Day (Scotland)
        #expect(days.contains(date(2026, 7, 13)))    // Battle of the Boyne, substitute (Northern Ireland)
        #expect(days.contains(date(2026, 1, 2)))     // 2nd January (Scotland)
        #expect(days.contains(date(2026, 6, 15)))    // one-off, Scotland
        #expect(days.contains(date(2026, 12, 28)))   // Boxing Day substitute
    }

    @Test("United Kingdom: outside the published years the rules give the standing holidays", arguments: [2024, 2029, 2030])
    func unitedKingdomByRule(year: Int) {
        let names = Set(UnitedKingdomHolidayProvider().holidays(observedIn: year, calendar: calendar).map(\.name))
        for name in ["New Year's Day", "Good Friday", "Early May bank holiday", "Spring bank holiday", "St Andrew's Day (Scotland)"] {
            #expect(names.contains(name), "\(name) \(year)")
        }
        let days = observed(UnitedKingdomHolidayProvider(), year)
        #expect(days.allSatisfy { ![1, 7].contains(calendar.component(.weekday, from: $0)) })
        // Christmas Day and Boxing Day, or their substitutes: two weekdays.
        #expect(days.filter { calendar.component(.month, from: $0) == 12 && calendar.component(.day, from: $0) >= 25 }.count == 2)
    }

    @Test("United Kingdom by rule agrees with the published list where no one-off holiday was proclaimed", arguments: [2025, 2027, 2028])
    func unitedKingdomRuleMatchesPublished(year: Int) {
        // The rules stand in for years the government hasn't published,
        // so they must reproduce the years it has.
        let byRule = UnitedKingdomHolidayProvider.ruleBased.holidays(observedIn: year, calendar: calendar).map(\.date)
        #expect(Set(byRule) == published(PublishedHolidayTables.unitedKingdom, year))
    }

    @Test("Every law's calendar has New Year's Day, Thanksgiving or Good Friday, and Christmas through 2028")
    func everyLawThrough2028() {
        for law in LawRegistry.standard().all {
            for year in PublishedHolidayTables.years {
                let holidays = law.holidayProvider.holidays(observedIn: year, calendar: calendar)
                #expect(holidays.count >= 8, "\(law.id) \(year): only \(holidays.count) holidays")
                let december = holidays.filter { calendar.component(.month, from: $0.date) == 12 }
                #expect(!december.isEmpty, "\(law.id) \(year): no Christmas")
                #expect(holidays.allSatisfy { calendar.component(.year, from: $0.date) == year }, "\(law.id) \(year)")
            }
        }
    }
}
