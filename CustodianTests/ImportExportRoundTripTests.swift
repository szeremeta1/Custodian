//
//  ImportExportRoundTripTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Export → import round-trips: every exported column re-imports onto the
//  right field, and the uid keeps re-imports from duplicating requests.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

/// Builds an isolated environment: in-memory store, scratch preferences,
/// ephemeral attachment directory. Notifications stay disabled so tests
/// never touch UNUserNotificationCenter authorization.
@MainActor
private func makeTestEnvironment() -> AppEnvironment {
    let store = UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)")!
    let settings = AppSettings(store: store)
    settings.notificationsEnabled = false
    return AppEnvironment(
        settings: settings,
        modelContainer: PersistenceController.makeInMemoryContainer(),
        attachmentStore: .makeEphemeral(),
        defaults: store
    )
}

@Suite("Import/export round-trip")
@MainActor
struct ImportExportRoundTripTests {
    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day))!
    }

    @Test("A CSV export re-imports every field and never duplicates on re-import")
    func csvRoundTrip() throws {
        // Source store: a completed FOIA request exercising every field the
        // round-trip must keep, plus a bare draft.
        let source = makeTestEnvironment()
        let sourceContext = source.modelContainer.mainContext

        let foia = RecordsRequest(title: "FBI file on the mayor")
        foia.lawID = FederalFOIA.lawID
        foia.statusKey = BuiltInStatus.completed.rawValue
        foia.submittedAt = date(2026, 3, 2)
        foia.completedAt = date(2026, 5, 20)
        foia.submissionMethod = .portal
        foia.recordsReceivedSummary = "312 pages, partially redacted"
        foia.foiaFeeCategory = .newsMedia
        foia.expeditedRequested = true
        foia.isCommercialUse = true
        sourceContext.insert(foia)

        let draft = RecordsRequest(title: "Council minutes")
        sourceContext.insert(draft)
        try sourceContext.save()

        let csv = ExportService.csvData(
            [foia, draft], statusCatalog: source.statusCatalog, excelFlavored: false
        )

        // Fresh store: import with nothing but the header-alias guesses,
        // exactly as ImportView would.
        let destination = makeTestEnvironment()
        let destinationContext = destination.modelContainer.mainContext
        let preview = try ImportService.preview(csvData: csv)
        let mapping = ImportService.guessMapping(headers: preview.headers)

        let first = ImportService.apply(
            preview: preview,
            mapping: mapping,
            workspace: nil,
            statusCatalog: destination.statusCatalog,
            deadlineEngine: destination.deadlineEngine,
            context: destinationContext
        )
        #expect(first.created == 2)
        #expect(first.skipped == 0)

        let imported = try destinationContext.fetch(FetchDescriptor<RecordsRequest>())
        #expect(imported.count == 2)
        let landed = try #require(imported.first { $0.title == "FBI file on the mayor" })

        // The uid is the round-trip key, not a fresh random one.
        #expect(landed.uid == foia.uid)
        #expect(landed.submittedAt == foia.submittedAt)
        #expect(landed.completedAt == foia.completedAt)
        #expect(landed.statusKey == BuiltInStatus.completed.rawValue)
        #expect(landed.submissionMethod == .portal)
        #expect(landed.recordsReceivedSummary == "312 pages, partially redacted")
        #expect(landed.foiaFeeCategory == .newsMedia)
        #expect(landed.expeditedRequested)
        #expect(landed.isCommercialUse)

        let untouched = try #require(imported.first { $0.title == "Council minutes" })
        #expect(untouched.uid == draft.uid)
        #expect(untouched.completedAt == nil)
        #expect(!untouched.expeditedRequested)
        #expect(!untouched.isCommercialUse)
        #expect(untouched.foiaFeeCategory == nil)

        // Importing the same file again duplicates nothing: every row's uid
        // is already in the store, so every row is skipped.
        let second = ImportService.apply(
            preview: preview,
            mapping: mapping,
            workspace: nil,
            statusCatalog: destination.statusCatalog,
            deadlineEngine: destination.deadlineEngine,
            context: destinationContext
        )
        #expect(second.created == 0)
        #expect(second.skipped == 2)

        let afterReimport = try destinationContext.fetch(FetchDescriptor<RecordsRequest>())
        #expect(afterReimport.count == 2)
    }

    @Test("Every round-trip column of the export header auto-maps")
    func exportHeadersAutoMap() {
        let mapping = ImportService.guessMapping(headers: ExportService.csvHeaders)
        let expected: [ImportField] = [
            .uid, .title, .statusName, .agencyName, .municipality, .county,
            .custodianName, .submittedDate, .dueDate, .completedDate,
            .submissionMethod, .confirmationNumber, .assignedTo, .tags,
            .feesPaid, .feeCategory, .expedited, .commercialUse,
            .recordsReceived, .referenceURL, .requestText,
        ]
        for field in expected {
            #expect(mapping.columns[field] != nil, "\(field.rawValue) did not auto-map")
        }
    }

    @Test("Every round-trip key of a JSON export auto-maps")
    func jsonExportKeysAutoMap() throws {
        let environment = makeTestEnvironment()
        let request = RecordsRequest(title: "Police overtime 2025")
        environment.modelContainer.mainContext.insert(request)
        let json = try ExportService.jsonData([request], statusCatalog: environment.statusCatalog)
        let preview = try ImportService.preview(jsonData: json)
        let mapping = ImportService.guessMapping(headers: preview.headers)
        let expected: [ImportField] = [
            .uid, .title, .statusName, .agencyName, .municipality, .county,
            .custodianName, .submittedDate, .dueDate, .completedDate,
            .submissionMethod, .confirmationNumber, .assignedTo, .tags,
            .feesPaid, .feeCategory, .expedited, .commercialUse,
            .recordsReceived, .referenceURL, .requestText,
        ]
        for field in expected {
            #expect(mapping.columns[field] != nil, "\(field.rawValue) did not auto-map")
        }
    }

    @Test("A JSON export re-imports its dates, text and identifiers")
    func jsonRoundTrip() throws {
        let source = makeTestEnvironment()
        let request = RecordsRequest(title: "Body-worn camera policy")
        request.requestText = "The current BWC policy and any revisions since 2024."
        request.submittedAt = date(2026, 4, 6)
        request.confirmationNumber = "W123456"
        request.assignedTo = "Jordan"
        request.referenceURLString = "https://example.org/portal/123"
        source.modelContainer.mainContext.insert(request)
        let json = try ExportService.jsonData([request], statusCatalog: source.statusCatalog)

        let destination = makeTestEnvironment()
        let context = destination.modelContainer.mainContext
        let preview = try ImportService.preview(jsonData: json)
        _ = ImportService.apply(
            preview: preview,
            mapping: ImportService.guessMapping(headers: preview.headers),
            workspace: nil,
            statusCatalog: destination.statusCatalog,
            deadlineEngine: destination.deadlineEngine,
            context: context
        )
        let landed = try #require(try context.fetch(FetchDescriptor<RecordsRequest>()).first)
        #expect(landed.uid == request.uid)
        #expect(landed.requestText == request.requestText)
        #expect(landed.submittedAt == request.submittedAt)
        #expect(landed.confirmationNumber == "W123456")
        #expect(landed.assignedTo == "Jordan")
        #expect(landed.referenceURLString == "https://example.org/portal/123")
    }

    @Test("JSON arrays import as a list, not as nothing")
    func jsonArraysImportAsLists() throws {
        let json = Data(#"[{"title": "Budget", "tags": ["Finance", "Township"]}]"#.utf8)
        let preview = try ImportService.preview(jsonData: json)
        let mapping = ImportService.guessMapping(headers: preview.headers)
        #expect(mapping.value(.tags, in: preview.rows[0]) == "Finance; Township")
    }

    @Test("A CSV export never hands a spreadsheet a formula, and re-imports the text unchanged")
    func csvCellsAreNotFormulas() throws {
        let source = makeTestEnvironment()
        let request = RecordsRequest(title: "=HYPERLINK(\"http://example.com\",\"Open\")")
        request.assignedTo = "@desk"
        request.requestText = "-all emails re: budget"
        source.modelContainer.mainContext.insert(request)

        for excel in [false, true] {
            let csv = ExportService.csvData([request], statusCatalog: source.statusCatalog, excelFlavored: excel)
            let preview = try ImportService.preview(csvData: csv)
            for cell in preview.rows[0] {
                #expect(!(cell.first.map(ExportService.formulaTriggers.contains) ?? false), "Formula cell: \(cell)")
            }

            let destination = makeTestEnvironment()
            let context = destination.modelContainer.mainContext
            _ = ImportService.apply(
                preview: preview,
                mapping: ImportService.guessMapping(headers: preview.headers),
                workspace: nil,
                statusCatalog: destination.statusCatalog,
                deadlineEngine: destination.deadlineEngine,
                context: context
            )
            let landed = try #require(try context.fetch(FetchDescriptor<RecordsRequest>()).first)
            #expect(landed.title == request.title)
            #expect(landed.assignedTo == "@desk")
            #expect(landed.requestText == request.requestText)
        }
    }

    @Test("An imported completion date never leaves a request both open and resolved")
    func completionDateAgreesWithStatus() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let csv = Data("""
        Title,Status,Submitted,Completed
        Still open,Submitted,2026-03-02,2026-03-09
        Unknown wording,Mostly done,2026-03-02,2026-03-09
        Refused,Denied,2026-03-02,2026-03-09
        No status,,2026-03-02,2026-03-09
        """.utf8)
        let preview = try ImportService.preview(csvData: csv)
        _ = ImportService.apply(
            preview: preview,
            mapping: ImportService.guessMapping(headers: preview.headers),
            workspace: nil,
            statusCatalog: environment.statusCatalog,
            deadlineEngine: environment.deadlineEngine,
            context: context
        )
        let requests = try context.fetch(FetchDescriptor<RecordsRequest>())
        for request in requests {
            let open = environment.statusCatalog.isOpen(request.statusKey)
            #expect(open == (request.completedAt == nil), "\(request.title): open \(open), completedAt \(String(describing: request.completedAt))")
        }
        let stillOpen = try #require(requests.first { $0.title == "Still open" })
        #expect(stillOpen.statusKey == BuiltInStatus.submitted.rawValue)
        // The date still lands on the timeline, as the day a reply came.
        #expect(stillOpen.eventList.contains { $0.kind == .responseReceived && $0.occurredAt == date(2026, 3, 9) })

        #expect(requests.first { $0.title == "Unknown wording" }?.statusKey == BuiltInStatus.completed.rawValue)
        #expect(requests.first { $0.title == "Refused" }?.statusKey == BuiltInStatus.denied.rawValue)
        #expect(requests.first { $0.title == "No status" }?.statusKey == BuiltInStatus.completed.rawValue)
    }

    @Test("An imported fee is read whole or not at all")
    func importedFeesAreReadWhole() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let csv = Data("""
        Title,Fees Paid
        Grouped,"$1,234.50"
        Plain,12.75
        Garbled,12abc
        Ambiguous,"1,23"
        """.utf8)
        let preview = try ImportService.preview(csvData: csv)
        _ = ImportService.apply(
            preview: preview,
            mapping: ImportService.guessMapping(headers: preview.headers),
            workspace: nil,
            statusCatalog: environment.statusCatalog,
            deadlineEngine: environment.deadlineEngine,
            context: context
        )
        let requests = try context.fetch(FetchDescriptor<RecordsRequest>())
        func paid(_ title: String) -> Decimal? {
            requests.first { $0.title == title }.map { $0.feeTotal(.paid) }
        }
        #expect(paid("Grouped") == Decimal(string: "1234.50"))
        #expect(paid("Plain") == Decimal(string: "12.75"))
        // Unreadable amounts import the request but record no payment.
        #expect(paid("Garbled") == 0)
        #expect(paid("Ambiguous") == 0)
    }

    @Test("Slash-separated ISO dates parse; ambiguous day-first ones do not")
    func slashDateParsing() {
        #expect(ImportService.parseDate("2026/03/12") == date(2026, 3, 12))
        #expect(ImportService.parseDate("31/12/2026") == nil)
    }
}
