//
//  RequestGeneratorService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Produces finished request letters and certifications from templates.
//  `DocumentComposing` is the seam for other ways of writing a letter;
//  the default composer performs token substitution.
//

import Foundation

/// A finished piece of writing ready to copy, export, or email.
nonisolated struct GeneratedDocument: Sendable {
    var title: String
    var body: String
    var templateName: String
    var unresolvedTokens: [String]
    var generatedAt: Date

    var suggestedFileName: String {
        let base = title
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        return base.isEmpty ? "Document" : base
    }
}

/// The composition strategy. V1 ships the deterministic template composer;
/// an AI-backed composer conforming to the same protocol can be swapped in
/// without touching any call site.
@MainActor
protocol DocumentComposing: AnyObject {
    func compose(template: String, values: [String: String]) -> RenderedTemplate
}

@MainActor
final class TemplateComposer: DocumentComposing {
    func compose(template: String, values: [String: String]) -> RenderedTemplate {
        TemplateRenderer.render(template, values: values)
    }
}

@MainActor
final class RequestGeneratorService {
    private let composer: any DocumentComposing
    private let lawRegistry: LawRegistry

    init(composer: any DocumentComposing = TemplateComposer(), lawRegistry: LawRegistry = .standard()) {
        self.composer = composer
        self.lawRegistry = lawRegistry
    }

    // MARK: Choosing a template

    /// Built-in letters written for one appeal venue's own procedure.
    private static let venueTemplateIdentifiers = [
        "nj-grc": "nj-grc-complaint",
        "foia-agency-appeal": "us-foia-admin-appeal",
    ]

    /// The template of `kind` to start from for a request under `lawID`:
    /// the one answer for the composer's default, the Filing Helper and
    /// assistants. A template tailored to `agency` comes first, then one
    /// written for the law, then one written for any law; within each,
    /// built-ins come before the user's own and ties go by name.
    func preferredTemplate(
        kind: TemplateKind,
        lawID: String,
        agency: Agency? = nil,
        from templates: [RequestTemplate]
    ) -> RequestTemplate? {
        func rank(_ template: RequestTemplate) -> [Int] {
            let tailored = template.agency != nil
            let tailoredHere = tailored && template.agency?.persistentModelID == agency?.persistentModelID
            return [
                tailoredHere ? 0 : 1,
                template.lawID == lawID ? 0 : 1,
                tailored && !tailoredHere ? 1 : 0,
                template.isBuiltIn ? 0 : 1,
            ]
        }
        return templates
            .filter { $0.kind == kind && ($0.lawID == lawID || $0.appliesToAnyLaw) }
            .min { first, second in
                let (a, b) = (rank(first), rank(second))
                if a != b { return a.lexicographicallyPrecedes(b) }
                return first.name.localizedStandardCompare(second.name) == .orderedAscending
            }
    }

    /// The letter to draft an appeal from: the built-in written for the
    /// venue when there is one, else an any-law appeal letter when the
    /// venue takes an appeal by letter. Nil for courts, where the filing
    /// is a pleading, and for a venue the law doesn't list.
    func appealTemplate(venueID: String, lawID: String, from templates: [RequestTemplate]) -> RequestTemplate? {
        if let identifier = Self.venueTemplateIdentifiers[venueID] {
            return templates.first { $0.builtInIdentifier == identifier }
        }
        guard let venue = lawRegistry.law(id: lawID)?.appealOptions.first(where: { $0.id == venueID }),
              !venue.isCourt
        else { return nil }
        return preferredTemplate(kind: .appeal, lawID: RequestTemplate.anyLawID, from: templates)
    }

    // MARK: Filling a template

    /// The law a document is written under: the request's, else the one
    /// the template is written for, else the agency's usual law, else the
    /// default law in Settings.
    func law(request: RecordsRequest?, template: RequestTemplate, agency: Agency?, settings: AppSettings) -> (any PublicRecordsLaw)? {
        let candidates = [request?.lawID, template.lawID, agency?.defaultLawID, settings.defaultLawID]
        for case let lawID? in candidates {
            if let law = lawRegistry.law(id: lawID) { return law }
        }
        return nil
    }

    /// The tokens a law fills in. `LawLetterContext` decides the wording.
    func lawValues(for law: any PublicRecordsLaw, appealVenueID: String?) -> [String: String] {
        let context = LawLetterContext(law: law, appealVenueID: appealVenueID)
        var values: [TemplateToken: String] = [
            .lawName: context.statuteName,
            .lawCitation: context.citation,
            .lawShortName: context.statuteShortName,
            .requestNoun: context.requestNoun,
            .custodianTitle: context.custodianTitle,
            .denialTerm: context.denialTerm,
            .responseDeadlineSentence: context.responseDeadlineSentence,
            .responsePeriodSentence: context.responsePeriodSentence,
        ]
        // Absent, not empty, when the law has no venue to write to: the
        // renderer then reports the token as missing.
        if let venue = context.appealVenueName {
            values[.appealVenue] = venue
        }
        return Dictionary(uniqueKeysWithValues: values.map { ($0.key.rawValue, $0.value) })
    }

    /// The agency a document is addressed to — used for the letter's
    /// tokens and the email's recipient alike: the agency picked in the
    /// generator, else the request's, else the one the template is
    /// tailored to.
    func recipientAgency(selected: Agency?, request: RecordsRequest?, template: RequestTemplate) -> Agency? {
        selected ?? request?.agency ?? template.agency
    }

