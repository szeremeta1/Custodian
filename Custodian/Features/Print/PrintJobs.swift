//
//  PrintJobs.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Each surface's `PrintJob`: what to render, from what, under the profile
//  the print panel is holding at that moment. A job re-renders from the
//  records every time the panel's options change, so the preview, the
//  printer and "Save as PDF" can never disagree.
//

import AppKit
import PDFKit

@MainActor
extension PrintService {
    private static func fileName(_ title: String) -> String {
        let cleaned = title.components(separatedBy: CharacterSet(charactersIn: "/:\\\n")).joined(separator: "-")
        return cleaned.isEmpty ? "Custodian" : cleaned
    }

    // MARK: Letters

    func letterJob(title: String, body: String, fileName: String, agency: String = "", reference: String = "") -> PrintJob {
        let document = LetterPrintBuilder.document(title: title, body: body, agency: agency, reference: reference)
        return PrintJob(title: title, kind: .letter, suggestedFileName: fileName) { profile, identity in
            PrintEngine.render(document, profile: profile, identity: identity)
        }
    }

    // MARK: Case file, index, cover sheet

    func caseFileJob(for request: RecordsRequest) -> PrintJob {
        let status = statusCatalog.name(for: request.statusKey)
        let law = lawRegistry.law(id: request.lawID)?.displayName ?? request.lawID
        let agenda = self.agenda
        return PrintJob(title: "Case file: \(request.displayTitle)", kind: .caseFile, suggestedFileName: Self.fileName("Case file \(request.displayTitle)"), hasSections: true) { profile, identity in
            let deadline = agenda?.assessment(for: request)
            let document = CaseFilePrintBuilder.document(for: request, profile: profile, statusName: status, lawName: law, deadline: deadline)
            return PrintEngine.render(document, profile: profile, identity: identity)
        }
    }

    func documentIndexJob(for request: RecordsRequest) -> PrintJob {
        PrintJob(title: "Index of documents: \(request.displayTitle)", kind: .documentIndex, suggestedFileName: Self.fileName("Document index \(request.displayTitle)")) { profile, identity in
            PrintEngine.render(DocumentIndexPrintBuilder.document(for: request), profile: profile, identity: identity)
        }
    }

    func coverSheetFacts(for request: RecordsRequest) -> CoverSheetFacts {
        let agency = request.agency
        return CoverSheetFacts(
            requestTitle: request.displayTitle,
            reference: [request.registerID, request.confirmationNumber].first { !$0.isEmpty } ?? "",
            lawName: lawRegistry.law(id: request.lawID)?.citation ?? "",
            agencyName: agency?.displayName ?? request.custodianName,
            custodianName: request.custodianName.isEmpty ? (agency?.custodianName ?? "") : request.custodianName,
            agencyFax: agency?.fax ?? "",
            agencyEmail: agency?.email ?? "",
            agencyAddress: agency?.mailingAddress ?? "",
            agencyPhone: agency?.phone ?? ""
        )
    }

    func coverSheetJob(facts: CoverSheetFacts, options: CoverSheetOptions) -> PrintJob {
        PrintJob(title: options.style.heading, kind: .coverSheet, suggestedFileName: Self.fileName("\(options.style.heading) \(facts.requestTitle)")) { profile, identity in
            PrintEngine.render(CoverSheetPrintBuilder.document(facts: facts, options: options, identity: identity), profile: profile, identity: identity)
        }
    }

    // MARK: Agency

    func agencyJob(for agency: Agency, scorecard: AgencyScorecard) -> PrintJob {
        let catalog = statusCatalog
        return PrintJob(title: "Agency summary: \(agency.displayName)", kind: .agencySummary, suggestedFileName: Self.fileName("Agency summary \(agency.displayName)")) { profile, identity in
            let document = AgencySummaryPrintBuilder.document(for: agency, scorecard: scorecard, requests: agency.requestList, statusName: { catalog.name(for: $0) })
            return PrintEngine.render(document, profile: profile, identity: identity)
        }
    }

    // MARK: Reports

    func reportJob(result: ReportResult, subtitle: String, name: String) -> PrintJob {
        PrintJob(title: name, kind: .report, suggestedFileName: Self.fileName("Custodian \(name)")) { profile, identity in
            guard let data = ReportPDF.render(result, subtitle: subtitle, profile: profile), let source = PDFDocument(data: data) else { return nil }
            return PrintEngine.stamp(source, title: name, kind: .report, profile: profile, identity: identity)
        }
    }

    // MARK: A received document with page stamps

    /// A copy of a filed document with the page furniture and page IDs stamped on it; nil only when it has no pages.
    func stampedDocumentJob(title: String, url: URL, request: RecordsRequest?) -> Result<PrintJob, PrintSourceError> {
        // Probe once so an unprintable type is reported before any panel opens.
        if case .failure(let error) = PrintSourceLoader.pages(from: url, profile: profile) { return .failure(error) }
        let reference = request.map { [$0.registerID, $0.confirmationNumber].first { !$0.isEmpty } ?? "" } ?? ""
        let agency = request?.agency?.displayName ?? ""
        let job = PrintJob(title: title, kind: .stampedDocument, suggestedFileName: Self.fileName((title as NSString).deletingPathExtension + " stamped")) { profile, identity in
            guard case .success(let pages) = PrintSourceLoader.pages(from: url, profile: profile) else { return nil }
            return PrintEngine.stamp(pages, title: title, reference: reference, agency: agency, kind: .stampedDocument, profile: profile, identity: identity)
        }
        return .success(job)
    }
}
