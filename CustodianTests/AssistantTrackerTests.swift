//
//  AssistantTrackerTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The tracker end to end through the assistant tools: a request under
//  no statute, correcting a filed request's law, what filing an email
//  does to the last reply, status and confirmation number, the warning
//  when an email looks like it belongs elsewhere, the agency's own closed
//  days, and the answer to "may this be chased yet?". All records are
//  invented. The fixture's today is Monday, November 16, 2026; its
//  "fresh" request was filed that day under OPRA and is due Wednesday,
//  November 25 (November 26 and 27 are closed).
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@MainActor
private func email(
    from: String,
    to: String = "Jordan Sample <jordan@requester.example>",
    subject: String = "Your records request",
    date: String = "Fri, 13 Nov 2026 10:00:00 -0500",
    id: String = UUID().uuidString,
    inReplyTo: String? = nil,
    body: String = "Thank you for your request."
) -> JSONValue {
    var lines = ["Message-ID: <\(id)@mail.example>", "From: \(from)", "To: \(to)", "Subject: \(subject)", "Date: \(date)"]
    if let inReplyTo { lines.append("In-Reply-To: <\(inReplyTo)@mail.example>") }
    lines += ["Content-Type: text/plain; charset=utf-8", "", body, ""]
    return .string(lines.joined(separator: "\r\n"))
}

private func dayString(_ date: Date?) -> String? {
    date.map(AssistantDates.dayString)
}

@Suite("Tracker: a request under no statute")
@MainActor
struct AssistantOtherLawTests {
    @Test("create_request accepts law other and invents no due date")
    func createOther() async throws {
        let fixture = AssistantFixture()
        let result = await fixture.call("create_request", [
            "title": "Parish registers, 1890 to 1910", "agency": "Example Diocesan Archive",
            "law": "other", "filed_date": "2026-11-10",
        ])
        #expect(!result.isError)
        let request = try #require(try fixture.context.fetch(FetchDescriptor<RecordsRequest>()).first { $0.title.hasPrefix("Parish registers") })
        #expect(request.lawID == LawRegistry.otherLawID)
        #expect(request.statutoryDueAt == nil)
        #expect(request.effectiveDueDate == nil)
        #expect(result["request"]?["due_date"] == .null)
        // No statute, no deadline: said, not left blank.
        #expect(result["request"]?["deadline"]?["state"]?.stringValue == "no_legal_deadline")
        // Twenty weekdays after it was sent.
        #expect(result["request"]?["follow_up_date"]?.stringValue == "2026-12-08")
        let detail = await fixture.call("get_request", ["request": .string(request.uid.uuidString)])
        #expect(detail["law"]?["id"]?.stringValue == "other")
        #expect(detail["law"]?["name"]?.stringValue == "Other or No Statute")
    }

    @Test("The other law goes by a few names; an unknown law is still refused")
    func names() async {
        let fixture = AssistantFixture()
        for (index, name) in ["Other", "none", "Other or No Statute"].enumerated() {
            let result = await fixture.call("create_request", ["title": .string("Enquiry number \(index) to a museum"), "agency": .string("Example Museum \(index)"), "law": .string(name)])
            #expect(!result.isError, "\(name)")
        }
        let unknown = await fixture.call("create_request", ["title": "Enquiry to Atlantis", "agency": "Atlantis Archive", "law": "us-atlantis"])
        #expect(unknown.errorCode == "invalid_arguments")
    }

    @Test("An agency can default to no statute, and its requests follow")
    func agencyDefault() async throws {
        let fixture = AssistantFixture()
        let created = await fixture.call("create_agency", ["name": "Example County Historical Society", "default_law": "other"])
        #expect(!created.isError)
        let result = await fixture.call("create_request", ["title": "Photograph collection finding aid", "agency": "Example County Historical Society", "filed_date": "2026-11-12"])
        #expect(!result.isError)
        #expect(result["request"]?["law"]?.stringValue == "other")
        #expect(result["request"]?["due_date"] == .null)
    }

    @Test("A UK request is counted in UK working days")
    func unitedKingdom() async {
        let fixture = AssistantFixture()
        let result = await fixture.call("create_request", [
            "title": "Ministerial correspondence, 1998", "agency": "Example Department (UK)", "law": "uk-foia", "filed_date": "2026-11-13",
        ])
        #expect(!result.isError)
        // St Andrew's Day (November 30) is a bank holiday in Scotland.
        #expect(result["request"]?["due_date"]?.stringValue == "2026-12-14")
    }

