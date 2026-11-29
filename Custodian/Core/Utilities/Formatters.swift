//
//  Formatters.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Shared formatters. Formatter creation is expensive; these are built once.
//

import Foundation

@MainActor
enum Formatters {
    /// "Jul 6, 2026"
    static let date: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    /// "Jul 6, 2026 at 3:24 PM"
    static let dateTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    /// "July 6, 2026" — used in generated letters.
    static let letterDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        return formatter
    }()

    static let currency: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        return formatter
    }()

    static func currencyText(_ amount: Decimal) -> String {
        currency.string(from: amount as NSDecimalNumber) ?? "$\(amount)"
    }
}

extension Date {
    /// Convenience for date-only displays throughout the UI.
    @MainActor
    var custodianDateText: String {
        Formatters.date.string(from: self)
    }

    @MainActor
    var custodianDateTimeText: String {
        Formatters.dateTime.string(from: self)
    }
}
