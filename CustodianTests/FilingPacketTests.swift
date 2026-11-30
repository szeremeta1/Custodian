//
//  FilingPacketTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The field-by-field answers for online request forms.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Filing packet")
struct FilingPacketTests {
    private let us = Locale(identifier: "en_US")

    private func input() -> FilingPacket.Input {
        var input = FilingPacket.Input()
        input.title = "Body camera policy"
        input.recordsDescription = "  The current body-worn camera policy.\n"
        input.feeCategory = .newsMedia
        input.feeLimit = "25"
        input.requesterName = "Pat Requester"
        input.requesterEmail = "pat@example.org"
        input.letter = "Dear FOIA Officer: …"
        return input
    }

    @Test("Fields come out in portal order, trimmed, with empty ones left out")
    func orderAndTrimming() {
        let packet = FilingPacket(input(), locale: us)
        #expect(packet.fields.map(\.id) == [
            "subject", "description", "fee-category", "fee-statement",
            "fee-limit", "delivery", "name", "email", "letter",
        ])
        #expect(packet.fields.first { $0.id == "description" }?.value == "The current body-worn camera policy.")
        #expect(packet.fields.first { $0.id == "fee-category" }?.value == "News Media")
    }

    @Test("The fee limit is formatted as money; junk is dropped")
    func feeLimit() {
        #expect(FilingPacket.formattedFeeLimit("25", locale: us) == "$25.00")
        #expect(FilingPacket.formattedFeeLimit("$1,250.5", locale: us) == "$1,250.50")
        #expect(FilingPacket.formattedFeeLimit("", locale: us) == nil)
        #expect(FilingPacket.formattedFeeLimit("none", locale: us) == nil)
    }

    @Test("Expedited processing adds the certified statement")
    func expedited() {
        var expedited = input()
        expedited.expeditedRequested = true
        let packet = FilingPacket(expedited, locale: us)
        let field = packet.fields.first { $0.id == "expedited" }
        #expect(field?.value.contains("5 U.S.C. § 552(a)(6)(E)") == true)
        #expect(field?.value.contains("I certify") == true)
        #expect(FilingPacket(input(), locale: us).fields.contains { $0.id == "expedited" } == false)
    }

    @Test("Plain text joins every field but the letter")
    func plainText() {
        let text = FilingPacket(input(), locale: us).plainText
        #expect(text.hasPrefix("Subject:\nBody camera policy"))
        #expect(!text.contains("Dear FOIA Officer"))
    }
}
