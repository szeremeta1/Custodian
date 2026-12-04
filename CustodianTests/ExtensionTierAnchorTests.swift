//
//  ExtensionTierAnchorTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Extension tiers counted in calendar days or from a day other than
//  submission (Pennsylvania's 30 days after the five business days, New
//  York's 20 business days from acknowledgment), and late-notice wording
//  that belongs to the tier's own law.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

private let calendar = Calendar(identifier: .gregorian)

private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

/// A stand-in law with a 5-business-day clock on the New Jersey calendar
/// and one tier per anchor, so the arithmetic is tested without depending
/// on any real state's provider.
private struct AnchorTestLaw: PublicRecordsLaw {
    static let lawID = "test-anchor"
    var id: String { Self.lawID }
    var displayName: String { "Anchor Test Law" }
    var citation: String { "Test § 1" }
    var jurisdiction: Jurisdiction { Jurisdiction(code: "US-TEST", name: "Test", level: .state) }
    var terminology: LawTerminology {
        LawTerminology(statuteShortName: "TL", requestNoun: "Request", custodianTitle: "Officer",
                       denialTerm: "Denial", appealVenues: [])
    }
    var responsePeriod: ResponsePeriod { .businessDays(5) }
    var holidayProvider: any HolidayProvider { NewJerseyHolidayProvider() }
    var submissionMethods: [SubmissionMethod] { [.email] }
    var forms: [FormDescriptor] { [] }
    var appealOptions: [AppealVenue] { [] }
    var appealGuidance: String { "" }
    var practiceNotes: [String] { [] }
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(id: "after-deadline", name: "Thirty days after the deadline",
                          window: .calendarDays(30), anchor: .originalDeadline, citation: "Test § 2"),
            ExtensionTier(id: "from-notice", name: "Twenty business days from notice",
                          window: .businessDays(20), anchor: .notice, citation: "Test § 3"),
        ]
    }
    func validate(_ draft: RequestDraft) -> [ValidationIssue] { [] }
}

@Suite("Extension tier windows and anchors")
@MainActor
struct ExtensionTierAnchorTests {
    let engine = DeadlineEngine(
        lawRegistry: LawRegistry(laws: [AnchorTestLaw(), NewJerseyOPRA(), FederalFOIA()]),
        calendar: calendar
    )

    private func tier(_ id: String) -> ExtensionTier {
        AnchorTestLaw().extensionTiers.first { $0.id == id }!
    }

    @Test("Business-day tiers from submission keep their total; other tiers have none")
    func totalBusinessDays() {
        #expect(NewJerseyOPRA().extensionTiers.map(\.totalBusinessDays) == [14, nil, 14])
        #expect(tier("after-deadline").totalBusinessDays == nil)
        #expect(tier("from-notice").totalBusinessDays == nil)
    }

    @Test("A calendar-day tier counts from the original deadline")
    func calendarDaysFromOriginalDeadline() {
        // Submitted Monday June 1, 2026: five NJ business days is Monday
        // June 8; thirty calendar days later is Wednesday July 8.
        let due = engine.extensionDueDate(
            forSubmissionOn: date(2026, 6, 1), tier: tier("after-deadline"), lawID: AnchorTestLaw.lawID
        )
        #expect(due == date(2026, 7, 8))
    }

