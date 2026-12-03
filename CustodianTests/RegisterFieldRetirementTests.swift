//
//  RegisterFieldRetirementTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The pure half of retiring the register fields: what the note says,
//  how related reference numbers are read, and which link a register
//  kind stands for. The store half is in MigrationTests.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Retiring the register fields")
struct RegisterFieldRetirementTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    @Test("Empty fields make no note")
    func emptyLeftoversMakeNoNote() {
        #expect(RegisterFieldRetirement.noteText(for: .init()) == nil)
        #expect(RegisterFieldRetirement.noteText(for: .init(requestType: "  ", fileReferences: "\n")) == nil)
    }

    @Test("The note carries every value in full")
    func noteCarriesEveryValue() throws {
        let leftovers = RegisterFieldRetirement.Leftovers(
            requestType: "statutory",
            requestKind: "follow-up",
            statusNote: "Awaiting the clerk's certification",
            fileReferences: "requests/R-104/request.pdf\nmail/clerk.eml",
            relatedReferenceNumbers: "R-099\nR-101",
            syncedStatusKey: "acknowledged",
            syncedAt: Date(timeIntervalSince1970: 1_761_000_000)
        )
        let text = try #require(RegisterFieldRetirement.noteText(for: leftovers, calendar: utc))
        #expect(text == """
        Kept from the records register (these fields are no longer part of a request):
        Type: statutory
        Kind: follow-up
        Status note: Awaiting the clerk's certification
        Related reference numbers: R-099, R-101
        File references:
          requests/R-104/request.pdf
          mail/clerk.eml
        Last register sync: 2025-10-20, status then: acknowledged
        """)
    }

    @Test("A single field is enough for a note, and only it is listed")
    func oneFieldAlone() throws {
        let text = try #require(RegisterFieldRetirement.noteText(for: .init(statusNote: "Called twice")))
        #expect(text.split(separator: "\n").count == 2)
        #expect(text.hasSuffix("Status note: Called twice"))
    }

    @Test("Related reference numbers split on lines, commas and semicolons, without repeats")
    func readsReferenceNumbers() {
        #expect(RegisterFieldRetirement.referenceNumbers(in: "R-099\nR-101") == ["R-099", "R-101"])
        #expect(RegisterFieldRetirement.referenceNumbers(in: " R-1, R-2 ;R-3\n\nr-1 ") == ["R-1", "R-2", "R-3"])
        #expect(RegisterFieldRetirement.referenceNumbers(in: "  ").isEmpty)
    }

    @Test("A register kind maps to the link it describes")
    func mapsRegisterKinds() {
        #expect(RegisterFieldRetirement.linkKind(forRegisterKind: "follow-up") == .followUp)
        #expect(RegisterFieldRetirement.linkKind(forRegisterKind: "Resubmission") == .resubmission)
        #expect(RegisterFieldRetirement.linkKind(forRegisterKind: "narrowed") == .narrowed)
        #expect(RegisterFieldRetirement.linkKind(forRegisterKind: "appeal") == .appeal)
        #expect(RegisterFieldRetirement.linkKind(forRegisterKind: "original") == .related)
        #expect(RegisterFieldRetirement.linkKind(forRegisterKind: "") == .related)
    }
}
