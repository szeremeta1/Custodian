//
//  CorrectionsTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Applying a corrections file: every kind of edit through the workflow
//  service, refusal of unknown requests (nothing applied), idempotency,
//  the sidecar report, the launch-time file (applied once, renamed), and
//  how the edits sit alongside a register sync that adopts hand-entered
//  requests.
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

private func scratchDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "custodian-corrections-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func json(_ text: String) -> Data { Data(text.utf8) }

/// A library with two workspaces and four requests, as a register sync
/// plus some hand entry would leave it.
@MainActor
private struct Fixture {
    let environment = makeTestEnvironment()
    var context: ModelContext { environment.modelContainer.mainContext }
    let personal: Workspace
    let flock: Workspace
    let kblm: Workspace
    let register: RecordsRequest   // R-014, in the wrong workspace
    let handEntered: RecordsRequest
    let denied: RecordsRequest     // R-021
    let other: RecordsRequest      // R-050, must never change

    init() {
        let context = environment.modelContainer.mainContext
        personal = Workspace(name: "Personal Requests")
        flock = Workspace(name: "Flock Requests")
        kblm = Workspace(name: "KBLM")
        [personal, flock, kblm].forEach(context.insert)

        register = RecordsRequest(title: "N12NA crash, February 15, 2010", workspace: personal)
        register.registerID = "R-014"
        register.statusKey = BuiltInStatus.submitted.rawValue
        register.submittedAt = date(2026, 7, 1)

        handEntered = RecordsRequest(title: "ALPR / Flock Safety Records –  Bay Head", workspace: flock)
        handEntered.statusKey = BuiltInStatus.submitted.rawValue
        handEntered.submittedAt = date(2026, 7, 4)

        denied = RecordsRequest(title: "Immigration file (deceased)", workspace: personal)
        denied.registerID = "R-021"
        denied.lawID = FederalFOIA.lawID
        denied.statusKey = BuiltInStatus.denied.rawValue
        denied.completedAt = date(2026, 7, 7)

        other = RecordsRequest(title: "Untouched", workspace: personal)
        other.registerID = "R-050"
        other.statusKey = BuiltInStatus.acknowledged.rawValue

        [register, handEntered, denied, other].forEach(context.insert)
        try? context.save()
    }

    func service() -> CorrectionsService {
        CorrectionsService(workflow: environment.workflow, statusCatalog: environment.statusCatalog, calendar: calendar)
    }
}

private let fullFile = """
{
 "format": "custodian-corrections/1",
 "requests": [
  {"ref": {"registerID": "R-014", "expectTitle": "N12NA"}, "ops": [
    {"op": "moveToWorkspace", "workspace": "KBLM"},
    {"op": "setField", "field": "acknowledgedAt", "value": "2026-07-02"},
    {"op": "setField", "field": "confirmationNumber", "value": "FAA-2027-01555"},
    {"op": "addMilestone", "kind": "acknowledged", "title": "Multi-assignment letter", "detail": "ea 400657", "date": "2026-11-24"},
    {"op": "addFee", "kind": "paid", "amount": 81, "date": "2025-08-11", "note": "pay.gov"}
  ]},
  {"ref": {"title": "ALPR / Flock Safety Records – Bay Head", "submittedOn": "2026-07-04"}, "ops": [
    {"op": "recordResponse", "outcome": "denied", "summary": "14 Jul partial production; 28 Jul final.", "on": "2026-07-28"},
    {"op": "setField", "field": "acknowledgedAt", "value": "2026-07-07"},
    {"op": "setField", "field": "lastReplyAt", "value": "2026-07-28"},
    {"op": "addMilestone", "kind": "response-received", "title": "Response with denials", "detail": "ea 25830", "date": "2026-07-14"},
    {"op": "addMilestone", "kind": "denied", "title": "Final response", "detail": "ea 23173", "date": "2026-07-28"}
  ]},
  {"ref": {"registerID": "R-021"}, "ops": [
    {"op": "startAppeal", "venueID": "foia-agency-appeal", "venueName": "USCIS FOIA appeals", "filedOn": "2026-07-07", "docket": "APP2026026853REQ", "appealStatus": "filed", "note": "overdue"}
  ]}
 ]
}
"""

