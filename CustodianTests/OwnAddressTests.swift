//
//  OwnAddressTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Which mail is the user's own: the requester email plus "other
//  addresses that are mine", matched as whole addresses (never as a piece
//  of one), at every place a message is filed, and the action that
//  recomputes direction on mail already in the library, with its Undo.
//  All addresses are invented.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

// MARK: - The rule

@Suite("Own addresses: the direction rule")
struct MailDirectionTests {
    private let own = ["jordan@requester.example", "jordan.work@school.example"]

    @Test("Mail from the requester or from another of their addresses is outgoing")
    func ownAddresses() {
        #expect(MailDirection.of(sender: "jordan@requester.example", own: own) == .outgoing)
        #expect(MailDirection.of(sender: "Jordan Sample <jordan.work@school.example>", own: own) == .outgoing)
        #expect(MailDirection.of(sender: "\"Sample, Jordan\" <JORDAN@Requester.Example>", own: own) == .outgoing)
    }

    @Test("Mail from anyone else is incoming")
    func everyoneElse() {
        #expect(MailDirection.of(sender: "Pat Clerk <clerk@sampleton.example>", own: own) == .incoming)
        #expect(MailDirection.of(sender: "", own: own) == .incoming)
    }

    @Test("An address is matched whole, never as a substring")
    func exactNotContains() {
        // The old rule was "sender contains requester email".
        #expect(MailDirection.of(sender: "notjordan@requester.example", own: own) == .incoming)
        #expect(MailDirection.of(sender: "jordan@requester.example.agency.example", own: own) == .incoming)
        #expect(MailDirection.of(sender: "xjordan@requester.example", own: ["jordan@requester.example"]) == .incoming)
        #expect(MailDirection.of(sender: "jordan@requester.examples", own: own) == .incoming)
        // A short address of the user's is not part of a longer one.
        #expect(MailDirection.of(sender: "hal@school.example", own: ["al@school.example"]) == .incoming)
    }

    @Test("An address in the display name doesn't make mail outgoing")
    func displayNameTrick() {
        #expect(MailDirection.of(sender: "\"jordan@requester.example\" <records@agency.example>", own: own) == .incoming)
    }

    @Test("No addresses of their own means everything is incoming, and blanks match nothing")
    func emptyLists() {
        #expect(MailDirection.of(sender: "jordan@requester.example", own: []) == .incoming)
        #expect(MailDirection.of(sender: "jordan@requester.example", own: ["", "  "]) == .incoming)
        #expect(MailDirection.of(sender: "", own: [""]) == .incoming)
    }
}

// MARK: - The setting

@Suite("Own addresses: the setting")
@MainActor
struct OwnAddressSettingTests {
    private func store() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "OwnAddressSettingTests-\(UUID().uuidString)"))
    }

    @Test("It starts empty for everyone and is remembered")
    func persists() throws {
        let store = try store()
        let settings = AppSettings(store: store)
        #expect(settings.otherOwnAddresses.isEmpty)
        settings.otherOwnAddresses = ["jordan.work@school.example"]
        #expect(AppSettings(store: store).otherOwnAddresses == ["jordan.work@school.example"])
    }

    @Test("Adding tidies the list: lower case, no blanks, no repeats, no requester email, only addresses")
    func tidy() throws {
        let settings = AppSettings(store: try store())
        settings.requesterEmail = "jordan@requester.example"
        #expect(settings.addOtherOwnAddress("  Jordan.Work@School.Example "))
        #expect(!settings.addOtherOwnAddress("jordan.work@school.example"))
        #expect(!settings.addOtherOwnAddress("jordan@requester.example"))
        #expect(!settings.addOtherOwnAddress("not an address"))
        #expect(!settings.addOtherOwnAddress(""))
        #expect(settings.otherOwnAddresses == ["jordan.work@school.example"])
        #expect(settings.ownAddresses == ["jordan@requester.example", "jordan.work@school.example"])
    }

    @Test("A list set from text accepts commas, semicolons and new lines")
    func parsesText() {
        #expect(AppSettings.ownAddressList(from: "a@x.example, B@x.example;c@x.example\nA@x.example") ==
                ["a@x.example", "b@x.example", "c@x.example"])
        #expect(AppSettings.ownAddressList(from: "  ").isEmpty)
    }

    @Test("Direction comes from the requester email plus the list")
    func settingsDirection() throws {
        let settings = AppSettings(store: try store())
        settings.requesterEmail = "jordan@requester.example"
        settings.otherOwnAddresses = ["jordan.work@school.example"]
        #expect(settings.direction(ofSender: "Jordan <jordan@requester.example>") == .outgoing)
        #expect(settings.direction(ofSender: "jordan.work@school.example") == .outgoing)
        #expect(settings.direction(ofSender: "clerk@sampleton.example") == .incoming)
    }

    @Test("A backup carries the list, and an older backup leaves it alone")
    func backup() throws {
        let source = AppSettings(store: try store())
        source.otherOwnAddresses = ["jordan.work@school.example"]
        let encoded = try JSONEncoder().encode(SettingsSnapshot.capture(from: source))
        let target = AppSettings(store: try store())
        try JSONDecoder().decode(SettingsSnapshot.self, from: encoded).apply(to: target)
        #expect(target.otherOwnAddresses == ["jordan.work@school.example"])

        let older = AppSettings(store: try store())
        older.otherOwnAddresses = ["keep@school.example"]
        try JSONDecoder().decode(SettingsSnapshot.self, from: Data("{\"requesterName\":\"Jordan\"}".utf8)).apply(to: older)
        #expect(older.otherOwnAddresses == ["keep@school.example"])
    }

    @Test("An assistant can read and change it as text, and it is undoable")
    func assistantSetting() async throws {
        let fixture = AssistantFixture()
        let result = await fixture.call("update_settings", ["other_addresses": "Jordan.Work@School.example, vesper@requester.example"])
        #expect(!result.isError)
        #expect(fixture.environment.settings.otherOwnAddresses == ["jordan.work@school.example", "vesper@requester.example"])
        let read = await fixture.call("get_settings")
        #expect(read["settings"]?["other_addresses"]?.stringValue == "jordan.work@school.example, vesper@requester.example")
        try await fixture.hub.undo(try fixture.activityID(result))
        #expect(fixture.environment.settings.otherOwnAddresses.isEmpty)
    }
}

