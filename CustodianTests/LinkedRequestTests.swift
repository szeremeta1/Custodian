//
//  LinkedRequestTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What schema V9 added to a request: links to other requests, the
//  release ledger and the contact log, through the workflow, the
//  assistant tools (with Undo) and export/import. Also where blank forms
//  go now that they live on agencies. All records are invented.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Linked requests")
@MainActor
struct LinkedRequestWorkflowTests {
    private let environment = makeImportEnvironment()
    private var context: ModelContext { environment.modelContainer.mainContext }
    private var workflow: RequestWorkflowService { environment.workflow }

    private func request(_ title: String) -> RecordsRequest {
        workflow.createRequest(title: title, in: nil, agency: nil, context: context)
    }

    @Test("A link reads one way from the later request and the other way from the earlier one")
    func readsFromBothEnds() throws {
        let original = request("Overtime 2025")
        let followUp = request("Overtime 2025, narrowed")
        let link = try workflow.linkRequests(followUp, to: original, kind: .narrowed, note: "Clerk asked for less", context: context)

        #expect(link.source === followUp)
        #expect(link.target === original)
        #expect(followUp.linkedRequests.map(\.label) == ["Narrowed version of"])
        #expect(followUp.linkedRequests.first?.other === original)
        #expect(original.linkedRequests.map(\.label) == ["Narrowed as"])
        #expect(original.linkedRequests.first?.other === followUp)
    }

    @Test("A request can't link to itself, and two requests carry one link whichever way it points")
    func refusals() throws {
        let first = request("Dispatch logs")
        let second = request("Dispatch logs, again")
        #expect(throws: RequestLinkError.sameRequest) {
            try workflow.linkRequests(first, to: first, kind: .related, context: context)
        }
        try workflow.linkRequests(second, to: first, kind: .resubmission, context: context)
        #expect(throws: RequestLinkError.alreadyLinked) {
            try workflow.linkRequests(second, to: first, kind: .related, context: context)
        }
        #expect(throws: RequestLinkError.alreadyLinked) {
            try workflow.linkRequests(first, to: second, kind: .related, context: context)
        }
        #expect(first.linkedRequests.count == 1)
    }

    @Test("Removing a link leaves both requests; deleting a request takes only its links")
    func removal() async throws {
        let first = request("Budget memo")
        let second = request("Budget memo appeal")
        let third = request("Budget memo, related")
        let link = try workflow.linkRequests(second, to: first, kind: .appeal, context: context)
        try workflow.linkRequests(third, to: first, kind: .related, context: context)

        workflow.removeLink(link, context: context)
        #expect(second.linkedRequests.isEmpty)
        #expect(first.linkedRequests.count == 1)

        await workflow.delete(third, context: context)
        let left = try context.fetch(FetchDescriptor<RecordsRequest>())
        #expect(left.count == 2)
        #expect(first.linkedRequests.isEmpty)
        #expect(try context.fetch(FetchDescriptor<RequestLink>()).isEmpty)
    }
}

@Suite("Release ledger and contact log")
@MainActor
struct ReleaseLedgerTests {
    private let environment = makeImportEnvironment()
    private var context: ModelContext { environment.modelContainer.mainContext }
    private var workflow: RequestWorkflowService { environment.workflow }

    @Test("Releases add up, and each is noted on the timeline")
    func totals() throws {
        let request = workflow.createRequest(title: "Body cameras", in: nil, agency: nil, context: context)
        try workflow.recordRelease(pagesReleasedInFull: 200, pagesReleasedInPart: 100, pagesWithheld: 12, to: request, context: context)
        let second = try workflow.recordRelease(pagesReleasedInFull: 0, pagesReleasedInPart: 0, pagesWithheld: 88, to: request, context: context)

        let totals = request.releaseTotals
        #expect(totals.releasedInFull == 200)
        #expect(totals.releasedInPart == 100)
        #expect(totals.withheld == 100)
        #expect(totals.pageCount == 400)
        #expect(totals.withheldShare == 0.25)
        #expect(request.eventList.filter { $0.kind == .releaseRecorded }.count == 2)

        try workflow.updateRelease(second, receivedOn: second.receivedOn, pagesReleasedInFull: 80, pagesReleasedInPart: 0,
                                   pagesWithheld: 8, note: "Recount", context: context)
        #expect(request.releaseTotals.pageCount == 400)
        #expect(request.releaseTotals.withheld == 20)

        workflow.deleteRelease(second, context: context)
        #expect(request.releaseTotals.pageCount == 312)
    }

