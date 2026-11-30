//
//  OPRA2024Tests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The 2024 OPRA reform features: statutory extension tiers with notice
//  compliance, the c.16 request linter, the correspondence tripwire, and
//  the exemption ledger.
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

// MARK: - Extension tiers

@Suite("OPRA 2024 extension tiers")
@MainActor
struct ExtensionTierTests {
    let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)

    @Test("OPRA exposes the three c.16 tracks; FOIA exposes unusual circumstances")
    func tiersExist() {
        let opra = LawRegistry.standard().law(id: NewJerseyOPRA.lawID)!
        // The ids are persisted on requests, so "nj-redaction" keeps its id
        // although the track it names is the Daniel's Law review.
        #expect(opra.extensionTiers.map(\.id) == ["nj-redaction", "nj-storage", "nj-commercial"])
        #expect(opra.extensionTiers.map(\.totalBusinessDays) == [14, nil, 14])
        #expect(opra.extensionTiers[0].name.contains("Daniel's Law"))
        // 47:1A-5(i): storage or archive runs up to 21 business days from
        // the date the requestor is advised, not from submission.
        #expect(opra.extensionTiers[1].window == .businessDays(21))
        #expect(opra.extensionTiers[1].anchor == .notice)

        let foia = LawRegistry.standard().law(id: FederalFOIA.lawID)!
        #expect(foia.extensionTiers.map(\.id) == ["foia-unusual"])
        #expect(foia.extensionTiers.first?.totalBusinessDays == 30)
    }

    @Test("The Daniel's Law tier computes 14 business days on the NJ calendar")
    func redactionTierDate() {
        let opra = LawRegistry.standard().law(id: NewJerseyOPRA.lawID)!
        let tier = opra.extensionTiers.first { $0.id == "nj-redaction" }!
        // Submitted Monday June 1, 2026; NJ Juneteenth (third Friday) is
        // June 19, so day 14 lands Monday June 22.
        let due = engine.extensionDueDate(
            forSubmissionOn: date(2026, 6, 1), tier: tier, lawID: NewJerseyOPRA.lawID
        )
        #expect(due == date(2026, 6, 22))
    }

    @Test("Granting a tiered extension stamps the tier and flags late notice")
    func tieredExtensionWorkflow() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let opra = environment.lawRegistry.law(id: NewJerseyOPRA.lawID)!
        let tier = opra.extensionTiers.first { $0.id == "nj-storage" }!

        let request = environment.workflow.createRequest(
            title: "Archived minutes", in: nil, agency: nil, context: context
        )
        environment.workflow.markSubmitted(request, on: date(2026, 6, 1), method: .email, context: context)
        let originalDue = request.statutoryDueAt!

        // Notice arrives AFTER the original seven-day window.
        let lateNotice = calendar.date(byAdding: .day, value: 3, to: originalDue)!
        let newDate = environment.deadlineEngine.extensionDueDate(
            forSubmissionOn: date(2026, 6, 1), tier: tier, lawID: NewJerseyOPRA.lawID, noticeOn: lateNotice
        )!
        environment.workflow.grantExtension(
            request, until: newDate, tier: tier, noticeOn: lateNotice, context: context
        )

        #expect(request.extensionTierID == "nj-storage")
        #expect(request.extensionNoticeOn == lateNotice)
        #expect(request.extensionNoticeWasLate)
        #expect(request.effectiveDueDate == newDate)

        let extensionEvent = request.eventList.first { $0.kind == .extensionGranted }
        #expect(extensionEvent?.detail.contains("deemed denial") == true)
        #expect(extensionEvent?.detail.contains(tier.name) == true)
    }

    @Test("The storage tier runs 21 business days from the notice")
    func storageFromNotice() {
        let opra = LawRegistry.standard().law(id: NewJerseyOPRA.lawID)!
        let tier = opra.extensionTiers.first { $0.id == "nj-storage" }!
        // Notice Friday June 5, 2026; 21 NJ business days skip Juneteenth
        // (June 19) and Independence Day observed (Friday July 3) and land
        // Wednesday July 8.
        let due = engine.extensionDueDate(
            forSubmissionOn: date(2026, 6, 1), tier: tier, lawID: NewJerseyOPRA.lawID, noticeOn: date(2026, 6, 5)
        )
        #expect(due == date(2026, 7, 8))
    }

    @Test("Both venues have the statutory 45-day window (47:1A-6)")
    func appealWindows() {
        let opra = NewJerseyOPRA()
        #expect(opra.appealOptions.map(\.filingWindow) == [.calendarDays(45), .calendarDays(45)])
        // Denied Monday June 1, 2026: day 45 is Thursday July 16.
        let grc = engine.appealFilingDeadline(
            deniedOn: date(2026, 6, 1), window: opra.appealOptions[0].filingWindow, lawID: NewJerseyOPRA.lawID
        )
        #expect(grc == date(2026, 7, 16))
    }

    @Test("Every requester certifies commercial purpose and any legal proceeding")
    func certifications() {
        let forms = NewJerseyOPRA().forms
        #expect(forms.first { $0.id == "nj-opra-commercial-certification" }?.isRequired == true)
        #expect(forms.first { $0.id == "nj-opra-legal-proceeding-certification" }?.isRequired == true)
    }

    @Test("Timely notice is not flagged")
    func timelyNotice() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let opra = environment.lawRegistry.law(id: NewJerseyOPRA.lawID)!
        let tier = opra.extensionTiers.first { $0.id == "nj-redaction" }!

        let request = environment.workflow.createRequest(
            title: "Redacted reports", in: nil, agency: nil, context: context
        )
        environment.workflow.markSubmitted(request, on: date(2026, 6, 1), method: .email, context: context)
        environment.workflow.grantExtension(
            request, until: date(2026, 6, 22), tier: tier,
            noticeOn: date(2026, 6, 5), context: context
        )
        #expect(!request.extensionNoticeWasLate)
        let extensionEvent = request.eventList.first { $0.kind == .extensionGranted }
        #expect(extensionEvent?.detail.contains("deemed denial") == false)
    }
}

