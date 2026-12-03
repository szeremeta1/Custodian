//
//  SeedService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  First-launch content: the status catalog, the built-in OPRA template
//  library, and a starter workspace. Seeding is idempotent — it only fills
//  gaps, never duplicates or overwrites user edits.
//

import Foundation
import SwiftData

@MainActor
enum SeedService {
    static func seedIfNeeded(context: ModelContext, defaults: UserDefaults = .standard) {
        seedStatusesIfNeeded(context: context)
        seedTemplatesIfNeeded(context: context)
        seedDefaultWorkspaceIfNeeded(context: context)
        runDataFixups(context: context, defaults: defaults)
        recomputeAppealDeadlinesIfNeeded(context: context, defaults: defaults)
        upgradeUneditedTemplatesIfNeeded(context: context, defaults: defaults)
        recountOpenDeadlinesIfNeeded(context: context, defaults: defaults)
        try? context.save()
    }

    // MARK: Statuses

    private static func seedStatusesIfNeeded(context: ModelContext) {
        let existing = (try? context.fetch(FetchDescriptor<StatusDefinition>())) ?? []
        let byKey = Dictionary(existing.map { ($0.key, $0) }) { first, _ in first }

        // Insert any built-ins added since the store was created, and keep
        // built-in ordering canonical. Custom statuses sort after built-ins.
        for (index, status) in BuiltInStatus.allCases.enumerated() {
            if let definition = byKey[status.rawValue] {
                definition.sortOrder = index
            } else {
                context.insert(StatusDefinition(builtIn: status, sortOrder: index))
            }
        }
        for definition in existing where !definition.isBuiltIn && definition.sortOrder < 100 {
            definition.sortOrder += 100
        }
    }

    // MARK: One-time data fixups

    /// Idempotent, flag-guarded repairs applied when an existing store is
    /// opened by a newer app version.
    private static func runDataFixups(context: ModelContext, defaults: UserDefaults) {
        let flag = "dataFixups.v2"
        guard !defaults.bool(forKey: flag) else { return }

        // 1.1: the agency "Phone" column had been used for fax numbers.
        // Move them to the new dedicated fax field.
        let agencies = (try? context.fetch(FetchDescriptor<Agency>())) ?? []
        for agency in agencies where agency.fax.isEmpty && !agency.phone.isEmpty {
            agency.fax = agency.phone
            agency.phone = ""
        }

        // Backdated requests entered before 1.1 could show "Created" after
        // "Submitted" in the timeline. Pull each Created event to the front.
        let requests = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        for request in requests {
            repairCreatedEventOrder(of: request)
        }

        defaults.set(true, forKey: flag)
    }

    /// v3: appeal filing deadlines gained the last-day rule (a final day on
    /// a weekend or legal holiday extends to the next business day), so
    /// deadlines stored by earlier versions are recomputed once.
    private static func recomputeAppealDeadlinesIfNeeded(context: ModelContext, defaults: UserDefaults) {
        let flag = "dataFixups.v3"
        guard !defaults.bool(forKey: flag) else { return }

        let lawRegistry = LawRegistry.standard()
        let engine = DeadlineEngine(lawRegistry: lawRegistry)
        let appeals = (try? context.fetch(FetchDescriptor<Appeal>())) ?? []
        for appeal in appeals {
            guard appeal.filingDeadline != nil,
                  let request = appeal.request,
                  let law = lawRegistry.law(id: request.lawID),
                  let venue = law.appealOptions.first(where: { $0.id == appeal.venueID })
            else { continue }
            appeal.filingDeadline = engine.appealFilingDeadline(
                deniedOn: appeal.deniedOn,
                window: venue.filingWindow,
                lawID: request.lawID
            )
        }

        defaults.set(true, forKey: flag)
    }

