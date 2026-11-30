//
//  AssistantArguments.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Reads a tool's arguments with the same rules the app's forms apply:
//  the right types, no blank titles, real calendar dates, money that is a
//  positive amount in cents, and nothing the tool doesn't know about. Each
//  failure says exactly which argument is wrong and what it should be.
//

import Foundation

struct AssistantArguments {
    let json: JSONValue

    init(_ json: JSONValue) {
        self.json = json
    }

    private var members: [String: JSONValue] { json.objectValue ?? [:] }

    /// Whether the argument was given at all (null counts: it means "clear").
    func has(_ key: String) -> Bool { members[key] != nil }

    func isNull(_ key: String) -> Bool { members[key] == .null }

    /// Refuses arguments the tool doesn't define: a misspelled field would
    /// otherwise be silently ignored.
    func rejectUnknown(allowed: Set<String>) throws {
        let unknown = Set(members.keys).subtracting(allowed).sorted()
        guard unknown.isEmpty else {
            throw AssistantToolError.invalid(
                "Unknown argument\(unknown.count == 1 ? "" : "s"): \(unknown.joined(separator: ", ")). Allowed: \(allowed.sorted().joined(separator: ", "))."
            )
        }
    }

    func string(_ key: String) throws -> String? {
        guard let value = members[key], value != .null else { return nil }
        guard let text = value.stringValue else { throw AssistantToolError.invalid("\(key) must be a string.") }
        return text
    }

    /// A string with something in it besides spaces.
    func requiredString(_ key: String) throws -> String {
        let text = try string(key)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty else { throw AssistantToolError.invalid("\(key) is required and can't be blank.") }
        return text
    }

    func bool(_ key: String) throws -> Bool? {
        guard let value = members[key], value != .null else { return nil }
        guard let flag = value.boolValue else { throw AssistantToolError.invalid("\(key) must be true or false.") }
        return flag
    }

    func int(_ key: String, in range: ClosedRange<Int>) throws -> Int? {
        guard let value = members[key], value != .null else { return nil }
        guard let number = value.numberValue, number.rounded() == number, range.contains(Int(number)) else {
            throw AssistantToolError.invalid("\(key) must be a whole number from \(range.lowerBound) to \(range.upperBound).")
        }
        return Int(number)
    }

    /// A calendar date, "2026-11-30" (or a full ISO 8601 timestamp).
    func date(_ key: String) throws -> Date? {
        guard let text = try string(key) else { return nil }
        guard let date = AssistantDates.parse(text) else {
            throw AssistantToolError.invalid("\(key) must be a date written YYYY-MM-DD, like 2026-11-30; got “\(text)”.")
        }
        return date
    }

    func requiredDate(_ key: String) throws -> Date {
        guard let date = try date(key) else { throw AssistantToolError.invalid("\(key) is required (YYYY-MM-DD).") }
        return date
    }

    /// A positive amount of money with at most two decimal places, given
    /// as a string ("25.00") or a number.
    func money(_ key: String) throws -> Decimal? {
        guard let value = members[key], value != .null else { return nil }
        let text: String
        switch value {
        case .string(let string): text = string.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "$", with: "")
        case .number(let number): text = String(format: "%.2f", number)
        default: throw AssistantToolError.invalid("\(key) must be an amount like \"25.00\".")
        }
        guard let amount = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")), amount > 0,
              (amount * 100) == (amount * 100).rounded(scale: 0) else {
            throw AssistantToolError.invalid("\(key) must be a positive amount in dollars and cents, like \"25.00\"; got “\(text)”.")
        }
        return amount
    }

    func stringArray(_ key: String) throws -> [String]? {
        guard let value = members[key], value != .null else { return nil }
        guard let items = value.arrayValue else { throw AssistantToolError.invalid("\(key) must be a list of strings.") }
        return try items.map { item in
            guard let text = item.stringValue else { throw AssistantToolError.invalid("\(key) must be a list of strings.") }
            return text
        }
    }

    /// One of a fixed set of values.
    func choice<Value>(_ key: String, from options: [String: Value]) throws -> Value? {
        guard let text = try string(key) else { return nil }
        guard let value = options[text] else {
            throw AssistantToolError.invalid("\(key) must be one of: \(options.keys.sorted().joined(separator: ", ")); got “\(text)”.")
        }
        return value
    }
}

extension Decimal {
    /// Rounded to `scale` decimal places, half away from zero.
    func rounded(scale: Int) -> Decimal {
        var value = self
        var result = Decimal()
        NSDecimalRound(&result, &value, scale, .plain)
        return result
    }

    /// "25.00": a plain amount, the same in every locale.
    var plainAmount: String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.minimumIntegerDigits = 1
        return formatter.string(from: self as NSDecimalNumber) ?? "\(self)"
    }
}
