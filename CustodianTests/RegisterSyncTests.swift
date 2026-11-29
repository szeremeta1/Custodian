//
//  RegisterSyncTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Syncing the records register into the library: idempotent by R-number,
//  adoption of requests that were entered by hand before the register
//  existed, user edits winning over later syncs, replies landing on the
//  timeline once, and statutory clocks per law.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

private let calendar = Calendar(identifier: .gregorian)

private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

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

@Suite("Register sync")
@MainActor
struct RegisterSyncTests {
    private func service(_ environment: AppEnvironment) -> RegisterSyncService {
        RegisterSyncService(
            deadlineEngine: DeadlineEngine(lawRegistry: .standard(), calendar: calendar),
            statusCatalog: environment.statusCatalog,
            calendar: calendar
        )
    }

    private func entries() throws -> [RegisterEntry] {
        try RecordsRegister.parse(csv: registerFixtureCSV, calendar: calendar)
    }

    private func requests(_ context: ModelContext) throws -> [RecordsRequest] {
        try context.fetch(FetchDescriptor<RecordsRequest>())
    }

    @Test("First sync creates one request per row with register fields filled")
    func createsRequests() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let report = service(environment).sync(try entries(), context: context, now: date(2026, 11, 29))
        #expect(report.created.count == 8)
        #expect(report.adoptions.isEmpty)

        let all = try requests(context)
        #expect(all.count == 8)
        let maple = try #require(all.first { $0.registerID == "R-087" })
        #expect(maple.title == "Tax agreements, Tax Court settlement, consultant contracts, tax ledger")
        #expect(maple.lawID == NewJerseyOPRA.lawID)
        #expect(maple.confirmationNumber == "653-2026")
        #expect(maple.submissionMethod == .email)
        #expect(maple.recipient == "clerk@mapletwpnj.gov")
        #expect(maple.statusKey == BuiltInStatus.completed.rawValue)
        #expect(maple.statutoryDueAt == date(2026, 12, 1))
        #expect(maple.lastReplyAt == date(2026, 11, 20))
        #expect(maple.agency?.name == "Maple Township Clerk / Tax Collector")
        #expect(maple.workspace?.name == "KXYZ")
        #expect(maple.topic == "KXYZ")

        let gsa = try #require(all.first { $0.registerID == "R-201" })
        #expect(gsa.lawID == FederalFOIA.lawID)
        #expect(gsa.statutoryDueAt == date(2026, 12, 28))
        #expect(gsa.statusKey == BuiltInStatus.acknowledged.rawValue)

        let commission = try #require(all.first { $0.registerID == "R-101" })
        #expect(commission.lawID == RecordsRegister.otherLawID)
        #expect(commission.statutoryDueAt == nil)
        #expect(commission.agencyStatedDueAt == date(2026, 12, 17))

        let faa = try #require(all.first { $0.registerID == "R-004" })
        #expect(faa.fileReferences.contains("Investigations/Sample Story - KXYZ/Records/FAA FOIA 2025-01234 (released Aug 2025)/"))
        let followUp = try #require(all.first { $0.registerID == "R-089" })
        #expect(followUp.relatedRegisterIDs == "R-004")
        #expect(followUp.requestKindRaw == "follow-up")

