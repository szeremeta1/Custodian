//
//  RequestScreenWorkflowTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Request-screen behavior that lives in RequestWorkflowService:
//  duplication, follow-up dates set by hand, and removing notes, fees and
//  timeline entries.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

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

@Suite("Request screens: workflow")
@MainActor
struct RequestScreenWorkflowTests {
    let environment = makeTestEnvironment()
    var context: ModelContext { environment.modelContainer.mainContext }

    @Test("Duplicating a FOIA request keeps its fee category, expedited flag and method")
    func duplicateKeepsFOIAFacts() {
        let source = environment.workflow.createRequest(title: "FBI file", in: nil, agency: nil, context: context)
        source.lawID = FederalFOIA.lawID
        source.foiaFeeCategory = .newsMedia
        source.expeditedRequested = true
        source.submissionMethod = .portal

        let copy = environment.workflow.duplicate(source, context: context)

        #expect(copy.lawID == FederalFOIA.lawID)
        #expect(copy.foiaFeeCategory == .newsMedia)
        #expect(copy.expeditedRequested)
        #expect(copy.submissionMethod == .portal)
    }

    // MARK: Follow-up by hand

    @Test("Setting a follow-up date by hand stores the day and logs it")
    func followUpOverrideIsLogged() throws {
        let request = environment.workflow.createRequest(title: "Minutes", in: nil, agency: nil, context: context)
        let afternoon = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 15)))
        let before = request.eventList.count

        environment.workflow.setFollowUpOverride(request, to: afternoon, context: context)

        #expect(request.followUpOverrideAt == Calendar.current.startOfDay(for: afternoon))
        #expect(request.eventList.count == before + 1)
        #expect(request.eventsByDate.last?.title == "Follow-Up Date Set")

        environment.workflow.setFollowUpOverride(request, to: nil, context: context)
        #expect(request.followUpOverrideAt == nil)
        #expect(request.eventsByDate.last?.title == "Follow-Up Date Cleared")
    }

    @Test("A follow-up is due on its day and after, never before, never once resolved")
    func followUpDueIsOneRule() throws {
        let engine = environment.deadlineEngine
        let catalog = environment.statusCatalog
        let request = environment.workflow.createRequest(title: "Payroll", in: nil, agency: nil, context: context)
        environment.workflow.markSubmitted(request, on: .now, method: .email, context: context)
        let today = Calendar.current.startOfDay(for: .now)
        let tomorrow = try #require(Calendar.current.date(byAdding: .day, value: 1, to: today))
        let lateToday = try #require(Calendar.current.date(byAdding: .hour, value: 23, to: today))

        request.followUpOverrideAt = today
        #expect(engine.isFollowUpDue(for: request, statusCatalog: catalog, asOf: lateToday))
        #expect(engine.isFollowUpDue(for: request, statusCatalog: catalog, asOf: tomorrow))

        request.followUpOverrideAt = tomorrow
        #expect(!engine.isFollowUpDue(for: request, statusCatalog: catalog, asOf: lateToday))

        request.followUpOverrideAt = today
        environment.workflow.recordResponse(request, outcome: .complete, summary: "", context: context)
        #expect(!engine.isFollowUpDue(for: request, statusCatalog: catalog, asOf: tomorrow))
    }

    // MARK: Resolution date

    @Test("Moving to a custom closed status stamps the resolution date; reopening clears it")
    func customClosedStatusStampsCompletedAt() throws {
        context.insert(StatusDefinition(
            key: "settled-out-of-court", name: "Settled", colorHex: "#30D158",
            systemImage: "handshake", sortOrder: 99, isBuiltIn: false,
            isOpen: false, deadlineApplies: false
        ))
        try context.save()
        environment.statusCatalog.load(from: context)

        let request = environment.workflow.createRequest(title: "Settlement", in: nil, agency: nil, context: context)
        environment.workflow.markSubmitted(request, on: .now, method: .email, context: context)
        let settledOn = try #require(Calendar.current.date(byAdding: .day, value: -1, to: .now))

        environment.workflow.changeStatus(request, to: "settled-out-of-court", on: settledOn, context: context)
        #expect(request.completedAt == settledOn)

        environment.workflow.changeStatus(request, to: BuiltInStatus.awaitingResponse.rawValue, context: context)
        #expect(request.completedAt == nil)
    }

    @Test("A custom open status leaves the request unresolved")
    func customOpenStatusDoesNotStamp() throws {
        context.insert(StatusDefinition(
            key: "on-hold", name: "On Hold", colorHex: "#8E8E93",
            systemImage: "pause.circle", sortOrder: 98, isBuiltIn: false,
            isOpen: true, deadlineApplies: false
        ))
        try context.save()
        environment.statusCatalog.load(from: context)

        let request = environment.workflow.createRequest(title: "Hold", in: nil, agency: nil, context: context)
        environment.workflow.changeStatus(request, to: "on-hold", context: context)
        #expect(request.completedAt == nil)
    }

    // MARK: Removing notes, fees and timeline entries

    @Test("Deleting a note or fee removes only it, keeps its timeline entry, and marks the request edited")
    func deleteNoteAndFee() throws {
        let request = environment.workflow.createRequest(title: "Contracts", in: nil, agency: nil, context: context)
        let note = environment.workflow.addNote("Called the clerk", to: request, context: context)
        let fee = environment.workflow.addFee(amount: 12, kind: .charged, note: "", to: request, context: context)
        let events = request.eventList.count
        request.updatedAt = .distantPast

        environment.workflow.deleteNote(note, context: context)
        #expect(request.noteList.isEmpty)
        #expect(request.updatedAt > .distantPast)

        request.updatedAt = .distantPast
        environment.workflow.deleteFee(fee, context: context)
        #expect(request.feeList.isEmpty)
        #expect(request.updatedAt > .distantPast)
        #expect(request.eventList.count == events)
    }

    @Test("Deleting a timeline entry removes just that entry")
    func deleteTimelineEvent() throws {
        let request = environment.workflow.createRequest(title: "Body cam", in: nil, agency: nil, context: context)
        environment.workflow.addMilestone(title: "Called", detail: "", date: .now, to: request, context: context)
        let milestone = try #require(request.eventList.first { $0.title == "Called" })
        let before = request.eventList.count

        environment.workflow.deleteEvent(milestone, context: context)

        #expect(request.eventList.count == before - 1)
        #expect(!request.eventList.contains { $0.title == "Called" })
    }
}

@Suite("Request screens: tracking card")
@MainActor
struct TrackingCardTests {
    @Test("File references list each file once, in order, without blank lines")
    func fileReferencesAreDistinct() {
        let request = RecordsRequest(title: "Lot 12")
        request.fileReferences = "Hub/R-042/reply.pdf\n\nHub/R-042/reply.pdf\r\n  mail:1234  \nHub/R-042/"
        #expect(request.fileReferenceList == ["Hub/R-042/reply.pdf", "mail:1234", "Hub/R-042/"])
    }

    @Test("Related register rows drop blanks and repeats")
    func relatedIDsAreDistinct() {
        let request = RecordsRequest(title: "Lot 12")
        request.relatedRegisterIDs = "R-099\nR-099\n\nR-101\n"
        #expect(request.relatedRegisterIDList == ["R-099", "R-101"])
    }
}
