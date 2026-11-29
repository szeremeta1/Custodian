//
//  WebAddressTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Typed web addresses open whether or not they include a scheme.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Web addresses")
@MainActor
struct WebAddressTests {
    @Test("A portal typed without a scheme opens over https")
    func portalWithoutScheme() {
        let agency = Agency(name: "FBI")
        agency.portalURL = "efoia.fbi.gov"
        #expect(agency.submissionPortalURL?.absoluteString == "https://efoia.fbi.gov")
    }

    @Test("Surrounding whitespace is ignored; schemes are kept")
    func whitespaceAndSchemes() {
        #expect(WebAddress.url(from: "  https://www.justice.gov/oip \n")?.absoluteString == "https://www.justice.gov/oip")
        #expect(WebAddress.url(from: "HTTP://example.gov")?.absoluteString == "HTTP://example.gov")
    }

    @Test("Blank or unusable text gives no link")
    func unusable() {
        for text in ["", "   ", "not a url", "https://"] {
            #expect(WebAddress.url(from: text) == nil, "\(text)")
        }
    }

    @Test("A request's reference link works without a scheme too")
    func referenceURL() {
        let request = RecordsRequest(title: "Minutes")
        request.referenceURLString = "opramachine.com/request/123"
        #expect(request.referenceURL?.absoluteString == "https://opramachine.com/request/123")
    }
}