        // Imported history reads in order: created → submitted → reply.
        let kinds = maple.eventsByDate.map(\.kind)
        #expect(kinds.first == .created)
        #expect(kinds.contains(.submitted))
        #expect(kinds.contains(.responseReceived))
    }

    @Test("A second sync of the same register changes nothing")
    func isIdempotent() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let sync = service(environment)

        _ = sync.sync(try entries(), context: context, now: date(2026, 11, 29))
        let eventCount = try context.fetch(FetchDescriptor<TimelineEvent>()).count
        let agencyCount = try context.fetch(FetchDescriptor<Agency>()).count
        let workspaceCount = try context.fetch(FetchDescriptor<Workspace>()).count

        let second = sync.sync(try entries(), context: context, now: date(2026, 11, 30))
        #expect(second.created.isEmpty)
        #expect(second.updated.isEmpty)
        #expect(second.unchanged.count == 8)
        #expect(try requests(context).count == 8)
        #expect(try context.fetch(FetchDescriptor<TimelineEvent>()).count == eventCount)
        #expect(try context.fetch(FetchDescriptor<Agency>()).count == agencyCount)
        #expect(try context.fetch(FetchDescriptor<Workspace>()).count == workspaceCount)
    }

    @Test("New register rows sync in later; changed rows update in place")
    func picksUpNewAndChangedRows() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let sync = service(environment)

        let initial = try entries()
        _ = sync.sync(Array(initial.prefix(5)), context: context, now: date(2026, 11, 29))
        #expect(try requests(context).count == 5)

        var later = initial
        let index = try #require(later.firstIndex { $0.id == "R-089" })
        later[index].statusText = "Closed 15 Dec 2026 (records released)"
        later[index].replyDate = date(2026, 12, 15)
        let report = sync.sync(later, context: context, now: date(2026, 12, 16))
        #expect(report.created.sorted() == ["R-151", "R-191", "R-201"])
        #expect(report.updated == ["R-089"])

        let faa = try #require(try requests(context).first { $0.registerID == "R-089" })
        #expect(faa.statusKey == BuiltInStatus.completed.rawValue)
        #expect(faa.lastReplyAt == date(2026, 12, 15))
        #expect(faa.registerStatusNote == "Closed 15 Dec 2026 (records released)")
        // The new reply is on the timeline exactly once.
        #expect(faa.eventList.filter { $0.kind == .responseReceived }.count == 2)
    }

    @Test("A status changed in Custodian is not overwritten by the register")
    func userStatusWins() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let sync = service(environment)

        _ = sync.sync(try entries(), context: context, now: date(2026, 11, 29))
        let gsa = try #require(try requests(context).first { $0.registerID == "R-201" })
        gsa.statusKey = BuiltInStatus.extensionGranted.rawValue

        var later = try entries()
        let index = try #require(later.firstIndex { $0.id == "R-201" })
        later[index].statusText = "Closed (records released)"
        _ = sync.sync(later, context: context, now: date(2026, 12, 1))

        #expect(gsa.statusKey == BuiltInStatus.extensionGranted.rawValue)
        #expect(gsa.registerStatusNote == "Closed (records released)")
    }

    @Test("Hand-entered requests are adopted by receipt number or by subject, never duplicated; a hand-entered outcome stays, an open status takes the register's news")
    func adoptsExistingRequests() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let mapleAgency = Agency(name: "Township of Maple")
        mapleAgency.municipality = "Maple"
        context.insert(mapleAgency)
        let byReceipt = RecordsRequest(title: "Tax agreements (hand entered)", agency: mapleAgency)
        byReceipt.confirmationNumber = "653-2026"
        byReceipt.submittedAt = date(2026, 11, 19)
        byReceipt.statusKey = BuiltInStatus.withdrawn.rawValue
        context.insert(byReceipt)

        let harborPoint = Agency(name: "Borough of Harbor Point")
        harborPoint.municipality = "Harbor Point"
        context.insert(harborPoint)
        let bySubject = RecordsRequest(title: "Harbor Point Police Department records, July 3, 2026", agency: harborPoint)
        bySubject.statusKey = BuiltInStatus.submitted.rawValue
        bySubject.submittedAt = date(2026, 7, 5)
        bySubject.submissionMethod = .email
        context.insert(bySubject)

        // Same town and window, different subject and channel: must stay put.
        let flock = RecordsRequest(title: "ALPR Camera Records – Harbor Point", agency: harborPoint)
        flock.submittedAt = date(2026, 7, 4)
        flock.submissionMethod = .fax
        context.insert(flock)

        let unrelated = RecordsRequest(title: "Initial Request - Sample 061326")
        unrelated.municipality = "Lakeview"
        unrelated.submittedAt = date(2026, 6, 14)
        context.insert(unrelated)
        try context.save()

        let report = service(environment).sync(try entries(), context: context, now: date(2026, 11, 29))
        #expect(Set(report.adoptions.map(\.registerID)) == ["R-087", "R-019"])
        #expect(report.created.count == 6)
        #expect(Set(report.unregisteredTitles) == [
            "ALPR Camera Records – Harbor Point",
            "Initial Request - Sample 061326",
        ])

        #expect(byReceipt.registerID == "R-087")
        // Adoption fills register fields but keeps what was entered by hand.
        #expect(byReceipt.title == "Tax agreements (hand entered)")
        #expect(byReceipt.statusKey == BuiltInStatus.withdrawn.rawValue)
        #expect(byReceipt.agency === mapleAgency)
        #expect(byReceipt.recipient == "clerk@mapletwpnj.gov")
        #expect(bySubject.registerID == "R-019")
        // Still open in Custodian; the register knows it was answered since.
        #expect(bySubject.statusKey == BuiltInStatus.completed.rawValue)
        #expect(bySubject.lastReplyAt == date(2026, 7, 28))
        #expect(flock.registerID.isEmpty)
        #expect(unrelated.registerID.isEmpty)
        #expect(try requests(context).count == 10)

        // And a re-sync keeps the adoption stable.
        let again = service(environment).sync(try entries(), context: context, now: date(2026, 11, 30))
        #expect(again.created.isEmpty)
        #expect(again.adoptions.isEmpty)
    }

    @Test("Follow-up dates come from the request's clock")
    func followUpDates() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)
        _ = service(environment).sync(try entries(), context: context, now: date(2026, 11, 29))
        let all = try requests(context)

        let gsa = try #require(all.first { $0.registerID == "R-201" })
        #expect(engine.followUpDate(for: gsa, statusCatalog: environment.statusCatalog) == date(2026, 12, 29))

        let archive = try #require(all.first { $0.registerID == "R-191" })
        #expect(engine.followUpDate(for: archive, statusCatalog: environment.statusCatalog) == date(2026, 12, 23))

        let closed = try #require(all.first { $0.registerID == "R-004" })
        #expect(engine.followUpDate(for: closed, statusCatalog: environment.statusCatalog) == nil)
    }
}