    @Test("Correcting a filed request's law recounts its due date and says so")
    func correctLaw() async throws {
        let fixture = AssistantFixture()
        #expect(dayString(fixture.fresh.statutoryDueAt) == "2026-11-25")
        let toOther = await fixture.call("update_request", ["request": fixture.freshID, "law": "other"])
        #expect(!toOther.isError)
        #expect(fixture.fresh.lawID == LawRegistry.otherLawID)
        #expect(fixture.fresh.statutoryDueAt == nil)
        #expect(toOther["request"]?["due_date"] == .null)
        #expect(toOther["request"]?["deadline"]?["state"]?.stringValue == "no_legal_deadline")
        let entry = try #require(fixture.fresh.eventList.first { $0.title == "Law Corrected" })
        #expect(entry.detail.contains("New Jersey OPRA → Other or No Statute"))
        #expect(entry.detail.contains("was Nov 25, 2026"))

        let toFOIA = await fixture.call("update_request", ["request": fixture.freshID, "law": "us-foia"])
        #expect(!toFOIA.isError)
        #expect(dayString(fixture.fresh.statutoryDueAt) == "2026-12-15")
        let toUK = await fixture.call("update_request", ["request": fixture.freshID, "law": "uk-foia"])
        #expect(toUK["request"]?["due_date"]?.stringValue == "2026-12-15")
        #expect(fixture.fresh.statusKey == BuiltInStatus.submitted.rawValue)
        #expect(fixture.fresh.submittedAt != nil)
    }

    @Test("A date the agency gave, or set by hand, survives a law correction")
    func correctLawKeepsOtherDates() async {
        let fixture = AssistantFixture()
        _ = await fixture.call("update_request", ["request": fixture.freshID, "agency_stated_due_date": "2026-12-23"])
        let result = await fixture.call("update_request", ["request": fixture.freshID, "law": "other"])
        #expect(result["request"]?["due_date"]?.stringValue == "2026-12-23")
        #expect(result["request"]?["due_basis"]?.stringValue == "agency-stated")
    }
}

@Suite("Tracker: filing correspondence")
@MainActor
struct AssistantCorrespondenceTrackingTests {
    private func fixture() -> AssistantFixture {
        let fixture = AssistantFixture()
        fixture.environment.settings.requesterEmail = "jordan@requester.example"
        fixture.borough.email = "clerk@sampleton.example"
        fixture.sheriff.email = "records@examplesheriff.example"
        return fixture
    }

    @Test("An email from the agency moves the last reply date, and only forward")
    func lastReply() async {
        let fixture = fixture()
        #expect(fixture.overdue.lastReplyAt == nil)
        let first = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": email(from: "Pat Clerk <clerk@sampleton.example>")])
        #expect(!first.isError)
        #expect(dayString(fixture.overdue.lastReplyAt) == "2026-11-13")
        #expect(first["last_reply_date"]?.stringValue == "2026-11-13")
        #expect(first["counted_as_reply"]?.boolValue == true)
        #expect(first["warnings"] == nil)
        // An older message filed later doesn't move it back.
        let older = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": email(from: "clerk@sampleton.example", date: "Mon, 2 Nov 2026 09:00:00 -0500")])
        #expect(!older.isError)
        #expect(dayString(fixture.overdue.lastReplyAt) == "2026-11-13")
        let detail = await fixture.call("get_request", ["request": fixture.overdueID])
        #expect(detail["dates"]?["last_reply"]?.stringValue == "2026-11-13")
    }

    @Test("The follow-up date counts from the reply once the deadline has passed")
    func followUpFromReply() async {
        let fixture = fixture()
        // Due October 13 and long overdue: follow-up was the next day.
        let before = await fixture.call("get_request", ["request": fixture.overdueID])
        #expect(before["follow_up_date"]?.stringValue == "2026-10-14")
        _ = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": email(from: "clerk@sampleton.example")])
        // Twenty business days after November 13, on New Jersey's calendar.
        let after = await fixture.call("get_request", ["request": fixture.overdueID])
        #expect(after["follow_up_date"]?.stringValue == "2026-12-15")
    }