    @Test("A release needs at least one page, and none below zero")
    func validation() {
        let request = workflow.createRequest(title: "Body cameras", in: nil, agency: nil, context: context)
        #expect(throws: ReleaseEntryError.noPages) {
            try workflow.recordRelease(pagesReleasedInFull: 0, pagesReleasedInPart: 0, pagesWithheld: 0, to: request, context: context)
        }
        #expect(throws: ReleaseEntryError.negativePages) {
            try workflow.recordRelease(pagesReleasedInFull: 5, pagesReleasedInPart: -1, pagesWithheld: 0, to: request, context: context)
        }
        #expect(request.releaseList.isEmpty)
        #expect(ReleaseTotals().summary == "No pages recorded")
        #expect(ReleaseTotals().withheldShare == nil)
    }

    @Test("A logged contact names who and what was promised")
    func contactWording() {
        #expect(RequestWorkflowService.contactTitle(method: .phone, person: " Jane Clerk ") == "Phone call with Jane Clerk")
        #expect(RequestWorkflowService.contactTitle(method: .portal, person: "") == "Portal message")
        #expect(RequestWorkflowService.contactDetail(summary: "Asked about status.", promised: "Records by Friday")
                == "Asked about status.\nPromised: Records by Friday")
        #expect(RequestWorkflowService.contactDetail(summary: "Left a voicemail.", promised: " ") == "Left a voicemail.")
    }

    @Test("A logged contact is a sealed timeline entry, and the timeline still verifies")
    func contactIsSealed() async throws {
        let request = workflow.createRequest(title: "Body cameras", in: nil, agency: nil, context: context)
        workflow.logContact(request, method: .phone, person: "Jane Clerk", summary: "Says the records are with counsel.",
                            promised: "A reply by the 14th", context: context)

        let entry = try #require(request.eventList.first { $0.kind == .contactLogged })
        #expect(entry.title == "Phone call with Jane Clerk")
        #expect(entry.detail.contains("Promised: A reply by the 14th"))
        #expect(!entry.seal.isEmpty)
        #expect(TimelineSealer.report(for: request).isIntact)
        let report = await environment.integrity.verify(request: request, context: context)
        #expect(report.isClean)
    }
}

@Suite("Blank forms on agencies")
@MainActor
struct AgencyFormsTests {
    private let environment = makeImportEnvironment()
    private var context: ModelContext { environment.modelContainer.mainContext }

    private func form(_ name: String, municipality: String, county: String = "") -> FormTemplate {
        let form = FormTemplate(name: name)
        form.municipality = municipality
        form.county = county
        context.insert(form)
        return form
    }

    @Test("A form goes to the only agency in its municipality, and stays put when none or several fit")
    func placement() throws {
        let maplewood = Agency(name: "Township of Maplewood", municipality: "Maplewood", county: "Essex")
        let springfieldUnion = Agency(name: "Township of Springfield", municipality: "Springfield", county: "Union")
        let springfieldBurlington = Agency(name: "Springfield Township", municipality: "Springfield", county: "Burlington")
        [maplewood, springfieldUnion, springfieldBurlington].forEach(context.insert)

        let clear = form("OPRA form", municipality: " maplewood ")
        let twoHomes = form("Springfield form", municipality: "Springfield")
        let byCounty = form("Springfield form (Union)", municipality: "Springfield", county: "Union")
        let noHome = form("Trenton form", municipality: "Trenton")
        let noPlace = form("Generic certification", municipality: "")
        let alreadyPlaced = form("Kept where it is", municipality: "Maplewood")
        alreadyPlaced.agency = springfieldUnion

        #expect(AgencyForms.placeUnassignedForms(in: context) == 2)
        #expect(clear.agency === maplewood)
        #expect(byCounty.agency === springfieldUnion)
        #expect(twoHomes.agency == nil)
        #expect(noHome.agency == nil)
        #expect(noPlace.agency == nil)
        #expect(alreadyPlaced.agency === springfieldUnion)

        // Running it again changes nothing, and no form is ever removed.
        #expect(AgencyForms.placeUnassignedForms(in: context) == 0)
        #expect(try context.fetch(FetchDescriptor<FormTemplate>()).count == 6)
        #expect(maplewood.formList.map(\.name) == ["OPRA form"])
    }
}

@Suite("Links and page counts: export and import")
@MainActor
struct LinkExportTests {
    @Test("Link cells read back, whatever else is in them")
    func linkCells() {
        let first = UUID()
        let second = UUID()
        let text = RequestLinkExport.text(for: [(kind: RequestLinkKind.followUp, uid: first), (kind: RequestLinkKind.sameRequest, uid: second)])
        #expect(text == "follow-up:\(first.uuidString); same-request:\(second.uuidString)")
        let read = RequestLinkExport.links(in: text + "; nonsense; odd-kind:\(first.uuidString)")
        #expect(read.map(\.kind) == [.followUp, .sameRequest, .related])
        #expect(read.map(\.uid) == [first, second, first])
        #expect(RequestLinkExport.links(in: "").isEmpty)
    }

