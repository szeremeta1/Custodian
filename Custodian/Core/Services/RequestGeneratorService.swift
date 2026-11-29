//
//  RequestGeneratorService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Produces finished request letters and certifications from templates.
//  `DocumentComposing` is the seam where AI-assisted drafting plugs in
//  later: the default composer performs token substitution; a future
//  composer can rewrite, tighten, or tailor language via `AIServiceRegistry`.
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

    init(composer: any DocumentComposing = TemplateComposer()) {
        self.composer = composer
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
