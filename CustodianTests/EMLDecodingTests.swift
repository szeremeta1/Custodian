//
//  EMLDecodingTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Content-Transfer-Encoding and multipart body decoding in EMLParser.
//

import Foundation
import Testing
@testable import Custodian

@Suite("EML body decoding")
struct EMLDecodingTests {
    @Test("Decodes a base64 text/plain body into readable preview text")
    func base64Body() {
        let payload = Data("Your request for Café records has been granted.".utf8).base64EncodedString()
        let eml = """
        From: clerk@maplewoodnj.gov\r
        To: jordan@example.org\r
        Subject: Records ready\r
        Content-Type: text/plain; charset=utf-8\r
        Content-Transfer-Encoding: base64\r
        \r
        \(payload)\r
        """
        let parsed = EMLParser.parse(data: Data(eml.utf8))
        #expect(parsed.bodyPreview.contains("Café records"))
        #expect(parsed.bodyPreview.contains("granted"))
        #expect(!parsed.bodyPreview.contains(payload))
    }

    @Test("Decodes quoted-printable escapes and soft line breaks")
    func quotedPrintableBody() {
        let eml = """
        From: clerk@maplewoodnj.gov\r
        Subject: Fee estimate\r
        Content-Type: text/plain; charset=utf-8\r
        Content-Transfer-Encoding: quoted-printable\r
        \r
        The caf=C3=A9 ledger you requested is ready for pick=\r
        up at the clerk=E2=80=99s office.\r
        """
        let parsed = EMLParser.parse(data: Data(eml.utf8))
        #expect(parsed.bodyPreview.contains("café ledger"))
        #expect(parsed.bodyPreview.contains("pickup at the clerk’s office"))
        #expect(!parsed.bodyPreview.contains("=C3"))
    }

    @Test("Extracts and decodes the text/plain part of a multipart message")
    func multipartAlternative() {
        let eml = """
        From: clerk@maplewoodnj.gov\r
        Subject: Your OPRA request\r
        MIME-Version: 1.0\r
        Content-Type: multipart/alternative; boundary="XYZ123"\r
        \r
        --XYZ123\r
        Content-Type: text/plain; charset=utf-8\r
        Content-Transfer-Encoding: quoted-printable\r
        \r
        Records for caf=C3=A9 inspections are attached.\r
        --XYZ123\r
        Content-Type: text/html; charset=utf-8\r
        \r
        <html><body><p>Records for café inspections are attached.</p></body></html>\r
        --XYZ123--\r
        """
        let parsed = EMLParser.parse(data: Data(eml.utf8))
        #expect(parsed.bodyPreview.contains("café inspections"))
        #expect(!parsed.bodyPreview.contains("XYZ123"))
        #expect(!parsed.bodyPreview.contains("Content-Type"))
    }

    @Test("Leaves a plain 7bit body unchanged")
    func plainSevenBitBody() {
        let eml = """
        From: clerk@maplewoodnj.gov\r
        Subject: Received\r
        Content-Type: text/plain; charset=us-ascii\r
        Content-Transfer-Encoding: 7bit\r
        \r
        Your request has been received and assigned number W123456.\r
        """
        let parsed = EMLParser.parse(data: Data(eml.utf8))
        #expect(parsed.bodyPreview.contains("W123456"))
        #expect(parsed.bodyPreview.hasPrefix("Your request has been received"))
    }
}
