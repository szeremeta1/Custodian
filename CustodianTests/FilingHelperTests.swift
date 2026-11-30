//
//  FilingHelperTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Where the filing helper sends the requester, and how a stored request
//  becomes the packet's inputs. Synthetic agencies only.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Filing helper")
struct FilingHelperTests {

    @Test("FOIA.gov form comes first, then the agency's own portal, then email")
    func destinationOrder() {
        let destinations = FilingDestination.all(
            portal: URL(string: "https://foia.example.gov/pal"),
            foiaGovForm: URL(string: "https://www.foia.gov/request/agency-component/abc/"),
            email: "foia@example.gov"
        )
        #expect(destinations.map(\.kind) == [.foiaGovForm, .agencyPortal, .email])
        #expect(destinations.first?.url?.host() == "www.foia.gov")
    }

    @Test("A portal that is the FOIA.gov form is listed once")
    func duplicatePortalCollapses() {
        let form = URL(string: "https://www.foia.gov/request/agency-component/abc/")
        let destinations = FilingDestination.all(portal: form, foiaGovForm: form, email: "")
        #expect(destinations.map(\.kind) == [.foiaGovForm])
    }

    @Test("Nothing to open when the agency has no portal, form or email")
    func noDestinations() {
        #expect(FilingDestination.all(portal: nil, foiaGovForm: nil, email: "  ").isEmpty)
    }

    @Test("A federal request fills the packet from the request and the requester settings")
    @MainActor
    func inputFromRequest() {
        let request = RecordsRequest(title: "Contract files")
        request.lawID = FederalFOIA.lawID
        request.requestText = "All contracts with Example Corp, 2024."
        request.expeditedRequested = true
        request.foiaFeeCategory = .newsMedia

        let store = UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)")!
        let settings = AppSettings(store: store)
        settings.requesterName = "Pat Example"
        settings.requesterEmail = "pat@example.org"
        settings.feeContactThreshold = "40"

        let input = FilingPacket.Input(request: request, settings: settings, letter: "Dear FOIA Officer…")
        #expect(input.title == "Contract files")
        #expect(input.recordsDescription == "All contracts with Example Corp, 2024.")
        #expect(input.feeCategory == .newsMedia)
        #expect(input.expeditedRequested)
        #expect(input.feeLimit == "40")
        #expect(input.requesterName == "Pat Example")
        #expect(input.letter == "Dear FOIA Officer…")

        let ids = FilingPacket(input, locale: Locale(identifier: "en_US")).fields.map(\.id)
        #expect(ids.contains("expedited"))
        #expect(ids.contains("fee-category"))
    }
}