    /// v5: the deadline engine learned three things (a request that
    /// arrives on a weekend or holiday is received the next business day;
    /// New Jersey's county and municipal offices close the day after
    /// Thanksgiving; federal offices were closed December 24 and 26,
    /// 2025), so the statutory due date of every open request is counted
    /// once more. A date only ever moves later: a stored date that is
    /// already later (it came from an import, or the agency's own
    /// receipt) is kept, and resolved requests keep the dates their
    /// history was measured against. No row is added or removed.
    static func recountOpenDeadlinesIfNeeded(context: ModelContext, defaults: UserDefaults) {
        let flag = "dataFixups.v5"
        guard !defaults.bool(forKey: flag) else { return }

        let engine = DeadlineEngine(lawRegistry: .standard())
        let calendar = engine.calendar
        let statuses = (try? context.fetch(FetchDescriptor<StatusDefinition>())) ?? []
        let resolved = Set(statuses.filter { !$0.isOpen }.map(\.key))
        let requests = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        for request in requests {
            guard request.submittedAt != nil, request.completedAt == nil, !resolved.contains(request.statusKey),
                  let stored = request.statutoryDueAt,
                  let counted = engine.statutoryDueDate(for: request) else { continue }
            let paused = request.clockPauseList.reduce(0) { $0 + ($1.isOpen ? 0 : $1.businessDaysAdded) }
            let recounted = engine.shifting(counted, byBusinessDays: paused, lawID: request.lawID, closures: request.agencyClosures)
            if calendar.startOfDay(for: recounted) > calendar.startOfDay(for: stored) {
                request.statutoryDueAt = recounted
            }
        }

        defaults.set(true, forKey: flag)
    }

    /// v4: the FOIA fee waiver template grew the DOJ six-factor structure.
    /// Built-in templates are user-editable, so only a byte-identical
    /// (never touched) copy of the old body is upgraded.
    private static func upgradeUneditedTemplatesIfNeeded(context: ModelContext, defaults: UserDefaults) {
        let flag = "dataFixups.v4"
        guard !defaults.bool(forKey: flag) else { return }

        let templates = (try? context.fetch(FetchDescriptor<RequestTemplate>())) ?? []
        for template in templates
        where template.builtInIdentifier == "us-foia-fee-waiver"
            && template.bodyText == legacyFOIAFeeWaiverBody {
            template.bodyText = foiaFeeWaiverBody
            template.summary = "Public-interest fee waiver walking the DOJ six-factor test under 5 U.S.C. § 552(a)(4)(A)(iii)."
            template.updatedAt = .now
        }

        defaults.set(true, forKey: flag)
    }

    /// Ensures the Created event is chronologically first on a request.
    static func repairCreatedEventOrder(of request: RecordsRequest) {
        let events = request.eventList
        guard let created = events.first(where: { $0.kind == .created }) else { return }
        let earliestOther = events
            .filter { $0.kind != .created }
            .map(\.occurredAt)
            .min()
        if let earliestOther, created.occurredAt > earliestOther {
            created.occurredAt = earliestOther.addingTimeInterval(-60)
            // Custodian's own change to a sealed entry: sealed again.
            TimelineSealer.markChanged(created)
        }
    }

    // MARK: Workspace

