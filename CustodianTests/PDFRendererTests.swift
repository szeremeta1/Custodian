//
//  PDFRendererTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Generated letters must paginate onto standard US Letter pages —
//  a long letter is many pages, never one oversized sheet.
//

import Foundation
import PDFKit
import Testing
@testable import Custodian

@Suite("PDF letter rendering")
@MainActor
struct PDFRendererTests {
    @Test("A short letter renders one US Letter page")
    func shortLetter() throws {
        let data = try #require(PDFRenderer.renderLetter(
            title: "Records Request",
            body: "Dear Custodian,\n\nPlease provide the records.\n\nSincerely,\nJordan"
        ))
        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount == 1)
        let bounds = try #require(document.page(at: 0)).bounds(for: .mediaBox)
        #expect(bounds.size == PDFRenderer.letterSize)
    }

    @Test("A long letter paginates across multiple US Letter pages")
    func longLetter() throws {
        let paragraph = "This request seeks all correspondence, reports, and " +
            "investigative materials concerning the incident, including but " +
            "not limited to emails, memoranda, and body-worn camera footage.\n\n"
        let body = String(repeating: paragraph, count: 60)
        let data = try #require(PDFRenderer.renderLetter(title: "Long Request", body: body))
        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount > 1)
        for index in 0..<document.pageCount {
            let bounds = try #require(document.page(at: index)).bounds(for: .mediaBox)
            #expect(bounds.size == PDFRenderer.letterSize)
        }
        // Text must actually flow onto the later pages.
        let lastPageText = try #require(document.page(at: document.pageCount - 1)).string ?? ""
        #expect(lastPageText.contains("correspondence"))
    }
}