    @Test("Mail the requester sent is filed as sent and is not a reply")
    func outgoing() async {
        let fixture = fixture()
        let result = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": email(from: "Jordan Sample <jordan@requester.example>", to: "clerk@sampleton.example")])
        #expect(!result.isError)
        #expect(result["direction"]?.stringValue == "outgoing")
        #expect(result["counted_as_reply"]?.boolValue == false)
        #expect(result["warnings"] == nil)
        #expect(fixture.overdue.lastReplyAt == nil)
        let asReply = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": email(from: "jordan@requester.example", to: "clerk@sampleton.example"), "reply_kind": "acknowledgement"])
        #expect(asReply.errorCode == "invalid_arguments")
    }

    @Test("An acknowledgement email marks the request acknowledged and records the agency's number, in one call")
    func acknowledgement() async throws {
        let fixture = fixture()
        #expect(fixture.fresh.statusKey == BuiltInStatus.submitted.rawValue)
        #expect(fixture.fresh.confirmationNumber.isEmpty)
        let result = await fixture.call("file_correspondence", [
            "request": fixture.freshID,
            "raw_message": email(from: "records@examplesheriff.example", subject: "Receipt of your request ECSO-77", date: "Mon, 16 Nov 2026 09:30:00 -0500"),
            "reply_kind": "acknowledgement", "confirmation_number": "ECSO-77", "summary": "Received; a response will follow.",
        ])
        #expect(!result.isError)
        #expect(fixture.fresh.statusKey == BuiltInStatus.acknowledged.rawValue)
        #expect(dayString(fixture.fresh.acknowledgedAt) == "2026-11-16")
        #expect(fixture.fresh.confirmationNumber == "ECSO-77")
        #expect(dayString(fixture.fresh.lastReplyAt) == "2026-11-16")
        #expect(result["request"]?["confirmation_number"]?.stringValue == "ECSO-77")
        #expect(result["request"]?["status"]?["key"]?.stringValue == "acknowledged")
        let entry = try #require(fixture.fresh.eventList.first { $0.kindRaw == TimelineEventKind.acknowledged.rawValue })
        #expect(entry.detail.contains("Confirmation number ECSO-77"))
        // The request can now be found by the agency's number.
        let found = await fixture.call("get_request", ["request": "ECSO-77"])
        #expect(found["id"]?.stringValue == fixture.fresh.uid.uuidString)
    }

    @Test("confirmation_number alone records the number and says where it came from")
    func confirmationOnly() async throws {
        let fixture = fixture()
        let result = await fixture.call("file_correspondence", [
            "request": fixture.freshID,
            "raw_message": email(from: "records@examplesheriff.example", subject: "Reference ECSO-78", date: "Mon, 16 Nov 2026 09:30:00 -0500"),
            "confirmation_number": "ECSO-78",
        ])
        #expect(!result.isError)
        #expect(fixture.fresh.confirmationNumber == "ECSO-78")
        #expect(fixture.fresh.statusKey == BuiltInStatus.submitted.rawValue)
        #expect(fixture.fresh.eventList.contains { $0.title == "Confirmation Number Recorded" && $0.detail.contains("ECSO-78") })
    }

    @Test("record_reply can set the confirmation number too")
    func recordReplyConfirmation() async {
        let fixture = fixture()
        let result = await fixture.call("record_reply", ["request": fixture.freshID, "kind": "acknowledgement", "date": "2026-11-16", "confirmation_number": " ECSO-79 "])
        #expect(!result.isError)
        #expect(fixture.fresh.confirmationNumber == "ECSO-79")
        #expect(fixture.fresh.statusKey == BuiltInStatus.acknowledged.rawValue)
        #expect(dayString(fixture.fresh.lastReplyAt) == "2026-11-16")
        let blank = await fixture.call("record_reply", ["request": fixture.freshID, "kind": "other", "confirmation_number": "  "])
        #expect(blank.errorCode == "invalid_arguments")
    }

    @Test("An email from another agency is filed with a warning and doesn't count as a reply")
    func agencyMismatch() async throws {
        let fixture = fixture()
        let result = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": email(from: "Records Unit <records@examplesheriff.example>", subject: "Use of force reports")])
        #expect(!result.isError)
        #expect(fixture.overdue.emailList.count == 1)
        #expect(fixture.overdue.lastReplyAt == nil)
        #expect(result["counted_as_reply"]?.boolValue == false)
        let warning = try #require(result["warnings"]?.arrayValue?.first)
        #expect(warning["code"]?.stringValue == "agency_mismatch")
        #expect(warning["counterparty"]?.stringValue == "records@examplesheriff.example")
        #expect(warning["message"]?.stringValue?.contains("Borough of Sampleton") == true)
        // It names the request whose agency the sender does match.
        let candidates = warning["requests_that_match"]?.arrayValue?.compactMap { $0["id"]?.stringValue } ?? []
        #expect(candidates == [fixture.fresh.uid.uuidString])
    }

