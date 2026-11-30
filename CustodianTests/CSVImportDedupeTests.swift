//
//  CSVImportDedupeTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Importing requests from a spreadsheet: common column names map without
//  help, the preview says how many rows are new, and importing the same
//  sheet again (or an overlapping one) never makes duplicates, matched by
//  confirmation number or by title + agency + filed date.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@MainActor
private func makeEnvironment() -> AppEnvironment {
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

@MainActor
private func run(_ csv: String, in environment: AppEnvironment) throws -> ImportResult {
    let preview = try ImportService.preview(csvData: Data(csv.utf8))
    return ImportService.apply(
        preview: preview,
        mapping: ImportService.guessMapping(headers: preview.headers),
        workspace: nil,
        statusCatalog: environment.statusCatalog,
        deadlineEngine: environment.deadlineEngine,
        context: environment.modelContainer.mainContext
    )
}

private let header = "Title,Agency,Filed Date,Due Date,Status,Confirmation #,Notes"

@Suite("CSV import: mapping, preview and duplicates")
@MainActor
struct CSVImportDedupeTests {
    @Test("Common column names map to the right fields on their own")
    func commonHeadersMap() throws {
        let preview = try ImportService.preview(csvData: Data((header + "\nA,B,2026-01-05,2026-01-15,Open,X1,n").utf8))
        let mapping = ImportService.guessMapping(headers: preview.headers)
        #expect(mapping.columns[.title] == 0)
        #expect(mapping.columns[.agencyName] == 1)
        #expect(mapping.columns[.submittedDate] == 2)
        #expect(mapping.columns[.dueDate] == 3)
        #expect(mapping.columns[.statusName] == 4)
        #expect(mapping.columns[.confirmationNumber] == 5)
        #expect(mapping.columns[.notes] == 6)
    }

    @Test("The preview plan counts new, duplicate and untitled rows before anything is written")
    func planCounts() throws {
        let environment = makeEnvironment()
        let csv = """
        \(header)
        Police reports,Rumson PD,2026-03-02,,Open,A-1,
        Council minutes,Rumson Borough,2026-03-09,,Open,,
        ,Nowhere,2026-03-09,,Open,,
        """
        let preview = try ImportService.preview(csvData: Data(csv.utf8))
        let mapping = ImportService.guessMapping(headers: preview.headers)
        let context = environment.modelContainer.mainContext
        let before = ImportService.plan(preview: preview, mapping: mapping, context: context)
        #expect(before.new == 2 && before.duplicates == 0 && before.untitled == 1)
        #expect(try context.fetchCount(FetchDescriptor<RecordsRequest>()) == 0)

        _ = try run(csv, in: environment)
        let after = ImportService.plan(preview: preview, mapping: mapping, context: context)
        #expect(after.new == 0 && after.duplicates == 2 && after.untitled == 1)
    }

    @Test("Importing the same file twice creates each request once")
    func reimportSameFile() throws {
        let environment = makeEnvironment()
        let csv = """
        \(header)
        Police reports,Rumson PD,2026-03-02,2026-03-12,Open,A-1,first
        Council minutes,Rumson Borough,2026-03-09,,Open,,
        """
        let first = try run(csv, in: environment)
        #expect(first.created == 2 && first.duplicates == 0)
        let second = try run(csv, in: environment)
        #expect(second.created == 0 && second.duplicates == 2 && second.skipped == 2)
        #expect(try environment.modelContainer.mainContext.fetchCount(FetchDescriptor<RecordsRequest>()) == 2)
        #expect(ImportView.summary(of: second) == "0 requests imported. 2 were already in Custodian, so they were skipped.")
    }

    @Test("Same confirmation number is a duplicate even when the title was edited")
    func matchByConfirmation() throws {
        let environment = makeEnvironment()
        _ = try run("\(header)\nPolice reports,Rumson PD,2026-03-02,,Open,A-1,", in: environment)
        let result = try run("\(header)\nPolice reports (renamed),Rumson PD,2026-03-05,,Open,a-1 ,", in: environment)
        #expect(result.created == 0 && result.duplicates == 1)
    }

    @Test("The same confirmation number at a different agency is a different request")
    func confirmationScopedToAgency() throws {
        let environment = makeEnvironment()
        _ = try run("\(header)\nReports,Rumson PD,2026-03-02,,Open,1001,", in: environment)
        let result = try run("\(header)\nReports,Bay Head PD,2026-03-02,,Open,1001,", in: environment)
        #expect(result.created == 1 && result.duplicates == 0)
    }

    @Test("Same title, agency and filed date is a duplicate; a different filed date is not")
    func matchByTitleAgencyDate() throws {
        let environment = makeEnvironment()
        _ = try run("\(header)\nBodycam,Rumson PD,2026-06-25,,Open,,", in: environment)
        let same = try run("\(header)\nBODYCAM,rumson pd,6/25/2026,,Open,,", in: environment)
        #expect(same.created == 0 && same.duplicates == 1)
        let other = try run("\(header)\nBodycam,Rumson PD,2026-07-25,,Open,,", in: environment)
        #expect(other.created == 1)
    }

    @Test("Repeats inside one file are caught too")
    func duplicateWithinFile() throws {
        let environment = makeEnvironment()
        let result = try run("""
        \(header)
        Bodycam,Rumson PD,2026-06-25,,Open,,
        Bodycam,Rumson PD,2026-06-25,,Open,,
        Other,Rumson PD,2026-06-25,,Open,Z9,
        Other again,Rumson PD,2026-06-26,,Open,Z9,
        """, in: environment)
        #expect(result.created == 2 && result.duplicates == 2)
    }

    @Test("Requests already in the library are matched, whichever way they got there")
    func matchesExistingHandEntered() throws {
        let environment = makeEnvironment()
        let context = environment.modelContainer.mainContext
        let existing = RecordsRequest(title: "Police reports")
        existing.confirmationNumber = "A-1"
        context.insert(existing)
        try context.save()
        let result = try run("\(header)\nPolice reports,Rumson PD,2026-03-02,,Open,A-1,", in: environment)
        #expect(result.created == 0 && result.duplicates == 1)
    }

    @Test("An archived request still counts as already there, and re-importing never unarchives or copies it")
    func archivedRequestIsStillADuplicate() throws {
        let environment = makeEnvironment()
        let context = environment.modelContainer.mainContext
        let existing = RecordsRequest(title: "Police reports")
        existing.confirmationNumber = "A-1"
        existing.archivedAt = .now
        context.insert(existing)
        try context.save()
        let result = try run("\(header)\nPolice reports,Rumson PD,2026-03-02,,Open,A-1,", in: environment)
        #expect(result.created == 0 && result.duplicates == 1)
        let all = try context.fetch(FetchDescriptor<RecordsRequest>())
        #expect(all.count == 1 && all[0].isArchived)
    }

    @Test("A sheet with an Archived date imports archived once, and a second import adds nothing")
    func archivedDateImportsOnce() throws {
        let environment = makeEnvironment()
        let context = environment.modelContainer.mainContext
        let csv = "Title,Agency,Filed Date,Confirmation #,Archived\nOld case,Rumson PD,2026-01-05,Q7,2026-02-01"
        let first = try run(csv, in: environment)
        #expect(first.created == 1)
        let second = try run(csv, in: environment)
        #expect(second.created == 0 && second.duplicates == 1)
        let all = try context.fetch(FetchDescriptor<RecordsRequest>())
        #expect(all.count == 1 && all[0].isArchived)
    }
}