// MARK: - Where mail is filed

@Suite("Own addresses: filing mail")
@MainActor
struct OwnAddressFilingTests {
    private func rawEmail(from: String, id: String) -> Data {
        testEmail(subject: "Re: Records", from: from, messageID: id)
    }

    @Test("linkEmail files mail from any of the user's addresses as sent, and sent mail is not a reply")
    func linkEmail() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        environment.settings.requesterEmail = "jordan@requester.example"
        environment.settings.otherOwnAddresses = ["jordan.work@school.example"]
        let request = environment.workflow.createRequest(title: "Minutes", in: nil, agency: nil, context: context)
        environment.workflow.markSubmitted(request, on: .now.addingTimeInterval(-86_400 * 30), method: .email, confirmationNumber: "", context: context)

        let sent = await environment.workflow.linkEmail(data: rawEmail(from: "Jordan <jordan.work@school.example>", id: "s1@x.example"), fileName: "s1.eml", to: request, context: context)
        #expect(sent?.direction == .outgoing)
        #expect(request.lastReplyAt == nil)
        let lookalike = await environment.workflow.linkEmail(data: rawEmail(from: "notjordan@requester.example", id: "s2@x.example"), fileName: "s2.eml", to: request, context: context)
        #expect(lookalike?.direction == .incoming)
    }

    @Test("Importing documents files mail from the user's other addresses as sent")
    func importEngine() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        environment.settings.requesterEmail = "jordan@requester.example"
        environment.settings.otherOwnAddresses = ["vesper@requester.example"]
        let request = environment.workflow.createRequest(title: "Budget", in: nil, agency: nil, context: context)
        request.confirmationNumber = "W123456"
        try context.save()

        let folder = try ScratchFolder()
        try folder.write("sent.eml", testEmail(subject: "Re: W123456", from: "Vesper <vesper@requester.example>", messageID: "o1@x.example"))
        try folder.write("got.eml", testEmail(subject: "Re: W123456", from: "Clerk <clerk@agency.example>", messageID: "o2@x.example"))
        let progress = DocumentImportProgress()
        let plan = try #require(await environment.importEngine.planDocuments(
            [folder.url], options: DocumentImportOptions(readScans: false), progress: progress, context: context
        ))
        _ = await environment.importEngine.importDocuments(
            plan: plan, decisions: .init(), options: .init(readScans: false), progress: progress, context: context
        )
        let bySubjectSender = Dictionary(request.emailList.map { ($0.sender, $0.direction) }) { first, _ in first }
        #expect(bySubjectSender["Vesper <vesper@requester.example>"] == .outgoing)
        #expect(bySubjectSender["Clerk <clerk@agency.example>"] == .incoming)
    }

    @Test("file_correspondence refuses to record a reply from one of the user's other addresses")
    func assistantFiling() async throws {
        let fixture = AssistantFixture()
        fixture.environment.settings.requesterEmail = "jordan@requester.example"
        fixture.environment.settings.otherOwnAddresses = ["vesper@requester.example"]
        let message = "Message-ID: <o3@x.example>\r\nFrom: Vesper <vesper@requester.example>\r\nTo: clerk@sampleton.example\r\nSubject: Question\r\nDate: Fri, 13 Nov 2026 10:00:00 -0500\r\n\r\nHello.\r\n"
        let result = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": .string(message), "reply_kind": "acknowledgement"])
        #expect(result.isError)
        let filed = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": .string(message)])
        #expect(!filed.isError)
        #expect(fixture.overdue.emailList.first?.direction == .outgoing)
    }
}

