//
//  Agency.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A government agency (municipality, county office, state department, …)
//  that receives public-records requests. Agencies are shared across
//  workspaces so contact details are entered once and reused.
//

import Foundation
import SwiftData

@Model
final class Agency {
    var name: String = ""
    var municipality: String = ""
    var county: String = ""

    /// Parent department for federal components, e.g. "U.S. Department of
    /// Justice" over a component named "Federal Bureau of Investigation".
    /// Empty for state/local agencies and independent federal agencies.
    var parentOrganization: String = ""

    /// FOIA/records submission portal, distinct from the general website —
    /// a growing number of federal agencies are portal-only (DHS stopped
    /// accepting mail and email requests entirely in January 2026).
    var portalURL: String = ""

    /// Where appeals go when the appeal office differs from request
    /// intake (common federally). Free-form: name, address, email.
    var appealOfficeContact: String = ""

    /// Law governing requests to this agency (see `LawRegistry`); empty
    /// means "inherit the workspace default". Picking a federal agency
    /// automatically makes the request a FOIA request.
    var defaultLawID: String = ""
    var custodianName: String = ""
    var email: String = ""
    var phone: String = ""
    /// Fax remains one of the most reliable OPRA submission channels.
    /// (A one-time fixup in SeedService moved pre-1.1 phone values here.)
    var fax: String = ""
    var website: String = ""
    var mailingAddress: String = ""
    var preferredSubmissionMethodRaw: String = SubmissionMethod.email.rawValue
    var notes: String = ""

    /// Days this agency's offices are closed beyond its law's holiday
    /// calendar (V11): one `YYYY-MM-DD` per line, each with an optional
    /// name ("2026-11-27 Day after Thanksgiving"). Deadlines for its
    /// requests leave them out of the business days. Read it through
    /// `AgencyClosures`.
    var closedDays: String = ""

    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
    /// The import that created this agency (V6); nil otherwise. Reverting
    /// that import removes the agency if nothing else uses it.
    var importBatchID: UUID?

    // To-many relationships are optional throughout the schema: CloudKit
    // mirroring requires it, and optionality loosening is a lightweight
    // migration. Use the non-optional `…List` accessors below.
    @Relationship(deleteRule: .nullify, inverse: \RecordsRequest.agency)
    var requests: [RecordsRequest]?

    @Relationship(deleteRule: .nullify, inverse: \Contact.agency)
    var contacts: [Contact]?

    @Relationship(deleteRule: .nullify, inverse: \RequestTemplate.agency)
    var templates: [RequestTemplate]?

    @Relationship(deleteRule: .nullify, inverse: \FormTemplate.agency)
    var forms: [FormTemplate]?

    init(
        name: String = "",
        municipality: String = "",
        county: String = "",
        custodianName: String = ""
    ) {
        self.name = name
        self.municipality = municipality
        self.county = county
        self.custodianName = custodianName
    }
}

extension Agency {
    var displayName: String {
        name.isEmpty ? "Untitled Agency" : name
    }

    var requestList: [RecordsRequest] { requests ?? [] }

    /// The people at the agency, in the order its page lists them.
    var contactList: [Contact] { Contact.directoryOrder(contacts ?? []) }

    /// Their names, for the agency list's filter field.
    var contactNames: String {
        (contacts ?? []).map(\.name).joined(separator: " ")
    }

    /// The agency's blank forms, by name.
    var formList: [FormTemplate] {
        (forms ?? []).sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    var preferredSubmissionMethod: SubmissionMethod {
        get { SubmissionMethod(rawValue: preferredSubmissionMethodRaw) ?? .email }
        set { preferredSubmissionMethodRaw = newValue.rawValue }
    }

    /// "Municipality, County" for state agencies; the parent department
    /// for federal components — used in lists and search.
    var locationSummary: String {
        let local = [municipality, county].filter { !$0.isEmpty }.joined(separator: ", ")
        return local.isEmpty ? parentOrganization : local
    }

    var submissionPortalURL: URL? {
        WebAddress.url(from: portalURL)
    }

    var websiteURL: URL? {
        WebAddress.url(from: website)
    }
}
