//
//  BatesNumbering.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Bates-style page IDs: a prefix and a zero-padded running number, one
//  per page ("REQ-000001"). Pure, so the numbering a page gets can be
//  tested without drawing anything.
//

import Foundation

nonisolated struct BatesNumbering: Equatable, Sendable {
    var prefix: String
    var start: Int
    var digits: Int

    init(prefix: String, start: Int, digits: Int) {
        self.prefix = prefix
        self.start = max(start, 0)
        self.digits = max(digits, 1)
    }

    init?(profile: PrintProfile) {
        guard profile.batesEnabled else { return nil }
        self.init(prefix: profile.batesPrefix, start: profile.batesStart, digits: profile.batesDigits)
    }

    /// The ID on the page at `index` (0-based) of a job.
    func id(forPage index: Int) -> String {
        Self.format(prefix: prefix, number: start + index, digits: digits)
    }

    /// The last ID of a job of `pageCount` pages; nil for an empty job.
    func lastID(pageCount: Int) -> String? {
        pageCount > 0 ? id(forPage: pageCount - 1) : nil
    }

    /// The number the next job should start at.
    func nextStart(afterPages pageCount: Int) -> Int { start + pageCount }

    /// "REQ-000042". A number wider than `digits` keeps every digit.
    static func format(prefix: String, number: Int, digits: Int) -> String {
        let raw = String(max(number, 0))
        let padded = String(repeating: "0", count: max(digits - raw.count, 0)) + raw
        return prefix + padded
    }

    /// "REQ-000001 – REQ-000014".
    func rangeText(pageCount: Int) -> String? {
        guard pageCount > 0, let last = lastID(pageCount: pageCount) else { return nil }
        return pageCount == 1 ? id(forPage: 0) : "\(id(forPage: 0)) – \(last)"
    }
}
