//
//  CorrespondenceMatch.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Does this email belong on this request? A cheap check made when an
//  assistant files correspondence, so a reply filed on the wrong request
//  (two requests to one agency, a look-alike subject) is caught while it
//  is still one call to put right. It compares who the message is from
//  (or, for mail the requester sent, who it went to) with everyone the
//  request already knows: the agency's addresses and web sites, where the
//  request was sent, and everyone on the mail already filed on it. A
//  message that answers a filed one, or names the request's own
//  confirmation or reference number, belongs regardless of its sender (a
//  portal's no-reply address, a clerk writing from another office).
//  Pure text comparison: no network, no SwiftData.
//

import Foundation

nonisolated enum CorrespondenceMatch {
    /// What a request knows about who it is with.
    struct RequestFacts: Sendable {
        /// Email addresses and web addresses on the agency and its
        /// contacts, and where the request was sent. Free text is fine:
        /// addresses and hosts are picked out of it.
        var agencyText: [String] = []
        /// The From and To lines of mail already filed on the request.
        var threadParticipants: [String] = []
        /// Message-IDs of mail already filed on the request.
        var threadMessageIDs: [String] = []
        var confirmationNumber: String = ""
        var referenceNumber: String = ""
        /// The requester's own address, never a counterparty.
        var requesterEmail: String = ""
    }

    struct Message: Sendable {
        var from: String
        var to: String
        var isOutgoing: Bool
        var inReplyTo: String = ""
        var references: [String] = []
        /// Subject and body.
        var text: String = ""
    }

    enum Verdict: Sendable, Equatable {
        /// It belongs: the reason, for the timeline or a log.
        case matches(String)
        /// Nothing to compare with (the request knows no addresses).
        case unknown
        /// The counterparty matches nothing the request knows.
        case mismatch(counterparty: String, known: [String])
    }

    static func verdict(for message: Message, on request: RequestFacts) -> Verdict {
        let threadIDs = Set(request.threadMessageIDs.map(normalizedID).filter { !$0.isEmpty })
        let answered = ([message.inReplyTo] + message.references).map(normalizedID).filter { !$0.isEmpty }
        if answered.contains(where: threadIDs.contains) {
            return .matches("It answers a message already filed on the request.")
        }
        for number in [request.confirmationNumber, request.referenceNumber] where mentions(number, in: message.text) {
            return .matches("It names \(number).")
        }

        let own = addresses(in: request.requesterEmail)
        let counterparties = addresses(in: message.isOutgoing ? message.to : message.from).filter { !own.contains($0) }
        guard !counterparties.isEmpty else { return .unknown }

        var knownAddresses = Set<String>()
        var knownDomains = Set<String>()
        for text in request.agencyText + request.threadParticipants {
            for address in addresses(in: text) where !own.contains(address) {
                knownAddresses.insert(address)
                if let domain = domain(of: address), !sharedMailDomains.contains(domain) { knownDomains.insert(domain) }
            }
        }
        for text in request.agencyText {
            for host in hosts(in: text) where !sharedMailDomains.contains(host) { knownDomains.insert(host) }
        }
        guard !knownAddresses.isEmpty || !knownDomains.isEmpty else { return .unknown }

        for address in counterparties {
            if knownAddresses.contains(address) { return .matches("\(address) is already on the request.") }
            if let domain = domain(of: address), !sharedMailDomains.contains(domain),
               knownDomains.contains(where: { sameOrganization($0, domain) }) {
                return .matches("\(domain) is the agency's domain.")
            }
        }
        return .mismatch(
            counterparty: counterparties.sorted().joined(separator: ", "),
            known: (knownDomains.sorted() + knownAddresses.filter { address in
                domain(of: address).map(sharedMailDomains.contains) ?? true
            }.sorted())
        )
    }

    /// Whether `text` names `number` as a whole token ("2027-01421" is
    /// not found inside "12027-014210"). Numbers under four characters
    /// are too short to mean anything.
    static func mentions(_ number: String, in text: String) -> Bool {
        let needle = number.trimmingCharacters(in: .whitespacesAndNewlines)
        guard needle.count >= 4 else { return false }
        var search = text.startIndex..<text.endIndex
        while let found = text.range(of: needle, options: [.caseInsensitive], range: search) {
            let before = found.lowerBound == text.startIndex ? nil : text[text.index(before: found.lowerBound)]
            let after = found.upperBound == text.endIndex ? nil : text[found.upperBound]
            let isToken: (Character?) -> Bool = { $0.map { !($0.isLetter || $0.isNumber) } ?? true }
            if isToken(before), isToken(after) { return true }
            search = found.upperBound..<text.endIndex
        }
        return false
    }

    // MARK: Pieces

    /// Mail services many unrelated people write from: on these, only the
    /// whole address identifies anyone.
    static let sharedMailDomains: Set<String> = [
        "gmail.com", "googlemail.com", "outlook.com", "hotmail.com", "live.com", "msn.com", "yahoo.com",
        "yahoo.co.uk", "icloud.com", "me.com", "mac.com", "aol.com", "proton.me", "protonmail.com",
        "comcast.net", "verizon.net", "optonline.net", "ukr.net", "wp.pl", "onet.pl", "mail.ru", "yandex.ru",
    ]

    /// Every email address in `text`, lower-cased.
    static func addresses(in text: String) -> [String] {
        matches(of: #"[A-Za-z0-9._%+\-']+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#, in: text).map { $0.lowercased() }
    }

    /// Hosts of web addresses in `text` ("www." removed), lower-cased.
    static func hosts(in text: String) -> [String] {
        matches(of: #"(?:https?://|www\.)[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#, in: text).map { found in
            var host = found.lowercased()
            for prefix in ["https://", "http://", "www."] where host.hasPrefix(prefix) { host.removeFirst(prefix.count) }
            return host
        }
    }

    static func domain(of address: String) -> String? {
        address.split(separator: "@").last.map { String($0).lowercased() }
    }

    /// Two hosts of one organization: the same, or one inside the other
    /// ("clerk.exampletown.example" and "exampletown.example").
    static func sameOrganization(_ left: String, _ right: String) -> Bool {
        left == right || left.hasSuffix("." + right) || right.hasSuffix("." + left)
    }

    private static func normalizedID(_ id: String) -> String {
        id.trimmingCharacters(in: CharacterSet(charactersIn: "<> \t\r\n")).lowercased()
    }

    private static func matches(of pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }
}
