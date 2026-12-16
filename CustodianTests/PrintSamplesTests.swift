//
//  PrintSamplesTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Renders one printout of each surface, as a user with a full set of
//  Printing settings would get it, into the app container's temporary
//  folder (custodian-print-samples) and checks each is a real PDF with
//  the expected pages. Look at the files to judge the typesetting; the
//  assertions guard what a human can't see (page counts, text present).
//  All details are invented.
//

import AppKit
import Foundation
import PDFKit
import SwiftData
import Testing
@testable import Custodian

@Suite("Printing: sample printouts")
@MainActor
struct PrintSamplesTests {
    static let folder = FileManager.default.temporaryDirectory.appending(path: "custodian-print-samples")

    static let identity = PrintIdentity(name: "Jordan Example", address: "100 Sample Street\nExample City, EX 00000", phone: "(555) 010-0100", email: "jordan@example.org")

    /// A simple seal drawn in code, so the sample letterhead has a logo with no file in the repository.
    static func sampleLogo() throws -> Data {
        let image = NSImage(size: NSSize(width: 600, height: 300), flipped: false) { rect in
            NSColor(calibratedRed: 0.10, green: 0.25, blue: 0.45, alpha: 1).setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 6, dy: 6), xRadius: 40, yRadius: 40).fill()
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 96), .foregroundColor: NSColor.white]
            let text = NSAttributedString(string: "EXAMPLE", attributes: attributes)
            let size = text.size()
            text.draw(at: NSPoint(x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2))
            return true
        }
        let tiff = try #require(image.tiffRepresentation)
        return try #require(PrintLogo.normalized(tiff))
    }

    static func profile() throws -> PrintProfile {
        var profile = PrintProfile()
        profile.logoData = try sampleLogo()
        profile.headerText = "{{TITLE}}"
        profile.footerText = "{{REFERENCE}} · {{NAME}}"
        profile.dateStamp = .long
        return profile
    }

    static func write(_ output: PrintOutput?, as name: String) throws -> PDFDocument {
        let output = try #require(output, "\(name) rendered")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try output.data.write(to: folder.appending(path: name))
        return try #require(PDFDocument(data: output.data))
    }

    @Test("Samples: letter, case file, cover sheet, report, stamped record, agency summary")
    func samples() throws {
        let fixture = ReportFixture()
        let printing = fixture.environment.printing
        // The sender block comes from Requester settings, as it does for a user.
        fixture.environment.settings.requesterName = Self.identity.name
        fixture.environment.settings.requesterAddress = Self.identity.address
        fixture.environment.settings.requesterPhone = Self.identity.phone
        fixture.environment.settings.requesterEmail = Self.identity.email
        let now = ReportFixture.day(2026, 12, 16)

        // 1. A request letter on the letterhead, with a confidentiality banner and a COPY watermark.
        var letterProfile = try Self.profile()
        letterProfile.confidentiality = .confidential
        letterProfile.watermarkEnabled = true
        letterProfile.watermarkText = "COPY"
        let body = """
        December 16, 2026

        Records Custodian
        Borough of Example
        1 Municipal Way
        Example City, EX 00000

        Re: Request for public records

        Dear Records Custodian:

        Under the state public records law, I request copies of the following records: the minutes of the borough council meetings held in October and November 2026, and every contract for snow removal approved this year, including amendments and invoices.

        Please send the records by email in electronic form. If any part of this request is denied, please cite the specific exemption relied on and release every part that can reasonably be separated. I will pay reasonable duplication fees up to $25.00 and ask you to contact me before charging more.

        Thank you for your help.

        Sincerely,
        Jordan Example
        """
        let letter = try Self.write(PrintEngine.render(LetterPrintBuilder.document(title: "Records request", body: body, agency: "Borough of Example", reference: "REQ-0042"), profile: letterProfile, identity: Self.identity, now: now), as: "01-letter-letterhead-confidential-copy.pdf")
        #expect(letter.pageCount == 1)
        #expect(letter.string?.contains("CONFIDENTIAL") == true && letter.string?.contains("COPY") == true)

        // 2. A case file with Bates page IDs, a privileged banner and a DRAFT watermark, notes withheld.
        let request = fixture.overdue
        for index in 1...14 {
            let email = EmailMessage(subject: "Follow-up \(index) on council minutes", sender: index.isMultiple(of: 2) ? "clerk@example.gov" : "jordan@example.org", recipients: index.isMultiple(of: 2) ? "jordan@example.org" : "clerk@example.gov")
            // Direction is filed with the message: mail from the requester's own address is sent.
            email.direction = fixture.environment.settings.direction(ofSender: email.sender)
            email.sentAt = Calendar.current.date(byAdding: .day, value: index, to: now.addingTimeInterval(-40 * 86_400))
            email.bodyPreview = "Message \(index): a short exchange about the status of the request, the expected date of the response and the format of the records."
            email.request = request
            fixture.context.insert(email)
        }
        let note = Note(text: "Private thought: the clerk may be slow-walking this one.")
        note.request = request
        fixture.context.insert(note)
        var caseProfile = try Self.profile()
        caseProfile.confidentiality = .privileged
        caseProfile.watermarkEnabled = true
        caseProfile.watermarkText = "DRAFT"
        caseProfile.batesEnabled = true
        caseProfile.batesPrefix = "EXAMPLE-"
        caseProfile.batesStart = 100
        caseProfile.sections.notes = true
        caseProfile.sections.correspondenceBodies = true
        let caseFile = try Self.write(printing.render(printing.caseFileJob(for: request), profile: caseProfile), as: "02-case-file-privileged-bates-draft.pdf")
        #expect(caseFile.pageCount >= 2)
        #expect(caseFile.string?.contains("EXAMPLE-000100") == true)
        #expect(caseFile.string?.contains("Private thought") != true)
        #expect(caseFile.string?.contains("[Private note withheld]") == true)

        // 3. A fax cover sheet.
        let facts = printing.coverSheetFacts(for: request)
        var options = CoverSheetOptions()
        options.pagesFollowing = 6
        options.message = "Records request enclosed. Please confirm receipt by reply fax or phone."
        _ = try Self.write(printing.render(printing.coverSheetJob(facts: facts, options: options), profile: try Self.profile()), as: "03-cover-sheet-fax.pdf")

        // 4. A report: landscape when wide, with the engine's furniture around it.
        let definition = try #require(ReportLibrary.all.first { $0.id.hasSuffix("overdue") })
        let result = fixture.environment.reporting.run(definition, requests: fixture.requests, asOf: now)
        var reportProfile = try Self.profile()
        reportProfile.paper = .a4
        reportProfile.confidentiality = .confidential
        let report = try Self.write(printing.render(printing.reportJob(result: result, subtitle: "Sample investigation", name: definition.name), profile: reportProfile), as: "04-report-a4.pdf")
        #expect(report.pageCount >= 1)
        #expect(report.string?.contains("CONFIDENTIAL") == true)

        // 4b. The Outcomes report Alex flagged: counts, percent and median days beside every outcome.
        let outcomesDefinition = try #require(ReportLibrary.all.first { $0.name == "Outcomes" })
        let outcomes = fixture.environment.reporting.run(outcomesDefinition, requests: fixture.requests, asOf: now)
        let outcomesPDF = try Self.write(printing.render(printing.reportJob(result: outcomes, subtitle: "\(outcomes.matchedRequestCount) requests · All Workspaces", name: outcomesDefinition.name), profile: try Self.profile()), as: "08-report-outcomes.pdf")
        #expect(outcomesPDF.string?.contains("Median Days to Resolve") == true)
        #expect(outcomes.columns.count >= 3)

        // 4c. The widest report (16 columns): every header and value still on the page.
        let registerDefinition = try #require(ReportLibrary.all.first { $0.id.hasSuffix("register") })
        let register = fixture.environment.reporting.run(registerDefinition, requests: fixture.requests, asOf: now)
        let registerPDF = try Self.write(printing.render(printing.reportJob(result: register, subtitle: "Sample investigation", name: registerDefinition.name), profile: try Self.profile()), as: "09-report-register-wide.pdf")
        #expect(registerPDF.string?.contains("Acknowledged") == true)

        // 5. A received record, stamped with page IDs.
        let responseText = (1...5).map { "Section \($0). The agency states that responsive records are enclosed, subject to the redactions noted. " + String(repeating: "Details of the response follow. ", count: 14) }.joined(separator: "\n\n")
        let sourceOutput = try #require(PrintEngine.render(
            LetterPrintBuilder.document(title: "Agency response", body: responseText),
            profile: PrintProfile().withoutFurniture, identity: PrintIdentity()))
        let source = try #require(PDFDocument(data: sourceOutput.data))
        var stampProfile = PrintProfile()
        stampProfile.batesEnabled = true
        stampProfile.batesPrefix = "REQ-0042-"
        stampProfile.batesStart = 1
        stampProfile.confidentiality = .custom
        stampProfile.customConfidentiality = "PRODUCED BY THE BOROUGH"
        let stamped = try Self.write(PrintEngine.stamp(source, title: "Agency response", reference: "REQ-0042", kind: .stampedDocument, profile: stampProfile, identity: Self.identity, now: now), as: "05-stamped-record-bates.pdf")
        #expect(stamped.pageCount == source.pageCount)

        // 6. An agency summary.
        let agency = fixture.borough
        _ = try Self.write(printing.render(printing.agencyJob(for: agency, scorecard: fixture.environment.reporting.scorecard(for: agency, asOf: now)), profile: try Self.profile()), as: "06-agency-summary.pdf")

        print("PRINT-SAMPLES-FOLDER \(Self.folder.path)")
    }
}