    @Test("With a warning, recording a reply or a confirmation number is refused unless allow_mismatch")
    func misfileRefused() async {
        let fixture = fixture()
        let message = email(from: "records@examplesheriff.example", subject: "Receipt")
        let refused = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": message, "reply_kind": "acknowledgement"])
        #expect(refused.errorCode == "possible_misfile")
        #expect(fixture.overdue.emailList.isEmpty)
        #expect(fixture.overdue.lastReplyAt == nil)
        let number = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": message, "confirmation_number": "ECSO-80"])
        #expect(number.errorCode == "possible_misfile")
        #expect(fixture.overdue.confirmationNumber == "SAMP-1001")
        let allowed = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": message, "reply_kind": "other", "allow_mismatch": true])
        #expect(!allowed.isError)
        #expect(fixture.overdue.emailList.count == 1)
        #expect(dayString(fixture.overdue.lastReplyAt) == "2026-11-13")
        #expect(allowed["warnings"]?.arrayValue?.count == 1)
    }

    @Test("A reply in the request's thread, or one naming its number, raises no warning whoever sent it")
    func threadAndNumber() async {
        let fixture = fixture()
        let first = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": email(from: "clerk@sampleton.example", id: "thread-1")])
        #expect(first["warnings"] == nil)
        let counsel = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": email(from: "counsel@lawfirm.example", date: "Sat, 14 Nov 2026 10:00:00 -0500", inReplyTo: "thread-1")])
        #expect(!counsel.isError)
        #expect(counsel["warnings"] == nil)
        #expect(dayString(fixture.overdue.lastReplyAt) == "2026-11-14")
        let portal = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": email(from: "no-reply@recordsportal.example", subject: "Request SAMP-1001 received", date: "Sun, 15 Nov 2026 10:00:00 -0500")])
        #expect(portal["warnings"] == nil)
        #expect(dayString(fixture.overdue.lastReplyAt) == "2026-11-15")
    }

    @Test("An email naming another request's confirmation number is flagged")
    func otherRequestNumber() async throws {
        let fixture = fixture()
        // Two requests to one agency: the mix-up addresses can't catch.
        fixture.fresh.agency = fixture.borough
        fixture.fresh.confirmationNumber = "SAMP-2002"
        let result = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": email(from: "clerk@sampleton.example", subject: "Acknowledgement: SAMP-2002")])
        #expect(!result.isError)
        let warning = try #require(result["warnings"]?.arrayValue?.first)
        #expect(warning["code"]?.stringValue == "other_request_number")
        #expect(warning["requests_named"]?.arrayValue?.first?["id"]?.stringValue == fixture.fresh.uid.uuidString)
        #expect(result["counted_as_reply"]?.boolValue == false)
        #expect(fixture.overdue.lastReplyAt == nil)
        // Naming both numbers, or this request's own, is fine.
        let both = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": email(from: "clerk@sampleton.example", subject: "SAMP-1001 and SAMP-2002")])
        #expect(both["warnings"] == nil)
    }

    @Test("With no addresses on the request there is nothing to warn about")
    func nothingToCompare() async {
        let fixture = AssistantFixture()
        let result = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": email(from: "anyone@anywhere.example")])
        #expect(!result.isError)
        #expect(result["warnings"] == nil)
        #expect(dayString(fixture.overdue.lastReplyAt) == "2026-11-13")
    }

    @Test("A message dated in the future doesn't move the last reply")
    func futureDate() async {
        let fixture = fixture()
        let result = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": email(from: "clerk@sampleton.example", date: "Fri, 13 Nov 2037 10:00:00 -0500")])
        #expect(!result.isError)
        #expect(fixture.overdue.lastReplyAt == nil)
    }
}