    @Test("A CSV export re-imports page totals and links, and reverting the import takes them back")
    func roundTrip() async throws {
        let source = makeImportEnvironment()
        let sourceContext = source.modelContainer.mainContext
        let original = source.workflow.createRequest(title: "Overtime 2025", in: nil, agency: nil, context: sourceContext)
        let followUp = source.workflow.createRequest(title: "Overtime 2025, narrowed", in: nil, agency: nil, context: sourceContext)
        try source.workflow.linkRequests(followUp, to: original, kind: .narrowed, context: sourceContext)
        try source.workflow.recordRelease(pagesReleasedInFull: 1200, pagesReleasedInPart: 30, pagesWithheld: 4, to: original, context: sourceContext)

        // The follow-up comes first, so its link names a row further down.
        let csv = ExportService.csvData([followUp, original], statusCatalog: source.statusCatalog)

        let destination = makeImportEnvironment()
        let destinationContext = destination.modelContainer.mainContext
        let preview = try ImportService.preview(csvData: csv)
        let mapping = ImportService.guessMapping(headers: preview.headers)
        for field in [ImportField.pagesInFull, .pagesInPart, .pagesWithheld, .linkedRequests] {
            #expect(mapping.columns[field] != nil, "\(field.rawValue) did not auto-map")
        }
        let outcome = ImportService.importThroughEngine(preview: preview, mapping: mapping, environment: destination, context: destinationContext)
        #expect(outcome.created == 2)

        let imported = try destinationContext.fetch(FetchDescriptor<RecordsRequest>())
        let landedOriginal = try #require(imported.first { $0.uid == original.uid })
        let landedFollowUp = try #require(imported.first { $0.uid == followUp.uid })
        #expect(landedOriginal.releaseTotals.releasedInFull == 1200)
        #expect(landedOriginal.releaseTotals.releasedInPart == 30)
        #expect(landedOriginal.releaseTotals.withheld == 4)
        #expect(landedFollowUp.releaseList.isEmpty)
        #expect(landedFollowUp.linkedRequests.map(\.label) == ["Narrowed version of"])
        #expect(landedFollowUp.linkedRequests.first?.other === landedOriginal)

        let batch = try #require(try destinationContext.fetch(FetchDescriptor<ImportBatch>()).first)
        await destination.importEngine.revert(batch, context: destinationContext)
        #expect(try destinationContext.fetch(FetchDescriptor<RecordsRequest>()).isEmpty)
        #expect(try destinationContext.fetch(FetchDescriptor<RequestLink>()).isEmpty)
        #expect(try destinationContext.fetch(FetchDescriptor<ReleaseEntry>()).isEmpty)
    }
}

@Suite("Assistants: links, releases and contacts")
@MainActor
struct AssistantLinkToolTests {
    @Test("link_requests links, get_request shows it from both ends, and Undo takes it back")
    func linkAndUndo() async throws {
        let fixture = AssistantFixture()
        let link = await fixture.call("link_requests", ["request": fixture.freshID, "to": fixture.overdueID, "kind": "follow-up"])
        #expect(!link.isError)
        #expect(fixture.fresh.linkedRequests.map(\.label) == ["Follow-up of"])

        let detail = await fixture.call("get_request", ["request": fixture.overdueID])
        #expect(detail["linked_requests"]?[0]?["reads"]?.stringValue == "Followed up by")

        let again = await fixture.call("link_requests", ["request": fixture.overdueID, "to": fixture.freshID])
        #expect(again.isError)

        try await fixture.hub.undo(try fixture.activityID(link))
        #expect(fixture.fresh.linkedRequests.isEmpty)
        #expect(fixture.overdue.linkedRequests.isEmpty)
    }

    @Test("unlink_requests removes a link from either end, and Undo brings it back")
    func unlinkAndUndo() async throws {
        let fixture = AssistantFixture()
        let link = await fixture.call("link_requests", ["request": fixture.freshID, "to": fixture.overdueID, "kind": "appeal", "note": "GRC complaint"])
        let linkID = try #require(link["link_id"]?.stringValue)

        let remove = await fixture.call("unlink_requests", ["request": fixture.overdueID, "link": .string(linkID)])
        #expect(!remove.isError)
        #expect(fixture.fresh.linkedRequests.isEmpty)

        try await fixture.hub.undo(try fixture.activityID(remove))
        let restored = try #require(fixture.fresh.linkedRequests.first)
        #expect(restored.isOutgoing)
        #expect(restored.other === fixture.overdue)
        #expect(restored.link.kind == .appeal)
        #expect(restored.link.note == "GRC complaint")
    }