    @Test("A calendar-day tier ending on a weekend moves to the next business day")
    func calendarDaysLastDayRule() {
        // Submitted Tuesday June 2, 2026: deadline Tuesday June 9; thirty
        // days later is Thursday July 9. Submitted Thursday June 4:
        // deadline Thursday June 11, plus thirty is Saturday July 11, so
        // the extension runs to Monday July 13.
        #expect(engine.extensionDueDate(
            forSubmissionOn: date(2026, 6, 2), tier: tier("after-deadline"), lawID: AnchorTestLaw.lawID
        ) == date(2026, 7, 9))
        #expect(engine.extensionDueDate(
            forSubmissionOn: date(2026, 6, 4), tier: tier("after-deadline"), lawID: AnchorTestLaw.lawID
        ) == date(2026, 7, 13))
    }

    @Test("A calendar-day tier landing on a holiday moves past it")
    func calendarDaysHoliday() {
        // Submitted Wednesday October 21, 2026: deadline Wednesday October
        // 28; thirty days later is Friday November 27, the day after
        // Thanksgiving, which New Jersey's calendar counts as closed, so
        // the extension runs to Monday November 30. Submitted Tuesday
        // October 20: deadline Tuesday October 27, plus thirty is
        // Thanksgiving, Thursday November 26, and again Monday November 30.
        #expect(engine.extensionDueDate(
            forSubmissionOn: date(2026, 10, 21), tier: tier("after-deadline"), lawID: AnchorTestLaw.lawID
        ) == date(2026, 11, 30))
        #expect(engine.extensionDueDate(
            forSubmissionOn: date(2026, 10, 20), tier: tier("after-deadline"), lawID: AnchorTestLaw.lawID
        ) == date(2026, 11, 30))
    }

    @Test("A notice-anchored tier counts from the notice date")
    func fromNotice() {
        // Notice Wednesday June 3, 2026; twenty NJ business days skips
        // Juneteenth (third Friday, June 19) and lands Thursday July 2.
        let due = engine.extensionDueDate(
            forSubmissionOn: date(2026, 6, 1), tier: tier("from-notice"),
            lawID: AnchorTestLaw.lawID, noticeOn: date(2026, 6, 3)
        )
        #expect(due == date(2026, 7, 2))
    }

    @Test("A notice-anchored tier without a notice counts from the original deadline")
    func fromNoticeFallback() {
        // Deadline Monday June 8, 2026; twenty business days skipping
        // Juneteenth and Independence Day (observed Friday July 3) is
        // Wednesday July 8.
        let due = engine.extensionDueDate(
            forSubmissionOn: date(2026, 6, 1), tier: tier("from-notice"), lawID: AnchorTestLaw.lawID
        )
        #expect(due == date(2026, 7, 8))
    }

    @Test("Submission-anchored tiers are unchanged by a notice date")
    func submissionIgnoresNotice() {
        let redaction = NewJerseyOPRA().extensionTiers.first { $0.id == "nj-redaction" }!
        let withNotice = engine.extensionDueDate(
            forSubmissionOn: date(2026, 6, 1), tier: redaction,
            lawID: NewJerseyOPRA.lawID, noticeOn: date(2026, 6, 5)
        )
        #expect(withNotice == date(2026, 6, 22))
    }

    @Test("Unknown laws have no extension date")
    func unknownLaw() {
        #expect(engine.extensionDueDate(
            forSubmissionOn: date(2026, 6, 1), tier: tier("after-deadline"), lawID: "nope"
        ) == nil)
    }
}

@Suite("Late extension notice wording")
@MainActor
struct LateNoticeWordingTests {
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

    @Test("OPRA tiers carry the c. 16 deemed-denial consequence")
    func opraConsequence() {
        for tier in NewJerseyOPRA().extensionTiers {
            #expect(tier.lateNoticeConsequence.contains("P.L. 2024, c. 16"))
        }
    }

    @Test("A late FOIA notice is flagged without citing New Jersey law")
    func foiaLateNoticeDoesNotCiteOPRA() {
        let environment = makeEnvironment()
        let context = environment.modelContainer.mainContext
        let foia = environment.lawRegistry.law(id: FederalFOIA.lawID)!
        let tier = foia.extensionTiers.first!

        let request = environment.workflow.createRequest(
            title: "Field office records", in: nil, agency: nil, context: context
        )
        request.lawID = FederalFOIA.lawID
        environment.workflow.markSubmitted(request, on: date(2026, 6, 1), method: .portal, context: context)
        let originalDue = request.statutoryDueAt!
        let lateNotice = calendar.date(byAdding: .day, value: 3, to: originalDue)!

        environment.workflow.grantExtension(
            request, until: date(2026, 8, 3), tier: tier, noticeOn: lateNotice, context: context
        )

        #expect(request.extensionNoticeWasLate)
        let detail = request.eventList.first { $0.kind == .extensionGranted }?.detail ?? ""
        #expect(detail.contains("after the original response deadline"))
        #expect(!detail.contains("P.L. 2024"))
        #expect(!detail.contains("deemed denial"))
    }
}
