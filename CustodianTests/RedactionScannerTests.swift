//
//  RedactionScannerTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A box or black highlight over text that is still in the PDF is found;
//  ordinary layouts (table headers, tinted cells, rules, backgrounds,
//  boxes beside text) are not. PDFs are drawn in memory; the words are
//  made up.
//

import AppKit
import CoreText
import Foundation
import PDFKit
import Testing
@testable import Custodian

@Suite("Failed redactions")
struct RedactionScannerTests {
    private let pageSize = CGSize(width: 612, height: 792)

    /// One line of text with its left end at `origin` (baseline), 12 pt.
    private func draw(_ text: String, at origin: CGPoint, color: CGColor = .black, in context: CGContext) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor(cgColor: color) ?? .black,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        context.textPosition = origin
        CTLineDraw(line, context)
    }

    /// A one-page PDF made by `body`.
    private func pdf(_ body: (CGContext) -> Void) throws -> PDFDocument {
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: pageSize)
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        body(context)
        context.endPDFPage()
        context.closePDF()
        return try #require(PDFDocument(data: data as Data))
    }

    private let secret = "Jordan Sample, 100 Example Street"
    /// Where `secret` is drawn, with room around it.
    private let secretOrigin = CGPoint(x: 72, y: 700)
    private var secretBox: CGRect { CGRect(x: 66, y: 694, width: 260, height: 20) }

    @Test("A black box drawn over text that is still in the file is flagged, without returning the text")
    func blackBoxOverText() throws {
        let document = try pdf { context in
            draw("Requested by:", at: CGPoint(x: 72, y: 730), in: context)
            draw(secret, at: secretOrigin, in: context)
            context.setFillColor(.black)
            context.fill(secretBox)
        }
        // The premise: the words really are still there.
        #expect(document.string?.contains("Jordan Sample") == true)

        let report = try #require(RedactionScanner.scan(document))
        #expect(report.pageCount == 1)
        #expect(report.findings.count == 1)
        let finding = try #require(report.findings.first)
        #expect(finding.kind == .coveredText)
        #expect(finding.pageIndex == 0)
        #expect(finding.characterCount >= 20)
        #expect(finding.bounds.intersects(secretBox))
        #expect(report.affectedPages == [1])
        #expect(!report.isClean)
    }

    @Test("White-out over text is flagged too")
    func whiteBoxOverText() throws {
        let document = try pdf { context in
            draw(secret, at: secretOrigin, in: context)
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.fill(secretBox)
        }
        let report = try #require(RedactionScanner.scan(document))
        #expect(report.findings.map(\.kind) == [.coveredText])
    }

    @Test("A page with no cover over its text is clean")
    func plainPage() throws {
        let document = try pdf { context in
            draw("Township of Example", at: CGPoint(x: 72, y: 730), in: context)
            draw(secret, at: secretOrigin, in: context)
        }
        let report = try #require(RedactionScanner.scan(document))
        #expect(report.isClean)
    }

    @Test("A table header (dark band, white words on top) is not a redaction")
    func tableHeader() throws {
        let document = try pdf { context in
            context.setFillColor(.black)
            context.fill(secretBox)
            draw(secret, at: secretOrigin, color: CGColor(red: 1, green: 1, blue: 1, alpha: 1), in: context)
        }
        let report = try #require(RedactionScanner.scan(document))
        #expect(report.isClean)
    }

    @Test("A tinted cell behind text, a page background, a rule under text and a box beside text are not redactions")
    func ordinaryLayout() throws {
        let document = try pdf { context in
            // Page background.
            context.setFillColor(CGColor(red: 0.98, green: 0.98, blue: 0.96, alpha: 1))
            context.fill(CGRect(origin: .zero, size: pageSize))
            // Tinted cell, text on top.
            context.setFillColor(CGColor(red: 0.85, green: 0.9, blue: 1, alpha: 1))
            context.fill(secretBox)
            draw(secret, at: secretOrigin, in: context)
            // Underline rule through the next line.
            draw("Signature of custodian", at: CGPoint(x: 72, y: 650), in: context)
            context.setFillColor(.black)
            context.fill(CGRect(x: 72, y: 648, width: 200, height: 1))
            // A solid box that covers no text.
            context.fill(CGRect(x: 400, y: 300, width: 120, height: 40))
        }
        let report = try #require(RedactionScanner.scan(document))
        #expect(report.isClean)
    }

    @Test("An opaque shape or a black highlight added over text is flagged; a yellow highlight is not")
    func annotationsOverText() throws {
        func document(with make: (PDFPage) -> Void) throws -> PDFDocument {
            let document = try pdf { context in draw(secret, at: secretOrigin, in: context) }
            make(try #require(document.page(at: 0)))
            // Through a save, as the file would arrive.
            let saved = try #require(document.dataRepresentation())
            return try #require(PDFDocument(data: saved))
        }

        let square = try document { page in
            let annotation = PDFAnnotation(bounds: secretBox, forType: .square, withProperties: nil)
            annotation.color = .black
            annotation.interiorColor = .black
            page.addAnnotation(annotation)
        }
        #expect(try #require(RedactionScanner.scan(square)).findings.map(\.kind) == [.annotationOverText])

        let blackHighlight = try document { page in
            let annotation = PDFAnnotation(bounds: secretBox, forType: .highlight, withProperties: nil)
            annotation.color = .black
            page.addAnnotation(annotation)
        }
        #expect(try #require(RedactionScanner.scan(blackHighlight)).findings.map(\.kind) == [.annotationOverText])

        let yellowHighlight = try document { page in
            let annotation = PDFAnnotation(bounds: secretBox, forType: .highlight, withProperties: nil)
            annotation.color = .yellow
            page.addAnnotation(annotation)
        }
        #expect(try #require(RedactionScanner.scan(yellowHighlight)).isClean)
    }

    @Test("Findings carry the page they are on")
    func secondPage() throws {
        let first = try pdf { context in draw("Cover letter", at: CGPoint(x: 72, y: 730), in: context) }
        let second = try pdf { context in
            draw(secret, at: secretOrigin, in: context)
            context.setFillColor(.black)
            context.fill(secretBox)
        }
        first.insert(try #require(second.page(at: 0)), at: 1)
        let saved = try #require(first.dataRepresentation())
        let combined = try #require(PDFDocument(data: saved))
        let report = try #require(RedactionScanner.scan(combined))
        #expect(report.pageCount == 2)
        #expect(report.affectedPages == [2])
    }

    @Test("Bytes that aren't a PDF give no report rather than a clean one")
    func notAPDF() {
        #expect(RedactionScanner.scan(data: Data("not a pdf".utf8)) == nil)
    }
}