// MARK: - Recomputing direction on mail already filed

@Suite("Own addresses: recompute direction")
@MainActor
struct RecomputeDirectionTests {
    private let environment: AppEnvironment
    private var context: ModelContext { environment.modelContainer.mainContext }
    private let undoManager = UndoManager()

    init() {
        environment = makeImportEnvironment()
        environment.settings.requesterEmail = "jordan@requester.example"
        environment.settings.otherOwnAddresses = ["vesper@requester.example", "jordan.work@school.example"]
        environment.modelContainer.mainContext.undoManager = undoManager
    }

    /// Files mail the way it was filed before the setting existed: every
    /// message from an unknown sender incoming.
    private func file(_ sender: String, _ direction: EmailDirection, on request: RecordsRequest) -> EmailMessage {
        let email = EmailMessage(subject: "Re: Records", sender: sender, recipients: "clerk@agency.example")
        email.direction = direction
        email.request = request
        context.insert(email)
        return email
    }

    private func makeRequest(_ title: String) -> RecordsRequest {
        environment.workflow.createRequest(title: title, in: nil, agency: nil, context: context)
    }

    /// Closes the open undo group, as the end of a click does in the app.
    private nonisolated func turnRunLoop() {
        RunLoop.main.run(until: .now + 0.05)
    }

    @Test("Mail from the user's addresses becomes outgoing; mail from others stays incoming")
    func recomputes() throws {
        let request = makeRequest("Minutes")
        let fromVesper = file("Vesper <vesper@requester.example>", .incoming, on: request)
        let fromSchool = file("jordan.work@school.example", .incoming, on: request)
        let fromAgency = file("clerk@agency.example", .incoming, on: request)
        let lookalike = file("notjordan@requester.example", .incoming, on: request)
        try context.save()

        let changes = environment.workflow.recomputeEmailDirections(in: [request], context: context)
        #expect(Set(changes.map(\.email.persistentModelID)) == [fromVesper.persistentModelID, fromSchool.persistentModelID])
        #expect(fromVesper.direction == .outgoing)
        #expect(fromSchool.direction == .outgoing)
        #expect(fromAgency.direction == .incoming)
        #expect(lookalike.direction == .incoming)
    }

    @Test("It also corrects mail wrongly marked outgoing")
    func fixesOutgoingToo() throws {
        let request = makeRequest("Minutes")
        let wrong = file("clerk@agency.example", .outgoing, on: request)
        try context.save()
        let changes = environment.workflow.recomputeEmailDirections(in: [request], context: context)
        #expect(changes.count == 1)
        #expect(wrong.direction == .incoming)
    }

    @Test("Running it again changes nothing and logs nothing")
    func idempotent() throws {
        let request = makeRequest("Minutes")
        _ = file("vesper@requester.example", .incoming, on: request)
        try context.save()
        #expect(environment.workflow.recomputeEmailDirections(in: [request], context: context).count == 1)
        let events = request.eventList.count
        #expect(environment.workflow.recomputeEmailDirections(in: [request], context: context).isEmpty)
        #expect(request.eventList.count == events)
    }

    @Test("Each request that changed gets one timeline entry saying how many")
    func logged() throws {
        let first = makeRequest("Minutes")
        let second = makeRequest("Budget")
        let untouched = makeRequest("Contracts")
        _ = file("vesper@requester.example", .incoming, on: first)
        _ = file("jordan.work@school.example", .incoming, on: first)
        _ = file("vesper@requester.example", .incoming, on: second)
        _ = file("clerk@agency.example", .incoming, on: untouched)
        try context.save()
        let before = (first.eventList.count, second.eventList.count, untouched.eventList.count)

        _ = environment.workflow.recomputeEmailDirections(in: [first, second, untouched], context: context)
        #expect(first.eventList.count == before.0 + 1)
        #expect(second.eventList.count == before.1 + 1)
        #expect(untouched.eventList.count == before.2)
        let entry = try #require(first.eventList.first { $0.title == "Email Direction Corrected" })
        #expect(entry.detail.contains("2"))
    }

