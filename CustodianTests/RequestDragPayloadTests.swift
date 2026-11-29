//
//  RequestDragPayloadTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Requests dragged onto a sidebar workspace arrive as the same requests,
//  and other dropped text is ignored.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Request drag payload")
struct RequestDragPayloadTests {
    @Test("Identities round-trip in order")
    func roundTrip() {
        let uids = [UUID(), UUID(), UUID()]
        #expect(RequestDragPayload.decode(RequestDragPayload.encode(uids)) == uids)
    }

    @Test("Text that isn't a request drag decodes to nothing")
    func foreignText() {
        let uid = UUID()
        #expect(RequestDragPayload.decode(uid.uuidString).isEmpty)
        #expect(RequestDragPayload.decode("Police budget 2026").isEmpty)
        #expect(RequestDragPayload.decode("custodian-requests:not-a-uuid").isEmpty)
    }
}
