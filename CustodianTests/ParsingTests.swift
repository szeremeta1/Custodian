//
//  ParsingTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  CSV, template rendering, EML parsing, and import mapping.
//

import Foundation
import Testing
@testable import Custodian

// MARK: - CSV

@Suite("CSV")
struct CSVTests {
    @Test("Parses quoted fields, escaped quotes, and embedded newlines")
    func parseComplexFields() {
        let text = """
        Title,Notes
        "Police reports, March","She said ""no records"" exist"
        "Multi
        line",plain
        """
        let rows = CSV.parse(text)
        #expect(rows.count == 3)
        #expect(rows[1][0] == "Police reports, March")
        #expect(rows[1][1] == #"She said "no records" exist"#)
        #expect(rows[2][0] == "Multi\nline")
    }

    @Test("Handles CRLF line endings")
    func crlf() {
        let rows = CSV.parse("a,b\r\nc,d\r\n")
        #expect(rows == [["a", "b"], ["c", "d"]])
    }

    @Test("Round-trips through encode and parse")
    func roundTrip() {
        let original = [["Title", "Notes"], ["Has, comma", "Has \"quotes\" and\nnewline"]]
        let encoded = CSV.encode(original)
        #expect(CSV.parse(encoded) == original)
    }
}

// MARK: - Template rendering

@Suite("Template renderer")
struct TemplateRendererTests {
    @Test("Replaces known tokens and reports missing ones")
    func rendersAndReports() {
        let template = "Dear {{CUSTODIAN_NAME}},\n\nRe: {{REQUEST_TITLE}}\n{{MISSING_TOKEN}}"
        let rendered = TemplateRenderer.render(template, values: [
            "CUSTODIAN_NAME": "Jane Whitfield",
            "REQUEST_TITLE": "CAD reports",
        ])
        #expect(rendered.text.contains("Dear Jane Whitfield,"))
        #expect(rendered.text.contains("Re: CAD reports"))
        #expect(rendered.text.contains("{{MISSING_TOKEN}}"))
        #expect(rendered.unresolvedTokens == ["MISSING_TOKEN"])
    }

    @Test("Lists placeholders in order of first appearance, once each")
    func placeholderDiscovery() {
        let tokens = TemplateRenderer.placeholders(in: "{{B_TOKEN}} {{A_TOKEN}} {{B_TOKEN}}")
        #expect(tokens == ["B_TOKEN", "A_TOKEN"])
    }

    @Test("The built-in OPRA letter renders with a full context")
    func builtInLetter() {
        let rendered = TemplateRenderer.render(SeedService.standardRequestBody, values: [
            "DATE": "July 6, 2026",
            "CUSTODIAN_NAME": "Jane Whitfield",
            "AGENCY_NAME": "Township of Maplewood",
            "AGENCY_ADDRESS": "574 Valley Street",
            "REQUEST_TITLE": "CAD reports",
            "RECORDS_DESCRIPTION": "All CAD reports for March 2026.",
            "DELIVERY_PREFERENCE": "electronically, by email",
            "FEE_LIMIT": "25.00",
            "REQUESTER_NAME": "Jordan Rivera",
            "REQUESTER_ADDRESS": "1 Main St",
            "REQUESTER_EMAIL": "jordan@example.org",
            "REQUESTER_PHONE": "555-0100",
        ])
        #expect(rendered.unresolvedTokens.isEmpty)
        #expect(rendered.text.contains("N.J.S.A. 47:1A-1"))
    }
}

// MARK: - EML parsing

@Suite("EML parser")
struct EMLParserTests {
    @Test("Extracts headers, date, and a body preview")
    func basicMessage() {
        let eml = """
        From: clerk@maplewoodnj.gov\r
        To: jordan@example.org\r
        Subject: Your OPRA request\r
        Date: Mon, 15 Jun 2026 10:30:00 -0400\r
        \r
        Your request has been received and assigned number W123456.\r
        """
        let parsed = EMLParser.parse(data: Data(eml.utf8))
        #expect(parsed.subject == "Your OPRA request")
        #expect(parsed.from == "clerk@maplewoodnj.gov")
        #expect(parsed.to == "jordan@example.org")
        #expect(parsed.date != nil)
        #expect(parsed.bodyPreview.contains("W123456"))
    }

    @Test("Decodes RFC 2047 encoded-word subjects")
    func encodedWords() {
        // "Café" base64- and Q-encoded.
        #expect(EMLParser.decodeEncodedWords("=?UTF-8?B?Q2Fmw6k=?=") == "Café")
        #expect(EMLParser.decodeEncodedWords("=?utf-8?Q?Caf=C3=A9_records?=") == "Café records")
    }

    @Test("Unfolds continuation header lines")
    func foldedHeaders() {
        let eml = "Subject: A very long\r\n subject line\r\n\r\nBody"
        let parsed = EMLParser.parse(data: Data(eml.utf8))
        #expect(parsed.subject == "A very long subject line")
    }
}

// MARK: - Import mapping

@Suite("Import service")
@MainActor
struct ImportMappingTests {
    @Test("Guesses mappings from common header names")
    func guessesHeaders() {
        let mapping = ImportService.guessMapping(
            headers: ["Request Title", "Agency", "County", "Date Submitted", "Status"]
        )
        #expect(mapping.columns[.title] == 0)
        #expect(mapping.columns[.agencyName] == 1)
        #expect(mapping.columns[.county] == 2)
        #expect(mapping.columns[.submittedDate] == 3)
        #expect(mapping.columns[.statusName] == 4)
    }

    @Test("Only named columns the header rules couldn't place count as missed")
    func unmappedColumns() {
        let recognised = ["Request Title", "Agency", "County", "Date Submitted", "Status"]
        #expect(ImportService.guessMapping(headers: recognised).unmappedColumns(headers: recognised).isEmpty)

        let odd = ["Request Title", "Zxqv", "", "Agency", "  "]
        #expect(ImportService.guessMapping(headers: odd).unmappedColumns(headers: odd) == [1])

        // Placing the column by hand leaves nothing to suggest.
        var mapping = ImportService.guessMapping(headers: odd)
        mapping.columns[.county] = 1
        #expect(mapping.unmappedColumns(headers: odd).isEmpty)
    }

    @Test("Parses the common date formats")
    func dateParsing() {
        #expect(ImportService.parseDate("2026-03-12") != nil)
        #expect(ImportService.parseDate("3/12/2026") != nil)
        #expect(ImportService.parseDate("Mar 12, 2026") != nil)
        #expect(ImportService.parseDate("not a date") == nil)
    }

    @Test("CSV preview separates headers from rows")
    func csvPreview() throws {
        let data = Data("Title,Agency\nBudget,Township\n".utf8)
        let preview = try ImportService.preview(csvData: data)
        #expect(preview.headers == ["Title", "Agency"])
        #expect(preview.rows == [["Budget", "Township"]])
    }
}