@Suite("Corrections file")
@MainActor
struct CorrectionsTests {
    @Test("Each kind of edit lands through the workflow and is reported")
    func appliesEdits() throws {
        let f = Fixture()
        let report = f.service().apply(data: json(fullFile), fileName: "test.json", context: f.context, now: date(2026, 11, 30))
        #expect(report.wasApplied)
        #expect(report.refusedCount == 0)
        #expect(report.opCount == 11)

        // Move, field edits, milestone and fee.
        #expect(f.register.workspace?.name == "KBLM")
        #expect(f.register.acknowledgedAt == date(2026, 7, 2))
        #expect(f.register.confirmationNumber == "FAA-2027-01555")
        let milestone = try #require(f.register.eventList.first { $0.title == "Multi-assignment letter" })
        #expect(milestone.kind == .acknowledged)
        #expect(milestone.occurredAt == date(2026, 11, 24))
        let fee = try #require(f.register.feeList.first)
        #expect(fee.kind == .paid && fee.amount == 81 && fee.incurredAt == date(2025, 8, 11))
        #expect(f.register.eventList.contains { $0.kind == .custom && $0.title.hasPrefix("Moved to KBLM") })

        // The hand-entered row was found by title and filing date.
        #expect(f.handEntered.statusKey == BuiltInStatus.denied.rawValue)
        #expect(f.handEntered.completedAt == date(2026, 7, 28))
        #expect(f.handEntered.recordsReceivedSummary == "14 Jul partial production; 28 Jul final.")
        #expect(f.handEntered.lastReplyAt == date(2026, 7, 28))
        #expect(f.handEntered.acknowledgedAt == date(2026, 7, 7))
        #expect(f.handEntered.eventList.contains { $0.title == "Response with denials" && $0.kind == .responseReceived })
        // The "denied" milestone is the same event recordResponse wrote: not doubled.
        #expect(f.handEntered.eventList.filter { $0.kind == .denied }.count == 1)
        #expect(report.entries.contains { $0.op == "addMilestone" && $0.result == .alreadyInPlace })

        // The appeal: recorded, filed on its date, request moved to Appealed with no resolution date.
        let appeal = try #require(f.denied.appealList.first)
        #expect(appeal.venueID == "foia-agency-appeal" && appeal.venueName == "USCIS FOIA appeals")
        #expect(appeal.status == .filed && appeal.filedOn == date(2026, 7, 7) && appeal.docketNumber == "APP2026026853REQ")
        #expect(f.denied.statusKey == BuiltInStatus.appealed.rawValue)
        #expect(f.denied.completedAt == nil)
        #expect(f.denied.eventList.contains { $0.kind == .appealed && $0.occurredAt == date(2026, 7, 7) })

        // The request the file doesn't mention is untouched.
        #expect(f.other.statusKey == BuiltInStatus.acknowledged.rawValue)
        #expect(f.other.eventList.isEmpty)

        // Every edit has a line in the report.
        #expect(report.entries.count == 11)
        #expect(report.text().contains("APPLIED"))
        #expect(report.text().contains("R-014"))
        #expect(report.jsonData() != nil)
    }

