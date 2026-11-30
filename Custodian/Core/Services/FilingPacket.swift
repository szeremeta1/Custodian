//
//  FilingPacket.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The answers an online request form asks for, one field at a time.
//  FOIA.gov and agency portals (PAL, SecureRelease, GovQA) split a
//  request into separate boxes — description, fee category, the most
//  you'll pay, expedited processing — so pasting one letter isn't enough.
//  Pure value building from plain inputs: no SwiftData, no network.
//

import Foundation

nonisolated struct FilingField: Sendable, Hashable, Identifiable {
    /// Stable key, e.g. "description".
    var id: String
    var label: String
    var value: String
    /// Where the value usually goes on a portal form.
    var help: String = ""
}

nonisolated struct FilingPacket: Sendable {
    /// Plain inputs, so the packet is testable without a store.
    struct Input: Sendable {
        var title: String = ""
        var recordsDescription: String = ""
        var feeCategory: FOIAFeeCategory?
        var expeditedRequested: Bool = false
        /// The most the requester will pay without being asked first,
        /// as typed in Settings (e.g. "25.00").
        var feeLimit: String = ""
        var requesterName: String = ""
        var requesterAddress: String = ""
        var requesterEmail: String = ""
        var requesterPhone: String = ""
        /// The full generated letter, for portals that take an upload or
        /// a single free-text box.
        var letter: String = ""
    }

    var fields: [FilingField]

    init(_ input: Input, locale: Locale = .current) {
        var fields: [FilingField] = []
        func add(_ id: String, _ label: String, _ value: String, help: String = "") {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            fields.append(FilingField(id: id, label: label, value: trimmed, help: help))
        }

        add("subject", "Subject", input.title,
            help: "Portals that ask for a short title or subject line.")
        add("description", "Records requested", input.recordsDescription,
            help: "The request description box. FOIA requires that it reasonably describe the records.")

        if let category = input.feeCategory {
            add("fee-category", "Fee category", category.displayName,
                help: "The requester category the portal asks you to pick.")
            add("fee-statement", "Fee category statement", category.letterStatement)
        }
        if let limit = Self.formattedFeeLimit(input.feeLimit, locale: locale) {
            add("fee-limit", "Maximum fee without asking", limit,
                help: "The amount you agree to pay before the agency must contact you.")
        }
        if input.expeditedRequested {
            add("expedited", "Expedited processing", Self.expeditedStatement,
                help: "Tick “expedited processing” and paste this, then add the specific facts of your compelling need.")
        }
        add("delivery", "Delivery format", "Electronic copies (PDF or native format), delivered by email or portal download.",
            help: "FOIA lets you choose any form or format the records are readily reproducible in (5 U.S.C. § 552(a)(3)(B)).")

        add("name", "Name", input.requesterName)
        add("email", "Email", input.requesterEmail)
        add("phone", "Phone", input.requesterPhone)
        add("address", "Mailing address", input.requesterAddress)
        add("letter", "Full letter", input.letter,
            help: "For portals with a single text box or an attachment upload.")

        self.fields = fields
    }

    /// The fields joined for a single paste ("Label: value" blocks).
    var plainText: String {
        fields.filter { $0.id != "letter" }
            .map { "\($0.label):\n\($0.value)" }
            .joined(separator: "\n\n")
    }

    /// The certification § 552(a)(6)(E)(vi) requires with an expedite
    /// request; the facts of the compelling need are the requester's.
    static let expeditedStatement = "I request expedited processing under 5 U.S.C. § 552(a)(6)(E). [Describe the compelling need: an imminent threat to life or physical safety, or, as a person primarily engaged in disseminating information, an urgency to inform the public about actual or alleged federal government activity.] I certify that this statement is true and correct to the best of my knowledge and belief."

    /// "$25.00" from "25", "25.00" or "$25", in the user's locale; nil
    /// when nothing usable was typed.
    static func formattedFeeLimit(_ raw: String, locale: Locale = .current) -> String? {
        let cleaned = raw.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: ",", with: "")
        guard let amount = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        return amount.formatted(.currency(code: "USD").locale(locale))
    }
}