    /// Builds the token dictionary from a request, its agency, and settings.
    /// Every value is optional — the renderer reports what's missing.
    func contextValues(
        request: RecordsRequest?,
        agency: Agency?,
        settings: AppSettings
    ) -> [String: String] {
        let resolvedAgency = agency ?? request?.agency
        var values: [String: String] = [:]

        // Keys are set only when a real value exists — an absent key is
        // what makes the renderer flag the token as missing. Exceptions:
        // optional-section tokens (fee category, expedited processing) are
        // always present so they vanish cleanly when not applicable.
        func setIfPresent(_ token: TemplateToken, _ value: String?) {
            if let value, !value.isEmpty {
                values[token.rawValue] = value
            }
        }

        values[TemplateToken.date.rawValue] = Formatters.letterDate.string(from: .now)
        setIfPresent(.requestTitle, request?.displayTitle)
        setIfPresent(.recordsDescription, request?.requestText)
        setIfPresent(.agencyName, resolvedAgency?.name)
        setIfPresent(.agencyAddress, resolvedAgency?.mailingAddress)
        setIfPresent(.custodianName,
                     request?.custodianName.isEmpty == false
                         ? request?.custodianName
                         : resolvedAgency?.custodianName)
        setIfPresent(.municipality,
                     request?.municipality.isEmpty == false
                         ? request?.municipality
                         : resolvedAgency?.municipality)
        setIfPresent(.county,
                     request?.county.isEmpty == false
                         ? request?.county
                         : resolvedAgency?.county)
        setIfPresent(.requesterName, settings.requesterName)
        setIfPresent(.requesterAddress, settings.requesterAddress)
        setIfPresent(.requesterEmail, settings.requesterEmail)
        setIfPresent(.requesterPhone, settings.requesterPhone)
        setIfPresent(.feeLimit, settings.feeContactThreshold)

        let method = request?.submissionMethod ?? resolvedAgency?.preferredSubmissionMethod ?? .email
        values[TemplateToken.deliveryPreference.rawValue] = deliveryPhrase(for: method)

        if let submitted = request?.submittedAt {
            values[TemplateToken.submittedDate.rawValue] = Formatters.letterDate.string(from: submitted)
        }

        // Appeal context: the denial being challenged and its stated basis.
        if let deniedOn = request?.currentAppeal?.deniedOn ?? deniedDate(of: request) {
            values[TemplateToken.denialDate.rawValue] = Formatters.letterDate.string(from: deniedOn)
        }
        setIfPresent(.denialReason, request?.recordsReceivedSummary)

        // Optional FOIA section: always resolved (possibly to nothing).
        values[TemplateToken.feeCategoryStatement.rawValue] =
            request?.foiaFeeCategory?.letterStatement ?? ""

        return values
    }

    /// Best available denial date when no appeal exists yet: the resolution
    /// date of a denied request.
    private func deniedDate(of request: RecordsRequest?) -> Date? {
        guard let request, request.statusKey == BuiltInStatus.denied.rawValue else { return nil }
        return request.completedAt
    }

    func generate(
        from template: RequestTemplate,
        request: RecordsRequest?,
        agency: Agency?,
        settings: AppSettings,
        overrides: [String: String] = [:]
    ) -> GeneratedDocument {
        var values = contextValues(request: request, agency: agency, settings: settings)
        if let law = law(request: request, template: template, agency: agency ?? request?.agency, settings: settings) {
            values.merge(lawValues(for: law, appealVenueID: request?.currentAppeal?.venueID)) { _, lawValue in lawValue }
        }
        values.merge(overrides) { _, override in override }

        // Composite sections that depend on override text are assembled
        // after the merge so the justification lands inside the section.
        values[TemplateToken.expeditedSection.rawValue] = expeditedSection(
            request: request,
            justification: values[TemplateToken.expeditedJustification.rawValue]
        )

        let rendered = composer.compose(template: template.bodyText, values: values)
        let title = [template.displayName, request?.displayTitle]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " — ")

        return GeneratedDocument(
            title: title,
            body: rendered.text,
            templateName: template.displayName,
            unresolvedTokens: rendered.unresolvedTokens,
            generatedAt: .now
        )
    }

    /// The expedited-processing paragraph, present only when the request
    /// asks for it (5 U.S.C. § 552(a)(6)(E) requires a certified statement
    /// of compelling need).
    private func expeditedSection(request: RecordsRequest?, justification: String?) -> String {
        guard request?.expeditedRequested == true else { return "" }
        let reason = (justification?.isEmpty == false)
            ? justification!
            : "[Describe the compelling need: an imminent threat to life or physical safety, or urgency to inform the public about actual or alleged federal government activity.]"
        return """
        I also request expedited processing under 5 U.S.C. § 552(a)(6)(E). \
        \(reason) I certify that the foregoing statement of compelling need \
        is true and correct to the best of my knowledge and belief.
        """
    }

    private func deliveryPhrase(for method: SubmissionMethod) -> String {
        switch method {
        case .email: "electronically, by email"
        case .portal: "electronically, through the agency's records portal"
        case .mail: "by mail"
        case .inPerson: "by pickup at the agency's offices"
        case .fax: "by fax"
        }
    }
}