    private static func seedDefaultWorkspaceIfNeeded(context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<Workspace>())) ?? 0
        guard count == 0 else { return }
        let workspace = Workspace(
            name: "Municipal Requests",
            summary: "General-purpose workspace for OPRA requests.",
            iconSystemName: "building.2",
            colorHex: "#0A84FF",
            sortOrder: 0
        )
        context.insert(workspace)
    }

    // MARK: Templates

    /// Every built-in template ships with a stable identifier so app
    /// updates can add new ones to existing stores without duplicating.
    private struct TemplateSpec {
        var identifier: String
        var name: String
        var summary: String
        var kind: TemplateKind
        var body: String
        var lawID: String = NewJerseyOPRA.lawID
    }

    private static var templateSpecs: [TemplateSpec] {
        [
            TemplateSpec(
                identifier: "nj-opra-standard-request",
                name: "Standard OPRA Request",
                summary: "General-purpose request letter citing N.J.S.A. 47:1A-1 et seq.",
                kind: .requestLetter,
                body: Self.standardRequestBody
            ),
            TemplateSpec(
                identifier: "nj-opra-commercial-certification",
                name: "Commercial Use Certification",
                summary: "Certification of commercial purpose to accompany a request.",
                kind: .certification,
                body: Self.commercialCertificationBody
            ),
            TemplateSpec(
                identifier: "nj-opra-conviction-certification",
                name: "Criminal Conviction Certification",
                summary: "Certification under N.J.S.A. 47:1A-2.2.",
                kind: .certification,
                body: Self.convictionCertificationBody
            ),
            TemplateSpec(
                identifier: "nj-opra-follow-up",
                name: "Follow-Up on Pending Request",
                summary: "Polite follow-up when the statutory deadline has passed.",
                kind: .followUp,
                body: Self.followUpBody
            ),
            TemplateSpec(
                identifier: "nj-grc-complaint",
                name: "GRC Denial of Access Complaint",
                summary: "Statement of facts for a Government Records Council complaint under N.J.S.A. 47:1A-6, to accompany the Council's official form.",
                kind: .appeal,
                body: Self.grcComplaintBody
            ),
            TemplateSpec(
                identifier: "us-foia-standard-request",
                name: "Standard FOIA Request",
                summary: "Federal request letter citing 5 U.S.C. § 552, with fee-category and optional expedited-processing sections.",
                kind: .requestLetter,
                body: Self.foiaRequestBody,
                lawID: FederalFOIA.lawID
            ),
            TemplateSpec(
                identifier: "us-foia-admin-appeal",
                name: "FOIA Administrative Appeal",
                summary: "Appeal of an adverse determination to the agency's FOIA appeals officer under 5 U.S.C. § 552(a)(6)(A).",
                kind: .appeal,
                body: Self.foiaAppealBody,
                lawID: FederalFOIA.lawID
            ),
            TemplateSpec(
                identifier: "us-foia-fee-waiver",
                name: "FOIA Fee Waiver Request",
                summary: "Public-interest fee waiver walking the DOJ six-factor test under 5 U.S.C. § 552(a)(4)(A)(iii).",
                kind: .other,
                body: Self.foiaFeeWaiverBody,
                lawID: FederalFOIA.lawID
            ),
            TemplateSpec(
                identifier: "nj-opra-fee-challenge",
                name: "Special Service Charge Challenge",
                summary: "Demands a written itemization of a proposed special service charge — the 2024 presumption of reasonableness is rebuttable, and cannot attach to an unexplained number.",
                kind: .other,
                body: Self.opraFeeChallengeBody
            ),
            TemplateSpec(
                identifier: "us-foia-still-interested",
                name: "Still-Interested Response",
                summary: "Reaffirms interest in a pending request so it cannot be administratively closed, objects to short response windows, and demands an estimated completion date.",
                kind: .followUp,
                body: Self.foiaStillInterestedBody,
                lawID: FederalFOIA.lawID
            ),
            TemplateSpec(
                identifier: "any-law-request",
                name: "Standard Request (Any Law)",
                summary: "Request letter for any state or federal law. The statute, its citation, the official's title and the response period come from the request's law.",
                kind: .requestLetter,
                body: Self.anyLawRequestBody,
                lawID: RequestTemplate.anyLawID
            ),
            TemplateSpec(
                identifier: "any-law-follow-up",
                name: "Follow-Up on Pending Request (Any Law)",
                summary: "Asks where a request stands, under any state or federal law, citing the response period that law sets.",
                kind: .followUp,
                body: Self.anyLawFollowUpBody,
                lawID: RequestTemplate.anyLawID
            ),
            TemplateSpec(
                identifier: "any-law-appeal",
                name: "Appeal of a Denial (Any Law)",
                summary: "Asks the official or body that reviews denials under the request's law to reverse one. For reviews made by letter, not for court filings.",
                kind: .appeal,
                body: Self.anyLawAppealBody,
                lawID: RequestTemplate.anyLawID
            ),
        ]
    }

    private static func seedTemplatesIfNeeded(context: ModelContext) {
        let existing = (try? context.fetch(FetchDescriptor<RequestTemplate>())) ?? []
        let builtIns = existing.filter(\.isBuiltIn)
        let knownIdentifiers = Set(builtIns.map(\.builtInIdentifier))

        for spec in templateSpecs {
            if knownIdentifiers.contains(spec.identifier) { continue }
            // Pre-1.2 built-ins carry no identifier; adopt them by name —
            // or, if the user renamed one, by unedited body — so user edits
            // survive and no duplicate appears.
            let legacy = builtIns.first { $0.builtInIdentifier.isEmpty && $0.name == spec.name }
                ?? builtIns.first { $0.builtInIdentifier.isEmpty && $0.kind == spec.kind && $0.bodyText == spec.body }
            if let legacy {
                legacy.builtInIdentifier = spec.identifier
                continue
            }
            let template = RequestTemplate(
                name: spec.name,
                summary: spec.summary,
                kind: spec.kind,
                bodyText: spec.body,
                lawID: spec.lawID,
                isBuiltIn: true
            )
            template.builtInIdentifier = spec.identifier
            context.insert(template)
        }
    }

    // MARK: Built-in template text

    static let standardRequestBody = """
    {{DATE}}

    {{CUSTODIAN_NAME}}
    Records Custodian
    {{AGENCY_NAME}}
    {{AGENCY_ADDRESS}}

    Re: OPRA Request — {{REQUEST_TITLE}}

    Dear {{CUSTODIAN_NAME}}:

    Pursuant to the New Jersey Open Public Records Act, N.J.S.A. 47:1A-1 et seq., I request access to the following government records:

    {{RECORDS_DESCRIPTION}}

    I would prefer to receive these records {{DELIVERY_PREFERENCE}}. If any portion of this request is denied, please provide a written statement of the specific lawful basis for the denial, and please disclose all segregable portions of any otherwise exempt record.

    If the cost of fulfilling this request will exceed ${{FEE_LIMIT}}, please contact me with an estimate before proceeding.

    Thank you for your prompt attention. I look forward to your response within the time required by law.

    Sincerely,

    {{REQUESTER_NAME}}
    {{REQUESTER_ADDRESS}}
    {{REQUESTER_EMAIL}}
    {{REQUESTER_PHONE}}
    """

    static let commercialCertificationBody = """
    COMMERCIAL USE CERTIFICATION

    In connection with the accompanying request for government records submitted to {{AGENCY_NAME}} under the New Jersey Open Public Records Act, I, {{REQUESTER_NAME}}, certify as follows:

    1. The records requested are sought for a commercial purpose, namely: {{COMMERCIAL_PURPOSE}}.

    2. I understand that the agency may assess fees applicable to commercial requests as provided by law.

    I certify that the foregoing statements made by me are true. I am aware that if any of the foregoing statements made by me are willfully false, I am subject to punishment.

    Date: {{DATE}}

    _________________________________
    {{REQUESTER_NAME}}
    {{REQUESTER_ADDRESS}}
    """

    static let convictionCertificationBody = """
    CERTIFICATION PURSUANT TO N.J.S.A. 47:1A-2.2

    In connection with the accompanying request for government records submitted to {{AGENCY_NAME}} under the New Jersey Open Public Records Act, I, {{REQUESTER_NAME}}, hereby certify:

    I have not been convicted of an indictable offense under the laws of New Jersey, any other state, or the United States, for which the personal information of a victim or a victim's family member would be relevant to this request.

    I certify that the foregoing statements made by me are true. I am aware that if any of the foregoing statements made by me are willfully false, I am subject to punishment.

    Date: {{DATE}}

    _________________________________
    {{REQUESTER_NAME}}
    {{REQUESTER_ADDRESS}}
    """

    static let grcComplaintBody = """
    {{DATE}}

    Government Records Council
    Department of Community Affairs
    101 South Broad Street, PO Box 819
    Trenton, NJ 08625-0819

    Re: Denial of Access Complaint — {{REQUESTER_NAME}} v. {{AGENCY_NAME}}

    To the Government Records Council:

    I submit this Denial of Access Complaint under N.J.S.A. 47:1A-6 and respectfully ask the Council to find that {{AGENCY_NAME}} violated the Open Public Records Act.

    1. On {{SUBMITTED_DATE}}, I submitted an OPRA request to {{AGENCY_NAME}} ("{{REQUEST_TITLE}}") seeking the following government records:

    {{RECORDS_DESCRIPTION}}

    2. On {{DENIAL_DATE}}, the records custodian, {{CUSTODIAN_NAME}}, denied access to the requested records in whole or in part. The custodian's stated basis was: {{DENIAL_REASON}}

    3. The denial violates OPRA. Government records are presumptively subject to public access (N.J.S.A. 47:1A-1), and the custodian bears the burden of proving that a lawful exemption authorizes the denial (N.J.S.A. 47:1A-6). The custodian has not carried that burden.

    I respectfully request that the Council: (a) find that the custodian violated OPRA; (b) order disclosure of the requested records; and (c) determine whether the custodian's violation was knowing and willful under the totality of the circumstances.

    I certify that the foregoing statements made by me are true. I am aware that if any of the foregoing statements made by me are willfully false, I am subject to punishment.

    {{REQUESTER_NAME}}
    {{REQUESTER_ADDRESS}}
    {{REQUESTER_EMAIL}}
    {{REQUESTER_PHONE}}
    """

    static let foiaRequestBody = """
    {{DATE}}

    FOIA Officer
    {{AGENCY_NAME}}
    {{AGENCY_ADDRESS}}

    Re: Freedom of Information Act Request — {{REQUEST_TITLE}}

    Dear FOIA Officer:

    Pursuant to the Freedom of Information Act, 5 U.S.C. § 552, I request access to the following records:

    {{RECORDS_DESCRIPTION}}

    {{FEE_CATEGORY_STATEMENT}}

    If fees for processing this request will exceed ${{FEE_LIMIT}}, please contact me with an estimate before proceeding. If any portion of this request is denied, please cite the specific exemption relied upon for each withholding, release all reasonably segregable non-exempt portions, and advise me of my appeal rights. I would prefer to receive the records {{DELIVERY_PREFERENCE}}, in electronic format where available.

    {{EXPEDITED_SECTION}}

    Thank you for your attention to this request. I look forward to your determination within 20 working days as required by 5 U.S.C. § 552(a)(6)(A)(i).

    Sincerely,

    {{REQUESTER_NAME}}
    {{REQUESTER_ADDRESS}}
    {{REQUESTER_EMAIL}}
    {{REQUESTER_PHONE}}
    """

    static let foiaAppealBody = """
    {{DATE}}

    FOIA Appeals Officer
    {{AGENCY_NAME}}
    {{AGENCY_ADDRESS}}

    Re: Freedom of Information Act Appeal — {{REQUEST_TITLE}}

    Dear FOIA Appeals Officer:

    This is an administrative appeal under 5 U.S.C. § 552(a)(6)(A) from an adverse determination on my FOIA request submitted on {{SUBMITTED_DATE}}, which sought:

    {{RECORDS_DESCRIPTION}}

    On {{DENIAL_DATE}}, the agency issued an adverse determination. The stated basis was: {{DENIAL_REASON}}

    That determination should be reversed. FOIA's disclosure obligations are construed broadly and its exemptions narrowly; the agency bears the burden of sustaining each claimed withholding, and all reasonably segregable non-exempt portions of any record must be released (5 U.S.C. § 552(a)(8), (b)). I ask that you reverse the determination and release the requested records in full.

    This appeal is timely, filed within the period guaranteed by 5 U.S.C. § 552(a)(6)(A)(i)(III)(aa). I look forward to your decision within 20 working days as the statute requires.

    Sincerely,

    {{REQUESTER_NAME}}
    {{REQUESTER_ADDRESS}}
    {{REQUESTER_EMAIL}}
    {{REQUESTER_PHONE}}
    """

    // The any-law letters name no statute themselves: {{LAW_NAME}} and the
    // tokens beside it are filled from the request's law by
    // `RequestGeneratorService.lawValues(for:appealVenueID:)`.

    static let anyLawRequestBody = """
    {{DATE}}

    {{CUSTODIAN_TITLE}}
    {{AGENCY_NAME}}
    {{AGENCY_ADDRESS}}

    Re: {{REQUEST_NOUN}}: {{REQUEST_TITLE}}

    Dear {{CUSTODIAN_TITLE}}:

    Under the {{LAW_NAME}} ({{LAW_CITATION}}), I request access to the following records:

    {{RECORDS_DESCRIPTION}}

    I would prefer to receive these records {{DELIVERY_PREFERENCE}}. If any part of this request is denied, please state in writing the specific legal basis for each denial, and release every part of a record that can be separated from what you withhold.

    If the cost of fulfilling this request will exceed ${{FEE_LIMIT}}, please contact me with an estimate before proceeding.

    {{RESPONSE_DEADLINE_SENTENCE}}

    Sincerely,

    {{REQUESTER_NAME}}
    {{REQUESTER_ADDRESS}}
    {{REQUESTER_EMAIL}}
    {{REQUESTER_PHONE}}
    """

    static let anyLawFollowUpBody = """
    {{DATE}}

    {{CUSTODIAN_TITLE}}
    {{AGENCY_NAME}}

    Re: Follow-up: {{REQUEST_NOUN}} of {{SUBMITTED_DATE}} ({{REQUEST_TITLE}})

    Dear {{CUSTODIAN_TITLE}}:

    I write to follow up on the request I submitted on {{SUBMITTED_DATE}} under the {{LAW_NAME}} ({{LAW_CITATION}}), described as: {{REQUEST_TITLE}}.

    {{RESPONSE_PERIOD_SENTENCE}} As of today I have not received the records, a denial, or a notice extending the time to respond. Please tell me where the request stands and when I can expect a response.

    If the records are ready, I remain happy to receive them {{DELIVERY_PREFERENCE}}.

    Sincerely,

    {{REQUESTER_NAME}}
    {{REQUESTER_EMAIL}}
    {{REQUESTER_PHONE}}
    """

    static let anyLawAppealBody = """
    {{DATE}}

    [Name and address of the office that reviews the denial]

    Re: {{APPEAL_VENUE}}: {{REQUEST_NOUN}} of {{SUBMITTED_DATE}} to {{AGENCY_NAME}} ({{REQUEST_TITLE}})

    To whom it may concern:

    I ask for review, under the {{LAW_NAME}} ({{LAW_CITATION}}), of the response of {{AGENCY_NAME}} to the request I submitted on {{SUBMITTED_DATE}}, which sought:

    {{RECORDS_DESCRIPTION}}

    On {{DENIAL_DATE}}, the agency denied the request in whole or in part. The stated basis was: {{DENIAL_REASON}}

    The denial should be reversed. [Explain why the records are public and answer each reason the agency gave.]

    I ask that you find the records are open to the public under the law cited above, direct {{AGENCY_NAME}} to release them, and require it to identify the specific exemption it relies on for anything it continues to withhold. A copy of my request and of the agency's response is enclosed.

    Sincerely,

    {{REQUESTER_NAME}}
    {{REQUESTER_ADDRESS}}
    {{REQUESTER_EMAIL}}
    {{REQUESTER_PHONE}}
    """

    /// The pre-2024-release fee waiver body, kept verbatim so the v4 fixup
    /// can tell an untouched seeded template from a user-edited one.
    static let legacyFOIAFeeWaiverBody = """
    REQUEST FOR FEE WAIVER

    In connection with the accompanying Freedom of Information Act request to {{AGENCY_NAME}} ("{{REQUEST_TITLE}}"), I request a waiver of all fees pursuant to 5 U.S.C. § 552(a)(4)(A)(iii).

    Disclosure of the requested records is in the public interest: it is likely to contribute significantly to public understanding of the operations or activities of the government, and disclosure is not primarily in my commercial interest.

    {{FEE_WAIVER_JUSTIFICATION}}

    If the waiver is denied in whole or in part, please notify me before incurring fees and treat the accompanying fee-limit instruction as controlling.

    {{REQUESTER_NAME}}
    {{DATE}}
    """

    static let foiaFeeWaiverBody = """
    REQUEST FOR FEE WAIVER

    In connection with the accompanying Freedom of Information Act request to {{AGENCY_NAME}} ("{{REQUEST_TITLE}}"), I request a waiver of all fees pursuant to 5 U.S.C. § 552(a)(4)(A)(iii). Under the Department of Justice's six-factor public-interest test:

    1. Government operations. The requested records concern the operations or activities of the government: [identify the specific operations the records document].

    2. Informative value. Disclosure is likely to contribute to public understanding: [explain what the records will reveal that is not already public].

    3. Breadth of audience. The contribution reaches a reasonably broad public audience: [describe your ability to disseminate — publication, reporting, community advocacy].

    4. Significance. The contribution to public understanding is significant: [explain how understanding will be enhanced compared to the current state].

    5. No commercial interest. I have no commercial interest in disclosure: [confirm, or disclose and explain any].

    6. Public interest predominates. Because any commercial interest is absent or minimal, disclosure is not primarily in a commercial interest.

    {{FEE_WAIVER_JUSTIFICATION}}

    {{FEE_CATEGORY_STATEMENT}}

    If the waiver is denied in whole or in part, please: (a) notify me before incurring any fees; (b) itemize the anticipated fees by category — search, review, duplication — with the statutory basis for each; and (c) treat the accompanying fee-limit instruction as controlling.

    {{REQUESTER_NAME}}
    {{DATE}}
    """

    static let opraFeeChallengeBody = """
    {{DATE}}

    {{CUSTODIAN_NAME}}
    Records Custodian
    {{AGENCY_NAME}}

    Re: Special Service Charge — OPRA Request of {{SUBMITTED_DATE}} ({{REQUEST_TITLE}})

    Dear {{CUSTODIAN_NAME}}:

    I write regarding the special service charge proposed for my OPRA request submitted on {{SUBMITTED_DATE}}.

    Under N.J.S.A. 47:1A-5(c), a special service charge must be reasonable and limited to the actual direct cost of the extraordinary time and effort the request requires. Although P.L. 2024, c. 16 affords such charges a presumption of reasonableness, the presumption is rebuttable — and it cannot attach to a figure that has not been explained.

    Before I accept or dispute the charge, please provide in writing:

    1. An itemization of the tasks the charge covers, the hourly rate applied to each, and the title of the lowest-paid employee qualified to perform each task;
    2. The volume and format of the responsive records;
    3. An explanation of why fulfilling the request requires an extraordinary expenditure of time and effort beyond routine retrieval and redaction; and
    4. Whether any portion of the records exists in electronic form deliverable at no duplication cost.

    Please stay the charge pending this itemization. I reserve all rights, including review by the Government Records Council. As stated in my request, please contact me before incurring costs if fees would exceed {{FEE_LIMIT}}.

    Sincerely,

    {{REQUESTER_NAME}}
    {{REQUESTER_EMAIL}}
    {{REQUESTER_PHONE}}
    """

    static let foiaStillInterestedBody = """
    {{DATE}}

    FOIA Officer
    {{AGENCY_NAME}}

    Re: Response to “Still Interested” Inquiry — {{REQUEST_TITLE}}, submitted {{SUBMITTED_DATE}}

    Dear FOIA Officer:

    I write in response to your inquiry asking whether I remain interested in my pending FOIA request.

    I remain fully interested in this request and do not consent to its administrative closure. Please continue processing it, retain its original place in your processing queue, and confirm in writing that the request remains open.

    The Office of Government Information Services has repeatedly cautioned agencies that “still interested” inquiries should allow requesters at least 30 working days to respond and must not be used to prune properly pending requests. This letter is my timely response; if your records reflect a shorter response window, I object to it and ask that this letter be treated as controlling.

    Please also provide an estimated date of completion for this request, as 5 U.S.C. § 552(a)(7)(B) requires.

    Sincerely,

    {{REQUESTER_NAME}}
    {{REQUESTER_EMAIL}}
    {{REQUESTER_PHONE}}
    """

    static let followUpBody = """
    {{DATE}}

    {{CUSTODIAN_NAME}}
    Records Custodian
    {{AGENCY_NAME}}

    Re: Follow-up — OPRA Request of {{SUBMITTED_DATE}} ({{REQUEST_TITLE}})

    Dear {{CUSTODIAN_NAME}}:

    I write to follow up on my OPRA request submitted on {{SUBMITTED_DATE}}, described as: {{REQUEST_TITLE}}.

    Under N.J.S.A. 47:1A-5(i), a response was due within seven business days of receipt. As of today I have not received the records, a denial, or a request for an extension. Please treat this letter as a request for an immediate response.

    If the records are ready, I remain happy to receive them {{DELIVERY_PREFERENCE}}.

    Sincerely,

    {{REQUESTER_NAME}}
    {{REQUESTER_EMAIL}}
    {{REQUESTER_PHONE}}
    """
}