// MARK: - Request linter

@Suite("OPRA 2024 request linter")
struct RequestLinterTests {
    let law = NewJerseyOPRA()

    private func draft(_ body: String, requester: String = "Jordan Rivera") -> RequestDraft {
        RequestDraft(
            title: "Test", bodyText: body, agencyName: "Borough of Fair Haven",
            requesterName: requester
        )
    }

    @Test("Correspondence requests without a time period draw a warning")
    func correspondenceRule() {
        let issues = law.validate(draft("All emails between the mayor and the administrator."))
        #expect(issues.contains {
            $0.severity == .warning && $0.message.contains("Correspondence")
        })
        // Adding a discrete period downgrades it to a note.
        let bounded = law.validate(draft("Emails between the mayor and the administrator, January–March 2026."))
        #expect(bounded.contains { $0.severity == .info && $0.message.contains("Correspondence") })
        #expect(!bounded.contains { $0.severity == .warning && $0.message.contains("Correspondence") })
    }

    @Test("Text messages fall under the correspondence rule, worded as the statute is")
    func correspondenceWording() {
        let issues = law.validate(draft("Text messages sent by the borough administrator."))
        let issue = issues.first { $0.message.contains("Correspondence") }
        #expect(issue?.suggestion?.contains("job title or accounts") == true)
    }

    @Test("Body-worn camera requests aren't held to the security-footage rule")
    func bodyCameraIsNotSecurityFootage() {
        let issues = law.validate(draft("Body-worn camera recordings of the arrest on Main Street."))
        #expect(!issues.contains { $0.message.contains("footage") })
    }

    @Test("Open-ended footage requests draw a warning")
    func footageRule() {
        let issues = law.validate(draft("Any security camera footage from the municipal lot."))
        #expect(issues.contains {
            $0.severity == .warning && $0.message.contains("footage")
        })
    }

    @Test("Anonymous requests are flagged for losing appeal rights")
    func anonymousRule() {
        let anonymous = law.validate(draft("Meeting minutes from March 2026.", requester: ""))
        #expect(anonymous.contains { $0.message.contains("anonymous") })

        let named = law.validate(draft("Meeting minutes from March 2026."))
        #expect(!named.contains { $0.message.contains("anonymous") })
    }
}

