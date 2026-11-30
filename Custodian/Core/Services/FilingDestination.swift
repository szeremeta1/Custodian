//
//  FilingDestination.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Where a request can be filed: the agency's FOIA.gov form, its own
//  portal, or its FOIA email address. Custodian only opens these in the
//  browser or mail app; nothing is submitted on the requester's behalf.
//

import Foundation

nonisolated struct FilingDestination: Sendable, Hashable, Identifiable {
    nonisolated enum Kind: String, Sendable, Hashable {
        case foiaGovForm
        case agencyPortal
        case email
    }

    var kind: Kind
    var url: URL?
    var email: String = ""

    var id: String { kind.rawValue }

    var title: String {
        switch kind {
        case .foiaGovForm: "Open FOIA.gov Form"
        case .agencyPortal: "Open Agency Portal"
        case .email: "Email the FOIA Office"
        }
    }

    var systemImage: String {
        switch kind {
        case .foiaGovForm: "building.columns"
        case .agencyPortal: "globe"
        case .email: "envelope"
        }
    }

    /// The available destinations, FOIA.gov first because its form takes
    /// every field the packet offers. A portal that is the FOIA.gov form
    /// is listed once.
    static func all(portal: URL?, foiaGovForm: URL?, email: String) -> [FilingDestination] {
        var destinations: [FilingDestination] = []
        if let foiaGovForm {
            destinations.append(FilingDestination(kind: .foiaGovForm, url: foiaGovForm))
        }
        if let portal, !sameAddress(portal, foiaGovForm) {
            destinations.append(FilingDestination(kind: .agencyPortal, url: portal))
        }
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !address.isEmpty {
            destinations.append(FilingDestination(kind: .email, email: address))
        }
        return destinations
    }

    private static func sameAddress(_ lhs: URL, _ rhs: URL?) -> Bool {
        guard let rhs else { return false }
        func normalized(_ url: URL) -> String {
            var text = url.absoluteString.lowercased()
            while text.hasSuffix("/") { text.removeLast() }
            return text
        }
        return normalized(lhs) == normalized(rhs)
    }
}

extension FilingPacket.Input {
    /// The packet's inputs from a stored request and the requester's
    /// settings; the letter comes from the request's letter template.
    @MainActor
    init(request: RecordsRequest, settings: AppSettings, letter: String) {
        self.init(
            title: request.title,
            recordsDescription: request.requestText,
            feeCategory: request.foiaFeeCategory,
            expeditedRequested: request.expeditedRequested,
            feeLimit: settings.feeContactThreshold,
            requesterName: settings.requesterName,
            requesterAddress: settings.requesterAddress,
            requesterEmail: settings.requesterEmail,
            requesterPhone: settings.requesterPhone,
            letter: letter
        )
    }
}