    @Test("Running the same file again changes nothing")
    func isIdempotent() throws {
        let f = Fixture()
        _ = f.service().apply(data: json(fullFile), fileName: "test.json", context: f.context, now: date(2026, 11, 30))
        let events = try f.context.fetch(FetchDescriptor<TimelineEvent>()).count
        let fees = try f.context.fetch(FetchDescriptor<FeeRecord>()).count
        let appeals = try f.context.fetch(FetchDescriptor<Appeal>()).count

        let again = f.service().apply(data: json(fullFile), fileName: "test.json", context: f.context, now: date(2026, 12, 1))
        #expect(again.wasApplied)
        #expect(again.appliedCount == 0)
        #expect(again.alreadyInPlaceCount == 11)
        #expect(try f.context.fetch(FetchDescriptor<TimelineEvent>()).count == events)
        #expect(try f.context.fetch(FetchDescriptor<FeeRecord>()).count == fees)
        #expect(try f.context.fetch(FetchDescriptor<Appeal>()).count == appeals)
    }

    @Test("An unknown request id refuses the whole file and changes nothing")
    func refusesUnknownID() throws {
        let f = Fixture()
        let file = """
        {"format": "custodian-corrections/1", "requests": [
          {"ref": {"registerID": "R-014"}, "ops": [{"op": "moveToWorkspace", "workspace": "KBLM"}]},
          {"ref": {"registerID": "R-999"}, "ops": [{"op": "setField", "field": "confirmationNumber", "value": "X"}]}
        ]}
        """
        let report = f.service().apply(data: json(file), fileName: "bad.json", context: f.context)
        #expect(!report.wasApplied)
        #expect(report.entries.contains { $0.request == "R-999" && $0.result == .refused })
        #expect(report.appliedCount == 0)
        // The valid request in the same file was not touched either.
        #expect(f.register.workspace?.name == "Personal Requests")
        #expect(f.register.eventList.isEmpty)
    }