// MARK: - Correspondence tripwire

@Suite("Correspondence tripwire")
struct TripwireTests {
    @Test("Still-interested letters are detected with their response window")
    func stillInterested() {
        let detection = CorrespondenceTripwire.scan(
            "Please confirm that you are still interested in the processing of your request. If we do not hear from you within 30 days, your request will be closed."
        )
        #expect(detection?.kind == .stillInterested)
        #expect(detection?.responseDays == 30)
    }

    @Test("Scope-narrowing and closure letters are classified")
    func otherKinds() {
        let scope = CorrespondenceTripwire.scan(
            "We ask that you narrow the scope of your request to a specific office."
        )
        #expect(scope?.kind == .scopeNarrowing)

        let closure = CorrespondenceTripwire.scan(
            "Absent a response, your request will be administratively closed within ten working days."
        )
        #expect(closure?.kind == .closureWarning)
        #expect(closure?.responseDays == 10)
    }

    @Test("Ordinary correspondence does not trip the wire")
    func ordinaryMail() {
        #expect(CorrespondenceTripwire.scan(
            "Your request has been received and assigned tracking number 2026-100. We will respond in due course."
        ) == nil)
    }

    @Test("Short windows draw the OGIS objection into the guidance")
    func shortWindowGuidance() {
        let detection = CorrespondenceTripwire.scan(
            "Please respond within 10 days if you remain interested in this request."
        )
        #expect(detection?.guidance.contains("30 working days") == true)
    }
}

// MARK: - Exemption ledger

@Suite("Exemption ledger")
@MainActor
struct ExemptionLedgerTests {
    @Test("Claims are recorded, linked to appeals, and settled by decisions")
    func ledgerLifecycle() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let request = environment.workflow.createRequest(
            title: "Internal affairs file", in: nil, agency: nil, context: context
        )
        request.lawID = FederalFOIA.lawID
        environment.workflow.markSubmitted(request, on: date(2026, 5, 1), method: .portal, context: context)

        let claim = environment.workflow.recordExemption(
            code: "foia-b5", name: "(b)(5) Deliberative process / privileges",
            on: request, context: context
        )
        #expect(request.exemptionList.count == 1)
        #expect(claim.outcome == .pending)
        #expect(request.eventList.contains { $0.title == "Exemption Claimed" })

        // Starting an appeal adopts the pending claim…
        let venue = environment.lawRegistry.law(id: FederalFOIA.lawID)!
            .appealOptions.first { $0.id == "foia-agency-appeal" }!
        let appeal = environment.workflow.startAppeal(
            for: request, venue: venue, deniedOn: date(2026, 6, 1), context: context
        )
        #expect(claim.appeal === appeal)

        // …and a clear win releases it.
        environment.workflow.markAppealFiled(appeal, on: date(2026, 6, 5), context: context)
        environment.workflow.recordAppealDecision(
            appeal, outcome: .accessGranted, on: date(2026, 7, 1), context: context
        )
        #expect(claim.outcome == .released)
    }

    @Test("Dashboard win rates roll up per exemption code")
    func winRates() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        for outcomeRaw in ["released", "sustained", "pending"] {
            let request = environment.workflow.createRequest(
                title: "Request \(outcomeRaw)", in: nil, agency: nil, context: context
            )
            let claim = environment.workflow.recordExemption(
                code: "foia-b7", name: "(b)(7) Law-enforcement records",
                on: request, context: context
            )
            claim.outcomeRaw = outcomeRaw
        }
        try? context.save()

        let requests = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        let metrics = DashboardMetrics(
            requests: requests,
            statusCatalog: environment.statusCatalog,
            agenda: environment.agenda.agenda(for: requests)
        )
        let stat = metrics.exemptionStats.first { $0.code == "foia-b7" }
        #expect(stat?.claims == 3)
        #expect(stat?.challenged == 2)
        #expect(stat?.wins == 1)
        #expect(stat?.winRate == 0.5)
    }
}
