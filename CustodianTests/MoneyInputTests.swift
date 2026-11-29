//
//  MoneyInputTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Typed fee amounts are read whole or not at all.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Money input")
struct MoneyInputTests {
    let us = Locale(identifier: "en_US")

    @Test("A grouped amount keeps its thousands, not just the first group")
    func groupedAmount() {
        #expect(MoneyInput.amount(from: "1,234.50", locale: us) == Decimal(string: "1234.50"))
        #expect(MoneyInput.amount(from: "$1,234.50", locale: us) == Decimal(string: "1234.50"))
        #expect(MoneyInput.amount(from: "12,345,678", locale: us) == Decimal(12_345_678))
    }

    @Test("Plain amounts, with or without cents or a dollar sign")
    func plainAmounts() {
        #expect(MoneyInput.amount(from: "12", locale: us) == Decimal(12))
        #expect(MoneyInput.amount(from: " $ 0.75 ", locale: us) == Decimal(string: "0.75"))
        #expect(MoneyInput.amount(from: ".5", locale: us) == Decimal(string: "0.5"))
        #expect(MoneyInput.amount(from: "0", locale: us) == Decimal.zero)
    }

    @Test("Anything that can't be read whole is rejected")
    func rejectsPartialReads() {
        for text in ["", " ", ".", "12abc", "abc", "-5", "1,23", "12.345", "1.2.3", "1,,234", "$"] {
            #expect(MoneyInput.amount(from: text, locale: us) == nil, "\(text)")
        }
    }

    @Test("A comma-decimal locale reads its own separators")
    func commaDecimalLocale() {
        let german = Locale(identifier: "de_DE")
        #expect(MoneyInput.amount(from: "1.234,50", locale: german) == Decimal(string: "1234.50"))
        #expect(MoneyInput.amount(from: "12,5", locale: german) == Decimal(string: "12.5"))
    }
}