    @Test("Bad edits, unknown workspaces, mismatched titles and ambiguous titles are refused")
    func refusesBadEdits() throws {
        let f = Fixture()
        let twin = RecordsRequest(title: "Immigration  file (deceased)", workspace: f.personal)
        f.context.insert(twin)

        func refused(_ body: String) -> CorrectionsReport {
            f.service().apply(data: json(#"{"format": "custodian-corrections/1", "requests": [\#(body)]}"#), fileName: "t.json", context: f.context)
        }
        #expect(refused(#"{"ref": {"registerID": "R-014"}, "ops": [{"op": "moveToWorkspace", "workspace": "Nowhere"}]}"#).refusedCount == 1)
        #expect(refused(#"{"ref": {"registerID": "R-014"}, "ops": [{"op": "frobnicate"}]}"#).refusedCount == 1)
        #expect(refused(#"{"ref": {"registerID": "R-014"}, "ops": [{"op": "setField", "field": "title", "value": "x"}]}"#).refusedCount == 1)
        #expect(refused(#"{"ref": {"registerID": "R-014"}, "ops": [{"op": "setField", "field": "completedAt", "value": "07/02/2026"}]}"#).refusedCount == 1)
        #expect(refused(#"{"ref": {"registerID": "R-014"}, "ops": [{"op": "setStatus", "status": "not-a-status"}]}"#).refusedCount == 1)
        #expect(refused(#"{"ref": {"registerID": "R-014", "expectTitle": "Something else"}, "ops": []}"#).refusedCount == 1)
        #expect(refused(#"{"ref": {"title": "Immigration file (deceased)"}, "ops": []}"#).refusedCount == 1)
        #expect(refused(#"{"ref": {}, "ops": []}"#).refusedCount == 1)
        #expect(f.register.workspace?.name == "Personal Requests")
    }

    @Test("Files that aren't corrections files are refused")
    func refusesBadFiles() {
        let f = Fixture()
        #expect(f.service().apply(data: json("not json"), fileName: "a", context: f.context).fatalError != nil)
        #expect(f.service().apply(data: json(#"{"format": "something-else", "requests": []}"#), fileName: "b", context: f.context).fatalError != nil)
        #expect(CorrectionsService.counts(in: json("{}")) == nil)
        #expect(CorrectionsService.counts(in: json(fullFile))?.edits == 11)
    }

    @Test("A response that a register sync already put on the timeline isn't entered twice")
    func skipsExistingTimelineEntry() throws {
        let f = Fixture()
        // As after a sync adoption: status already denied, completed stamped, event present, no summary.
        f.handEntered.statusKey = BuiltInStatus.denied.rawValue
        f.handEntered.completedAt = date(2026, 7, 28)
        let event = TimelineEvent(kind: .denied, detail: "Register: Denied 28 Jul 2026", occurredAt: date(2026, 7, 28))
        event.request = f.handEntered
        f.context.insert(event)

        let file = """
        {"format": "custodian-corrections/1", "requests": [{"ref": {"title": "ALPR / Flock Safety Records – Bay Head"}, "ops": [
          {"op": "recordResponse", "outcome": "denied", "summary": "Final.", "on": "2026-07-28"}]}]}
        """
        let report = f.service().apply(data: json(file), fileName: "t.json", context: f.context)
        #expect(report.appliedCount == 1)
        #expect(f.handEntered.recordsReceivedSummary == "Final.")
        #expect(f.handEntered.eventList.filter { $0.kind == .denied }.count == 1)
    }

    @Test("removeEvent deletes only the entry with that kind, day and text, and is a no-op once gone")
    func removesEvent() throws {
        let f = Fixture()
        for detail in ["Replies 7, 14, 28 Jul 2026", "Something else"] {
            let event = TimelineEvent(kind: .responseReceived, detail: detail, occurredAt: date(2026, 7, 28))
            event.request = f.other
            f.context.insert(event)
        }
        let file = """
        {"format": "custodian-corrections/1", "requests": [{"ref": {"registerID": "R-050"}, "ops": [
          {"op": "removeEvent", "kind": "response-received", "date": "2026-07-28", "detail": "Replies 7, 14, 28 Jul 2026"}]}]}
        """
        #expect(f.service().apply(data: json(file), fileName: "t.json", context: f.context).appliedCount == 1)
        #expect(f.other.eventList.map(\.detail) == ["Something else"])
        #expect(f.service().apply(data: json(file), fileName: "t.json", context: f.context).appliedCount == 0)
        #expect(f.other.eventList.count == 1)
    }

    @Test("Grant Extension sets status, date and notice once; an appeal with no filing date is marked filed")
    func extensionAndUndatedAppeal() throws {
        let f = Fixture()
        let file = """
        {"format": "custodian-corrections/1", "requests": [
          {"ref": {"registerID": "R-050"}, "ops": [
            {"op": "grantExtension", "until": "2027-01-06", "noticeOn": "2026-11-23", "note": "Extension to 6 Jan 2027"},
            {"op": "addMilestone", "kind": "extension-granted", "title": "Extension to 6 Jan 2027", "detail": "ea 400385", "date": "2026-11-23"}]},
          {"ref": {"registerID": "R-021"}, "ops": [
            {"op": "startAppeal", "venueID": "foia-agency-appeal", "venueName": "USCIS FOIA appeals", "appealStatus": "filed"}]}
        ]}
        """
        let report = f.service().apply(data: json(file), fileName: "t.json", context: f.context, now: date(2026, 11, 30))
        #expect(report.wasApplied)
        #expect(f.other.statusKey == BuiltInStatus.extensionGranted.rawValue)
        #expect(f.other.extendedDueAt == date(2027, 1, 6))
        #expect(f.other.extensionNoticeOn == date(2026, 11, 23))
        #expect(f.other.eventList.filter { $0.kind == .extensionGranted }.count == 1)
        let appeal = try #require(f.denied.appealList.first)
        #expect(appeal.status == .filed && appeal.filedOn == nil)
        #expect(appeal.deniedOn == date(2026, 7, 7))   // fell back to the request's resolution date
        #expect(f.denied.statusKey == BuiltInStatus.appealed.rawValue)
    }
}

@Suite("Corrections file at launch")
@MainActor
struct CorrectionsLaunchTests {
    @Test("apply-corrections.json is applied once, recorded by SHA, renamed .applied, and reported")
    func appliesOnce() throws {
        let f = Fixture()
        let directory = try scratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "apply-corrections.json")
        try json(fullFile).write(to: file)

        let report = try #require(f.environment.applyPendingCorrectionsFileIfNeeded(in: directory, now: date(2026, 11, 30)))
        #expect(report.wasApplied && report.appliedCount > 0)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(FileManager.default.fileExists(atPath: directory.appending(path: "apply-corrections.json.applied").path))
        #expect(f.environment.settings.appliedCorrectionsSHAs == [report.sha256])
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(names.contains { $0.hasPrefix("apply-corrections-report-") && $0.hasSuffix(".txt") })
        #expect(names.contains { $0.hasPrefix("apply-corrections-report-") && $0.hasSuffix(".json") })

        // Nothing there now: nothing happens.
        #expect(f.environment.applyPendingCorrectionsFileIfNeeded(in: directory) == nil)

        // The same file put back is renamed away without being applied again.
        let events = try f.context.fetch(FetchDescriptor<TimelineEvent>()).count
        try json(fullFile).write(to: file)
        #expect(f.environment.applyPendingCorrectionsFileIfNeeded(in: directory) == nil)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(try f.context.fetch(FetchDescriptor<TimelineEvent>()).count == events)
    }

    @Test("A refused file stays where it is, isn't recorded, and leaves a report")
    func refusedFileStays() throws {
        let f = Fixture()
        let directory = try scratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "apply-corrections.json")
        try json(#"{"format": "custodian-corrections/1", "requests": [{"ref": {"registerID": "R-999"}, "ops": []}]}"#).write(to: file)

        let report = try #require(f.environment.applyPendingCorrectionsFileIfNeeded(in: directory))
        #expect(!report.wasApplied)
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(f.environment.settings.appliedCorrectionsSHAs.isEmpty)
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(names.contains { $0.hasPrefix("apply-corrections-report-") })
    }

    @Test("No file, no work")
    func nothingToDo() throws {
        let f = Fixture()
        let directory = try scratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        #expect(f.environment.applyPendingCorrectionsFileIfNeeded(in: directory) == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }
}

// MARK: - Alongside a register sync

private let auditRegisterCSV = """
id,date,channel,agency,recipient_or_portal,subject,records_sought,identifiers,receipt_no,status,reply_date,file_or_ea_id,type,topic,kind,links,agency_key,notes
R-209,2026-07-04,fax,Borough of Bay Head,Bay Head Police Department (OPRA fax 732-892-0632),OPRA: ALPR / Flock Safety Records - Bay Head,ALPR records,,none,Denied 28 Jul 2026: final response via Borough attorney (ALPR SOP produced),2026-07-28,Custodian Z_PK 10,statutory,Other,original,R-019,borough-of-bay-head,
R-210,2026-11,portal,Reuters Connect (Thomson Reuters),Reuters Connect,Footage enquiry: Sandton Hilton 1997,News footage,,none,Answered 25 Nov 2026: clip exists,2026-11-25,ea 401099,commercial-enquiry,Peter George,original,R-071,reutersconnect.com,
"""

@Suite("Corrections alongside a register sync")
@MainActor
struct CorrectionsWithRegisterTests {
    @Test("A hand-entered request is adopted by its new register row, not duplicated, and the corrections still apply in either order")
    func adoptionThenCorrections() throws {
        for correctionsFirst in [false, true] {
            let f = Fixture()
            let sync = RegisterSyncService(
                deadlineEngine: DeadlineEngine(lawRegistry: .standard(), calendar: calendar),
                statusCatalog: f.environment.statusCatalog, calendar: calendar
            )
            let entries = try RecordsRegister.parse(csv: auditRegisterCSV, calendar: calendar)
            let file = """
            {"format": "custodian-corrections/1", "requests": [{"ref": {"registerID": "R-209", "title": "ALPR / Flock Safety Records –  Bay Head", "submittedOn": "2026-07-04"}, "ops": [
              {"op": "recordResponse", "outcome": "denied", "summary": "Final.", "on": "2026-07-28"},
              {"op": "setField", "field": "acknowledgedAt", "value": "2026-07-07"},
              {"op": "setField", "field": "lastReplyAt", "value": "2026-07-28"}]}]}
            """
            if correctionsFirst {
                #expect(f.service().apply(data: json(file), fileName: "t.json", context: f.context).wasApplied)
            }
            let before = try f.context.fetch(FetchDescriptor<RecordsRequest>()).count
            let report = sync.sync(entries, context: f.context, now: date(2026, 11, 30))
            #expect(report.adoptions.map(\.registerID) == ["R-209"])
            #expect(report.created == ["R-210"])
            #expect(try f.context.fetch(FetchDescriptor<RecordsRequest>()).count == before + 1)
            #expect(f.handEntered.registerID == "R-209")
            if !correctionsFirst {
                #expect(f.service().apply(data: json(file), fileName: "t.json", context: f.context).wasApplied)
            }
            #expect(f.handEntered.statusKey == BuiltInStatus.denied.rawValue)
            #expect(f.handEntered.completedAt == date(2026, 7, 28))
            #expect(f.handEntered.acknowledgedAt == date(2026, 7, 7))
            #expect(f.handEntered.lastReplyAt == date(2026, 7, 28))
            #expect(f.handEntered.recordsReceivedSummary == "Final.")
            // Applying again, now that the row has its register id, still does nothing.
            #expect(f.service().apply(data: json(file), fileName: "t.json", context: f.context).appliedCount == 0)
        }
    }

    /// The live Hub register, when this Mac has one: it must still parse
    /// with the app's own code, and every row must read as a status.
    @Test("The Hub's REGISTER.csv parses and the audit's rows read as intended")
    func liveRegisterParses() throws {
        let path = ProcessInfo.processInfo.environment["CUSTODIAN_TEST_REGISTER"] ?? "/Users/Shared/Hub/Records requests/REGISTER.csv"
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return }
        let entries = try RecordsRegister.parse(csv: text, calendar: calendar)
        #expect(entries.count >= 205)
        let byID = Dictionary(entries.map { ($0.id, $0) }) { first, _ in first }
        // Only meaningful once the audit's patch has been applied to the register.
        guard let bayHead = byID["R-209"] else { return }
        #expect(RecordsRegister.status(forStatusText: bayHead.statusText) == .denied)
        #expect(byID["R-206"].map { RecordsRegister.status(forStatusText: $0.statusText) } == .completed)
        #expect(byID["R-207"].map { RecordsRegister.status(forStatusText: $0.statusText) } == .completed)
        #expect(byID["R-208"].map { RecordsRegister.status(forStatusText: $0.statusText) } == .partialResponse)
        #expect(byID["R-205"]?.topic == "Antaki")
        // The four hand-entered requests are matched by their rows, one to one.
        let hand: [(String, String, Date, SubmissionMethod)] = [
            ("Initial Request - Loughlin 061326", "Borough of Rumson", date(2026, 6, 13), .fax),
            ("Request 2 - Loughlin 061326", "Borough of Rumson", date(2026, 6, 17), .fax),
            ("Bodycam et al - Loughlin 062526", "Borough of Rumson", date(2026, 6, 25), .fax),
            ("ALPR / Flock Safety Records –  Bay Head", "Borough of Bay Head", date(2026, 7, 4), .fax),
        ]
        let fresh = ["R-206", "R-207", "R-208", "R-209"].compactMap { byID[$0] }
        for (index, item) in hand.enumerated() {
            let candidate = RegisterMatcher.Candidate(title: item.0, venue: item.1, submittedAt: item.2, method: item.3)
            let scores = fresh.map { RegisterMatcher.score(candidate, $0, calendar: calendar) }
            #expect(scores[index] != nil, "no match for \(item.0)")
            #expect(scores.enumerated().allSatisfy { $0.offset == index || $0.element == nil }, "\(item.0) also matches another row")
        }
    }
}

// MARK: - Rehearsal on a copy of a real library

@Suite("Corrections rehearsal on a copy of a real store")
@MainActor
struct CorrectionsRehearsalTests {
    /// Runs the whole apply on a COPY of a real library: register sync,
    /// then the corrections file, saving the result for an outside check.
    /// Does nothing unless the environment names the files (pass them as
    /// `TEST_RUNNER_CUSTODIAN_REHEARSAL_STORE` etc. to `xcodebuild test`):
    /// - CUSTODIAN_REHEARSAL_STORE: a copy of default.store (never the live one)
    /// - CUSTODIAN_REHEARSAL_REGISTER: REGISTER.csv
    /// - CUSTODIAN_REHEARSAL_CORRECTIONS: the corrections JSON
    /// - CUSTODIAN_REHEARSAL_REPORT_DIR: where the report goes
    @Test("Register sync, then the corrections file, on a copy of the real library")
    func rehearsal() throws {
        let env = ProcessInfo.processInfo.environment
        guard let storePath = env["CUSTODIAN_REHEARSAL_STORE"],
              let registerPath = env["CUSTODIAN_REHEARSAL_REGISTER"],
              let correctionsPath = env["CUSTODIAN_REHEARSAL_CORRECTIONS"] else { return }
        let reportDirectory = URL(fileURLWithPath: env["CUSTODIAN_REHEARSAL_REPORT_DIR"] ?? NSTemporaryDirectory())

        let schema = Schema(versionedSchema: CurrentSchema.self)
        let configuration = ModelConfiguration(schema: schema, url: URL(fileURLWithPath: storePath), cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, migrationPlan: CustodianMigrationPlan.self, configurations: [configuration])

        let settings = AppSettings(store: UserDefaults(suiteName: "CustodianRehearsal-\(UUID().uuidString)")!)
        settings.notificationsEnabled = false
        let environment = AppEnvironment(
            settings: settings, modelContainer: container, attachmentStore: .makeEphemeral(),
            defaults: UserDefaults(suiteName: "CustodianRehearsal-\(UUID().uuidString)")!
        )
        let context = container.mainContext
        environment.statusCatalog.load(from: context)

        let entries = try RecordsRegister.parse(csv: String(contentsOfFile: registerPath, encoding: .utf8))
        let sync = RegisterSyncService(deadlineEngine: environment.deadlineEngine, statusCatalog: environment.statusCatalog)
            .sync(entries, context: context)
        print("REHEARSAL sync: \(sync.summary); adoptions: \(sync.adoptions.map { "\($0.registerID)=\($0.requestTitle)" })")
        #expect(sync.adoptions.count == 4)
        #expect(Set(sync.adoptions.map(\.registerID)) == ["R-206", "R-207", "R-208", "R-209"])

        let data = try Data(contentsOf: URL(fileURLWithPath: correctionsPath))
        let report = environment.applyCorrectionsFile(data: data, fileName: "apply-corrections.json", reportDirectory: reportDirectory)
        print("REHEARSAL corrections: \(report.summary)")
        for entry in report.entries where entry.result == .refused { print("REHEARSAL refused: \(entry.request) \(entry.detail)") }
        #expect(report.wasApplied)

        // Second run: nothing left to do.
        let again = environment.applyCorrectionsFile(data: data, fileName: "apply-corrections.json", reportDirectory: reportDirectory)
        #expect(again.appliedCount == 0)
        try context.save()
    }
}