    @Test("A preview lists what would change and changes nothing")
    func preview() throws {
        let request = makeRequest("Minutes")
        let email = file("vesper@requester.example", .incoming, on: request)
        try context.save()
        let corrections = environment.workflow.emailDirectionCorrections(in: [request])
        #expect(corrections.map(\.email.persistentModelID) == [email.persistentModelID])
        #expect(corrections.first?.was == .incoming)
        #expect(corrections.first?.now == .outgoing)
        #expect(email.direction == .incoming)
    }

    @Test("Edit → Undo puts every direction and every timeline entry back")
    func undo() async throws {
        let request = makeRequest("Minutes")
        let email = file("vesper@requester.example", .incoming, on: request)
        try context.save()
        undoManager.removeAllActions()
        let events = request.eventList.count

        _ = environment.workflow.recomputeEmailDirections(in: [request], context: context)
        turnRunLoop()
        #expect(email.direction == .outgoing)
        #expect(undoManager.canUndo)
        undoManager.undo()
        #expect(email.direction == .incoming)
        #expect(request.eventList.count == events)
    }
}

@Suite("Own addresses: the assistant tool")
@MainActor
struct RecomputeDirectionToolTests {
    private func fixture() -> AssistantFixture {
        let fixture = AssistantFixture()
        fixture.environment.settings.requesterEmail = "jordan@requester.example"
        fixture.environment.settings.otherOwnAddresses = ["vesper@requester.example"]
        return fixture
    }

    private func file(_ sender: String, _ direction: EmailDirection, on request: RecordsRequest, in fixture: AssistantFixture) -> EmailMessage {
        let email = EmailMessage(subject: "Re: Records", sender: sender, recipients: "clerk@sampleton.example")
        email.direction = direction
        email.request = request
        fixture.context.insert(email)
        return email
    }

    @Test("It recomputes every request, is logged, and Undo in the Activity log puts it back")
    func recomputeAndUndo() async throws {
        let fixture = fixture()
        let one = file("vesper@requester.example", .incoming, on: fixture.overdue, in: fixture)
        let two = file("Vesper <vesper@requester.example>", .incoming, on: fixture.fresh, in: fixture)
        let agency = file("clerk@sampleton.example", .incoming, on: fixture.overdue, in: fixture)
        try fixture.context.save()
        let eventsBefore = fixture.overdue.eventList.count

        let result = await fixture.call("recompute_email_direction")
        #expect(!result.isError)
        #expect(result["emails_changed"]?.numberValue == 2)
        #expect(result["emails_checked"]?.numberValue == 3)
        #expect(one.direction == .outgoing)
        #expect(two.direction == .outgoing)
        #expect(agency.direction == .incoming)
        #expect(fixture.overdue.eventList.count == eventsBefore + 1)
        #expect(fixture.hub.log.entries.first?.isUndoable == true)

        try await fixture.hub.undo(try fixture.activityID(result))
        #expect(one.direction == .incoming)
        #expect(two.direction == .incoming)
        #expect(fixture.overdue.eventList.count == eventsBefore)
    }

    @Test("Given a request, it checks only that request")
    func oneRequest() async throws {
        let fixture = fixture()
        let one = file("vesper@requester.example", .incoming, on: fixture.overdue, in: fixture)
        let other = file("vesper@requester.example", .incoming, on: fixture.fresh, in: fixture)
        try fixture.context.save()
        let result = await fixture.call("recompute_email_direction", ["request": fixture.overdueID])
        #expect(!result.isError)
        #expect(one.direction == .outgoing)
        #expect(other.direction == .incoming)
    }

    @Test("With nothing to correct it says so and changes nothing")
    func nothingToDo() async throws {
        let fixture = fixture()
        _ = file("clerk@sampleton.example", .incoming, on: fixture.overdue, in: fixture)
        try fixture.context.save()
        let result = await fixture.call("recompute_email_direction")
        #expect(!result.isError)
        #expect(result["changed"]?.boolValue == false)
        #expect(result["emails_changed"]?.numberValue == 0)
        #expect(result["emails_checked"]?.numberValue == 1)
        #expect(fixture.overdue.eventList.filter { $0.title == "Email Direction Corrected" }.isEmpty)
    }

    @Test("Read-only access can't run it")
    func readOnly() async {
        let fixture = AssistantFixture(mode: .readOnly)
        #expect(await fixture.call("recompute_email_direction").errorCode == "read_only")
    }

    @Test("Undo is refused when a later change touched the same email")
    func undoBlocked() async throws {
        let fixture = fixture()
        let email = file("vesper@requester.example", .incoming, on: fixture.overdue, in: fixture)
        try fixture.context.save()
        let result = await fixture.call("recompute_email_direction")
        email.direction = .incoming
        let entry = try #require(fixture.hub.log.entry(id: try fixture.activityID(result)))
        #expect(fixture.hub.undoBlocker(for: entry) != nil)
    }
}
