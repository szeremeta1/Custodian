//
//  CorrespondenceMatchTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Whether an email belongs on a request, from the addresses alone. All
//  addresses are invented.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Does this email belong on this request")
struct CorrespondenceMatchTests {
    private let facts = CorrespondenceMatch.RequestFacts(
        agencyText: ["records@sampleton.example", "https://www.sampleton.example/clerk", "Sampleton OPRA portal"],
        threadParticipants: ["Portal <no-reply@recordsportal.example>", "Jordan Sample <jordan@requester.example>"],
        threadMessageIDs: ["first-123@recordsportal.example"],
        confirmationNumber: "SAMP-1001",
        referenceNumber: "R-042",
        requesterEmail: "jordan@requester.example"
    )

    private func incoming(from: String, text: String = "", inReplyTo: String = "") -> CorrespondenceMatch.Message {
        CorrespondenceMatch.Message(from: from, to: "jordan@requester.example", isOutgoing: false, inReplyTo: inReplyTo, text: text)
    }

    private func isMatch(_ verdict: CorrespondenceMatch.Verdict) -> Bool {
        if case .matches = verdict { return true }
        return false
    }

    @Test("The agency's own address, another address at its domain, or a subdomain all match")
    func agencyDomain() {
        #expect(isMatch(CorrespondenceMatch.verdict(for: incoming(from: "Records <records@sampleton.example>"), on: facts)))
        #expect(isMatch(CorrespondenceMatch.verdict(for: incoming(from: "Pat Clerk <PCLERK@Sampleton.Example>"), on: facts)))
        #expect(isMatch(CorrespondenceMatch.verdict(for: incoming(from: "pat@police.sampleton.example"), on: facts)))
    }

    @Test("Anyone already on the request's mail matches")
    func threadParticipant() {
        #expect(isMatch(CorrespondenceMatch.verdict(for: incoming(from: "no-reply@recordsportal.example"), on: facts)))
    }

    @Test("A reply to a filed message, or a message naming the request's numbers, matches whoever sent it")
    func threadAndNumbers() {
        #expect(isMatch(CorrespondenceMatch.verdict(for: incoming(from: "counsel@lawfirm.example", inReplyTo: "<First-123@recordsportal.example>"), on: facts)))
        #expect(isMatch(CorrespondenceMatch.verdict(for: incoming(from: "counsel@lawfirm.example", text: "Re: request SAMP-1001."), on: facts)))
        #expect(isMatch(CorrespondenceMatch.verdict(for: incoming(from: "counsel@lawfirm.example", text: "Your file (R-042)"), on: facts)))
    }

    @Test("A sender the request doesn't know is a mismatch")
    func mismatch() {
        let verdict = CorrespondenceMatch.verdict(for: incoming(from: "Clerk <clerk@othertown.example>", text: "Request OTHR-2002"), on: facts)
        guard case .mismatch(let counterparty, let known) = verdict else {
            Issue.record("expected a mismatch, got \(verdict)")
            return
        }
        #expect(counterparty == "clerk@othertown.example")
        #expect(known.contains("sampleton.example"))
        #expect(known.contains("recordsportal.example"))
    }

    @Test("Mail the requester sent is judged by who it went to")
    func outgoing() {
        let toAgency = CorrespondenceMatch.Message(from: "jordan@requester.example", to: "records@sampleton.example, jordan@requester.example", isOutgoing: true)
        #expect(isMatch(CorrespondenceMatch.verdict(for: toAgency, on: facts)))
        let elsewhere = CorrespondenceMatch.Message(from: "jordan@requester.example", to: "clerk@othertown.example", isOutgoing: true)
        #expect(!isMatch(CorrespondenceMatch.verdict(for: elsewhere, on: facts)))
        #expect(CorrespondenceMatch.verdict(for: elsewhere, on: facts) != .unknown)
    }

    @Test("On a shared mail service only the whole address counts")
    func sharedMailDomains() {
        var library = facts
        library.agencyText = ["reading.room@gmail.com"]
        library.threadParticipants = []
        #expect(isMatch(CorrespondenceMatch.verdict(for: incoming(from: "reading.room@gmail.com"), on: library)))
        #expect(!isMatch(CorrespondenceMatch.verdict(for: incoming(from: "someone.else@gmail.com"), on: library)))
    }

    @Test("With nothing to compare, there is no verdict")
    func unknown() {
        let bare = CorrespondenceMatch.RequestFacts(agencyText: ["", "Town hall counter"], requesterEmail: "jordan@requester.example")
        #expect(CorrespondenceMatch.verdict(for: incoming(from: "clerk@othertown.example"), on: bare) == .unknown)
        #expect(CorrespondenceMatch.verdict(for: incoming(from: ""), on: facts) == .unknown)
    }

    @Test("A number is found only as a whole token")
    func mentions() {
        #expect(CorrespondenceMatch.mentions("2027-01421", in: "FOIA 2027-01421 acknowledged"))
        #expect(CorrespondenceMatch.mentions("samp-1001", in: "Re: SAMP-1001: your request"))
        #expect(!CorrespondenceMatch.mentions("2027-01421", in: "FOIA 2027-014210"))
        #expect(!CorrespondenceMatch.mentions("2027-01421", in: "FOIA 12027-01421"))
        #expect(!CorrespondenceMatch.mentions("12", in: "Item 12"))
        #expect(!CorrespondenceMatch.mentions("", in: "anything"))
    }
}