@Suite("Tracker: due dates and chasing")
@MainActor
struct AssistantDeadlineTrackingTests {
    @Test("get_request says whether the deadline has passed and the first day to chase")
    func chaseFields() async {
        let fixture = AssistantFixture()
        let detail = await fixture.call("get_request", ["request": fixture.freshID])
        #expect(detail["due_date"]?.stringValue == "2026-11-25")
        #expect(detail["due_basis"]?.stringValue == "statutory")
        #expect(detail["deadline"]?["state"]?.stringValue == "pending")
        #expect(detail["deadline"]?["past_due"]?.boolValue == false)
        // November 26 and 27 are closed: the first day to chase is Monday.
        #expect(detail["deadline"]?["earliest_chase_date"]?.stringValue == "2026-11-30")
        #expect(detail["follow_up_date"]?.stringValue == "2026-11-30")
        let late = await fixture.call("get_request", ["request": fixture.overdueID])
        #expect(late["deadline"]?["past_due"]?.boolValue == true)
        #expect(late["deadline"]?["earliest_chase_date"]?.stringValue == "2026-10-14")
    }

    @Test("A request due today is not overdue and is not in the overdue list")
    func dueTodayIsNotOverdue() async {
        let fixture = AssistantFixture()
        let result = await fixture.call("update_request", ["request": fixture.freshID, "deadline_override": "2026-11-16"])
        #expect(result["request"]?["deadline"]?["state"]?.stringValue == "due_today")
        #expect(result["request"]?["deadline"]?["past_due"]?.boolValue == false)
        #expect(result["request"]?["deadline"]?["earliest_chase_date"]?.stringValue == "2026-11-17")
        #expect(result["request"]?["due_basis"]?.stringValue == "manual-override")
        let overdue = await fixture.call("search_requests", ["overdue": true])
        let ids = overdue["requests"]?.arrayValue?.compactMap { $0["id"]?.stringValue } ?? []
        #expect(ids == [fixture.overdue.uid.uuidString])
    }

    @Test("A later date the agency gave becomes the due date; an earlier one doesn't")
    func agencyStatedDate() async {
        let fixture = AssistantFixture()
        let later = await fixture.call("update_request", ["request": fixture.freshID, "agency_stated_due_date": "2026-12-01"])
        #expect(later["request"]?["due_date"]?.stringValue == "2026-12-01")
        #expect(later["request"]?["due_basis"]?.stringValue == "agency-stated")
        #expect(later["request"]?["deadline"]?["earliest_chase_date"]?.stringValue == "2026-12-02")
        #expect(later["request"]?["follow_up_date"]?.stringValue == "2026-12-02")
        let detail = await fixture.call("get_request", ["request": fixture.freshID])
        #expect(detail["dates"]?["statutory_due"]?.stringValue == "2026-11-25")
        #expect(detail["dates"]?["agency_stated_due"]?.stringValue == "2026-12-01")
        let earlier = await fixture.call("update_request", ["request": fixture.freshID, "agency_stated_due_date": "2026-11-20"])
        #expect(earlier["request"]?["due_date"]?.stringValue == "2026-11-25")
        #expect(earlier["request"]?["due_basis"]?.stringValue == "statutory")
    }

    @Test("set_follow_up refuses a day on or before the due date")
    func followUpGuard() async throws {
        let fixture = AssistantFixture()
        for day in ["2026-11-20", "2026-11-25"] {
            let refused = await fixture.call("set_follow_up", ["request": fixture.freshID, "date": .string(day)])
            #expect(refused.errorCode == "before_due_date", "\(day)")
            #expect(refused["error"]?["details"]?["earliest_chase_date"]?.stringValue == "2026-11-30")
            #expect(refused["error"]?["details"]?["due_date"]?.stringValue == "2026-11-25")
        }
        #expect(fixture.fresh.followUpOverrideAt == nil)
        let allowed = await fixture.call("set_follow_up", ["request": fixture.freshID, "date": "2026-11-30"])
        #expect(!allowed.isError)
        #expect(dayString(fixture.fresh.followUpOverrideAt) == "2026-11-30")
        let cleared = await fixture.call("set_follow_up", ["request": fixture.freshID, "date": nil])
        #expect(!cleared.isError)
    }

    @Test("set_follow_up before the due date needs a reason, which goes on the timeline")
    func followUpWithReason() async {
        let fixture = AssistantFixture()
        let result = await fixture.call("set_follow_up", ["request": fixture.freshID, "date": "2026-11-20", "before_due_reason": "The clerk asked for a call about the fee estimate."])
        #expect(!result.isError)
        #expect(dayString(fixture.fresh.followUpOverrideAt) == "2026-11-20")
        #expect(fixture.fresh.eventList.contains { $0.title == "Follow-Up Before the Due Date" && $0.detail.contains("fee estimate") })
    }