    @Test("record_release, update_release and remove_release keep the ledger, each with Undo")
    func releases() async throws {
        let fixture = AssistantFixture()
        let empty = await fixture.call("record_release", ["request": fixture.overdueID, "note": "Nothing"])
        #expect(empty.isError)

        let record = await fixture.call("record_release", ["request": fixture.overdueID, "pages_in_full": 40, "pages_withheld": 10])
        #expect(!record.isError)
        let releaseID = try #require(record["release_id"]?.stringValue)
        #expect(record["releases"]?["pages"]?.numberValue == 50)
        #expect(fixture.overdue.releaseTotals.withheld == 10)

        let update = await fixture.call("update_release", ["release": .string(releaseID), "pages_withheld": 2, "note": "Recount"])
        #expect(!update.isError)
        #expect(fixture.overdue.releaseTotals.withheld == 2)
        #expect(fixture.overdue.releaseTotals.releasedInFull == 40)
        try await fixture.hub.undo(try fixture.activityID(update))
        #expect(fixture.overdue.releaseTotals.withheld == 10)
        #expect(fixture.overdue.releaseList.first?.note == "")

        let remove = await fixture.call("remove_release", ["release": .string(releaseID)])
        #expect(!remove.isError)
        #expect(fixture.overdue.releaseList.isEmpty)
        try await fixture.hub.undo(try fixture.activityID(remove))
        #expect(fixture.overdue.releaseTotals.pageCount == 50)
    }

    @Test("Undoing record_release takes the ledger line back")
    func recordReleaseUndo() async throws {
        let fixture = AssistantFixture()
        let record = await fixture.call("record_release", ["request": fixture.overdueID, "pages_in_part": 7])
        #expect(fixture.overdue.releaseList.count == 1)
        try await fixture.hub.undo(try fixture.activityID(record))
        #expect(fixture.overdue.releaseList.isEmpty)
    }

    @Test("log_contact writes a timeline entry")
    func logContact() async throws {
        let fixture = AssistantFixture()
        let result = await fixture.call("log_contact", [
            "request": fixture.overdueID, "method": "phone", "person": "Jane Clerk",
            "summary": "Said the minutes are being redacted.", "promised": "Release by Friday",
        ])
        #expect(!result.isError)
        let entry = try #require(fixture.overdue.eventList.first { $0.kind == .contactLogged })
        #expect(entry.title == "Phone call with Jane Clerk")
        #expect(entry.detail == "Said the minutes are being redacted.\nPromised: Release by Friday")
    }

    @Test("log_follow_up records the chase and the next date; the overdue request shows as chased, waiting")
    func logFollowUp() async throws {
        let fixture = AssistantFixture()
        let before = await fixture.call("get_request", ["request": fixture.overdueID])
        #expect(before["deadline"]?["state"]?.stringValue == "overdue")

        let result = await fixture.call("log_follow_up", [
            "request": fixture.overdueID, "channel": "email", "date": "2026-11-16",
            "summary": "Asked for the minutes or a date.", "next_follow_up": "2026-11-23",
        ])
        #expect(!result.isError)
        #expect(result["next_follow_up"]?.stringValue == "2026-11-23")
        #expect(fixture.overdue.eventList.contains { $0.kind == .followUpSent })
        let deadline = result["request"]?["deadline"]
        #expect(deadline?["state"]?.stringValue == "chased_waiting")
        #expect(deadline?["waiting_until"]?.stringValue == "2026-11-23")
        #expect(deadline?["past_due"]?.boolValue == true)
        #expect(deadline?["overdue"]?.boolValue == false)

        let dashboard = await fixture.call("get_dashboard", [:])
        #expect(dashboard["overdue_count"]?.numberValue == 0)

        let early = await fixture.call("log_follow_up", ["request": fixture.overdueID, "date": "2026-11-16", "next_follow_up": "2026-11-16"])
        #expect(early.isError)
    }

    @Test("update_form renames a form and moves it between agencies, and Undo moves it back")
    func updateForm() async throws {
        let fixture = AssistantFixture()
        let form = FormTemplate(name: "OPRA form")
        fixture.context.insert(form)
        form.agency = fixture.borough
        try fixture.context.save()

        let list = await fixture.call("list_forms", [:])
        let formID = try #require(list["forms"]?[0]?["id"]?.stringValue)
        let update = await fixture.call("update_form", ["form": .string(formID), "name": "Records request form", "agency": .string(fixture.sheriff.name)])
        #expect(!update.isError)
        #expect(form.name == "Records request form")
        #expect(form.agency === fixture.sheriff)

        try await fixture.hub.undo(try fixture.activityID(update))
        #expect(form.name == "OPRA form")
        #expect(form.agency === fixture.borough)

        let clear = await fixture.call("update_form", ["form": .string(formID), "agency": .null])
        #expect(!clear.isError)
        #expect(form.agency == nil)
    }
}
