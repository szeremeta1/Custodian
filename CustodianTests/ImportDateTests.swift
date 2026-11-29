//
//  ImportDateTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Imported dates land on the calendar day they name, in any time zone.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Import dates")
@MainActor
struct ImportDateTests {
    private func localDay(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(Calendar.current.date(from: DateComponents(year: year, month: month, day: day)))
    }

    @Test("A UTC-midnight timestamp is the date it names, not the evening before")
    func utcMidnightIsADate() throws {
        let parsed = try #require(ImportService.parseDate("2026-07-04T00:00:00Z"))
        #expect(Calendar.current.isDate(parsed, inSameDayAs: try localDay(2026, 7, 4)))
    }

    @Test("A timestamp with a real time keeps its exact moment")
    func realTimeKept() throws {
        let parsed = try #require(ImportService.parseDate("2026-07-04T15:30:00Z"))
        #expect(parsed.timeIntervalSince1970 == 1_783_179_000)
    }

    @Test("Plain dates parse to local midnight")
    func plainDates() throws {
        for text in ["2026-07-04", "7/4/2026", "Jul 4, 2026"] {
            let parsed = try #require(ImportService.parseDate(text), "\(text)")
            #expect(parsed == (try localDay(2026, 7, 4)), "\(text)")
        }
    }
}