    @Test("set_follow_up is free on a request with no deadline running")
    func followUpNoDeadline() async {
        let fixture = AssistantFixture()
        _ = await fixture.call("update_request", ["request": fixture.freshID, "law": "other"])
        let result = await fixture.call("set_follow_up", ["request": fixture.freshID, "date": "2026-11-18"])
        #expect(!result.isError)
    }
}

@Suite("Tracker: an agency's closed days")
@MainActor
struct AssistantAgencyClosureTests {
    @Test("update_agency closed_days recounts the due date of the agency's open requests")
    func closedDays() async throws {
        let fixture = AssistantFixture()
        #expect(dayString(fixture.fresh.statutoryDueAt) == "2026-11-25")
        let result = await fixture.call("update_agency", ["agency": .string(fixture.sheriff.assistantID), "closed_days": "2026-11-25 Staff training\n2026-11-25"])
        #expect(!result.isError)
        #expect(fixture.sheriff.closedDays == "2026-11-25 Staff training")
        // November 25 closed, then the holiday and the day after: Monday.
        #expect(dayString(fixture.fresh.statutoryDueAt) == "2026-11-30")
        let recounted = result["due_dates_recounted"]?.arrayValue?.compactMap { $0["id"]?.stringValue } ?? []
        #expect(recounted == [fixture.fresh.uid.uuidString])
        let entry = try #require(fixture.fresh.eventList.first { $0.title == "Due Date Recounted" })
        #expect(entry.detail.contains("Nov 30, 2026"))
        #expect(entry.detail.contains("was Nov 25, 2026"))
        // The other agency's request is untouched.
        #expect(dayString(fixture.overdue.statutoryDueAt) == "2026-10-13")

        let agency = await fixture.call("get_agency", ["agency": .string(fixture.sheriff.assistantID)])
        #expect(agency["closed_days"]?.arrayValue?.first?["date"]?.stringValue == "2026-11-25")
        #expect(agency["closed_days"]?.arrayValue?.first?["name"]?.stringValue == "Staff training")

        let cleared = await fixture.call("update_agency", ["agency": .string(fixture.sheriff.assistantID), "closed_days": ""])
        #expect(!cleared.isError)
        #expect(dayString(fixture.fresh.statutoryDueAt) == "2026-11-25")
    }

    @Test("closed_days must be dates")
    func invalid() async {
        let fixture = AssistantFixture()
        let result = await fixture.call("update_agency", ["agency": .string(fixture.sheriff.assistantID), "closed_days": "the day after Thanksgiving"])
        #expect(result.errorCode == "invalid_arguments")
        #expect(fixture.sheriff.closedDays.isEmpty)
    }

    @Test("A new request to an agency with closed days counts them")
    func newRequest() async {
        let fixture = AssistantFixture()
        _ = await fixture.call("update_agency", ["agency": .string(fixture.borough.assistantID), "closed_days": "2026-11-18"])
        let result = await fixture.call("create_request", ["title": "Zoning board resolutions", "agency": "Borough of Sampleton", "workspace": .string(fixture.workspace.assistantID), "filed_date": "2026-11-16"])
        #expect(!result.isError)
        // Without the closed day it would be November 25.
        #expect(result["request"]?["due_date"]?.stringValue == "2026-11-30")
    }

    @Test("Moving an open request to another agency counts that agency's closed days")
    func changeAgency() async {
        let fixture = AssistantFixture()
        _ = await fixture.call("update_agency", ["agency": .string(fixture.borough.assistantID), "closed_days": "2026-11-18"])
        let result = await fixture.call("update_request", ["request": fixture.freshID, "agency": .string(fixture.borough.assistantID)])
        #expect(!result.isError)
        #expect(result["request"]?["due_date"]?.stringValue == "2026-11-30")
    }

    @Test("Resolved requests keep the dates they had")
    func resolvedUntouched() async {
        let fixture = AssistantFixture()
        _ = await fixture.call("record_response", ["request": fixture.freshID, "outcome": "complete", "date": "2026-11-16"])
        let result = await fixture.call("update_agency", ["agency": .string(fixture.sheriff.assistantID), "closed_days": "2026-11-25"])
        #expect(!result.isError)
        #expect(dayString(fixture.fresh.statutoryDueAt) == "2026-11-25")
        #expect(result["due_dates_recounted"]?.arrayValue?.isEmpty == true)
    }
}
