//
//  FederalAgencyDirectory.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Loader for the bundled federal FOIA agency starter directory
//  (Resources/FederalAgencies.json). The directory is data, not code:
//  every record carries the source URL it was curated from and the
//  retrieval date, unverifiable fields are empty, and adding agencies
//  means editing JSON, never Swift. Nothing is imported without an
//  explicit user action (see FederalAgencyImportView).
//

import Foundation
import SwiftData

nonisolated struct FederalAgencyRecord: Codable, Sendable, Identifiable, Hashable {
    var name: String
    var abbreviation: String
    var parentOrganization: String
    var submissionEmail: String
    var portalURL: String
    var website: String
    var phone: String
    var fax: String
    var mailingAddress: String
    /// "portal" | "email" | "mail" | "fax"
    var preferredSubmissionMethod: String
    var notes: String
    var source: String

    // Directory v2 (FOIA.gov agency components). Every field below is
    // optional in the JSON so a v1 file still decodes.

    /// FOIA.gov's component identifier (a UUID string); empty when the
    /// record wasn't matched to FOIA.gov.
    var foiaGovID: String = ""
    /// The component's request form on FOIA.gov, when FOIA.gov can file
    /// to it; empty when the agency takes requests only elsewhere.
    var foiaGovRequestURL: String = ""
    /// True when the agency accepts no mail or email (DHS since 2026).
    var portalOnly: Bool = false
    /// FOIA Public Liaison: name, phone and email in one line.
    var publicLiaison: String = ""
    var readingRoomURL: String = ""
    /// Where administrative appeals go, when that differs from intake.
    var appealContact: String = ""
    /// The agency's own appeal deadline rule, in words, e.g. "90 working
    /// days, postmarked or sent". Empty when it's the plain statutory
    /// 90 days. Advisory: Custodian always counts the 90-day floor.
    var appealRule: String = ""
    /// The agency's FOIA regulations, e.g. "28 C.F.R. Part 16".
    var regulationCitation: String = ""
    /// Median days to process, from the agency's latest annual report.
    var medianDaysSimple: Double?
    var medianDaysComplex: Double?
    var medianDaysExpedited: Double?
    /// Fiscal year the medians describe.
    var processingDataYear: String = ""

    /// Component names are NOT unique across departments — four departments
    /// call their FOIA office "Office of the Secretary" — so identity must
    /// include the parent.
    var id: String { "\(parentOrganization)|\(name)" }

    var submissionMethod: SubmissionMethod {
        SubmissionMethod(rawValue: preferredSubmissionMethod) ?? .portal
    }

    /// "FBI · U.S. Department of Justice" — list row subtitle.
    var subtitle: String {
        parentOrganization.isEmpty ? "Independent agency" : parentOrganization
    }

    var foiaGovURL: URL? { WebAddress.url(from: foiaGovRequestURL) }

    /// Reference facts for an imported agency's notes, one per line.
    var referenceLines: [String] {
        var lines: [String] = []
        if !foiaGovRequestURL.isEmpty, foiaGovRequestURL != portalURL {
            lines.append("FOIA.gov request form: \(foiaGovRequestURL)")
        }
        if portalOnly {
            lines.append("Accepts requests only through its portal or FOIA.gov, not by mail or email.")
        }
        if !publicLiaison.isEmpty {
            lines.append("FOIA Public Liaison: \(publicLiaison)")
        }
        if !regulationCitation.isEmpty {
            lines.append("FOIA regulations: \(regulationCitation)")
        }
        if !appealRule.isEmpty {
            lines.append("Appeals: \(appealRule)")
        }
        return lines
    }

    init(
        name: String,
        abbreviation: String = "",
        parentOrganization: String = "",
        submissionEmail: String = "",
        portalURL: String = "",
        website: String = "",
        phone: String = "",
        fax: String = "",
        mailingAddress: String = "",
        preferredSubmissionMethod: String = SubmissionMethod.portal.rawValue,
        notes: String = "",
        source: String = ""
    ) {
        self.name = name
        self.abbreviation = abbreviation
        self.parentOrganization = parentOrganization
        self.submissionEmail = submissionEmail
        self.portalURL = portalURL
        self.website = website
        self.phone = phone
        self.fax = fax
        self.mailingAddress = mailingAddress
        self.preferredSubmissionMethod = preferredSubmissionMethod
        self.notes = notes
        self.source = source
    }

    private enum CodingKeys: String, CodingKey {
        case name, abbreviation, parentOrganization, submissionEmail, portalURL
        case website, phone, fax, mailingAddress, preferredSubmissionMethod
        case notes, source, foiaGovID, foiaGovRequestURL, portalOnly
        case publicLiaison, readingRoomURL, appealContact, appealRule
        case regulationCitation, medianDaysSimple, medianDaysComplex
        case medianDaysExpedited, processingDataYear
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func text(_ key: CodingKeys) throws -> String {
            try c.decodeIfPresent(String.self, forKey: key) ?? ""
        }
        name = try c.decode(String.self, forKey: .name)
        abbreviation = try text(.abbreviation)
        parentOrganization = try text(.parentOrganization)
        submissionEmail = try text(.submissionEmail)
        portalURL = try text(.portalURL)
        website = try text(.website)
        phone = try text(.phone)
        fax = try text(.fax)
        mailingAddress = try text(.mailingAddress)
        preferredSubmissionMethod = try text(.preferredSubmissionMethod)
        notes = try text(.notes)
        source = try text(.source)
        foiaGovID = try text(.foiaGovID)
        foiaGovRequestURL = try text(.foiaGovRequestURL)
        portalOnly = try c.decodeIfPresent(Bool.self, forKey: .portalOnly) ?? false
        publicLiaison = try text(.publicLiaison)
        readingRoomURL = try text(.readingRoomURL)
        appealContact = try text(.appealContact)
        appealRule = try text(.appealRule)
        regulationCitation = try text(.regulationCitation)
        medianDaysSimple = try c.decodeIfPresent(Double.self, forKey: .medianDaysSimple)
        medianDaysComplex = try c.decodeIfPresent(Double.self, forKey: .medianDaysComplex)
        medianDaysExpedited = try c.decodeIfPresent(Double.self, forKey: .medianDaysExpedited)
        processingDataYear = try text(.processingDataYear)
    }
}

nonisolated struct FederalAgencyDirectory: Codable, Sendable {
    var version: Int
    var retrievedAt: String
    var lawID: String
    var agencies: [FederalAgencyRecord]

    /// Loads the bundled starter directory; nil only if the resource is
    /// missing or malformed (a build problem, not a user condition).
    static func loadBundled(bundle: Bundle = .main) -> FederalAgencyDirectory? {
        guard let url = bundle.url(forResource: "FederalAgencies", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(FederalAgencyDirectory.self, from: data)
    }

    /// The name an imported Agency gets. Generic component names that
    /// repeat across departments ("Office of the Secretary") are qualified
    /// with their department so agency pickers stay unambiguous.
    func uniqueName(for record: FederalAgencyRecord) -> String {
        let collisions = agencies.count { $0.name.caseInsensitiveCompare(record.name) == .orderedSame }
        if collisions > 1, !record.parentOrganization.isEmpty {
            return "\(record.parentOrganization) — \(record.name)"
        }
        return record.name
    }
}

// MARK: - Import

@MainActor
enum FederalAgencyImporter {
    /// Agencies already in the library, keyed for duplicate detection.
    static func existingNames(context: ModelContext) -> Set<String> {
        let agencies = (try? context.fetch(FetchDescriptor<Agency>())) ?? []
        return Set(agencies.map { $0.name.lowercased() })
    }

    /// Creates Agency records for the selected directory entries, skipping
    /// any whose name already exists (case-insensitive). Returns the count
    /// actually created.
    @discardableResult
    static func importRecords(
        _ records: [FederalAgencyRecord],
        from directory: FederalAgencyDirectory,
        context: ModelContext
    ) -> Int {
        var existing = existingNames(context: context)
        var created = 0

        for record in records {
            let agencyName = directory.uniqueName(for: record)
            let key = agencyName.lowercased()
            guard !existing.contains(key) else { continue }
            existing.insert(key)

            let agency = Agency(name: agencyName)
            agency.parentOrganization = record.parentOrganization
            agency.email = record.submissionEmail
            // The agency's own portal, else FOIA.gov's form for it.
            agency.portalURL = record.portalURL.isEmpty ? record.foiaGovRequestURL : record.portalURL
            agency.appealOfficeContact = record.appealContact
            agency.website = record.website
            agency.phone = record.phone
            agency.fax = record.fax
            agency.mailingAddress = record.mailingAddress
            agency.preferredSubmissionMethod = record.submissionMethod
            agency.defaultLawID = directory.lawID
            agency.custodianName = "FOIA Officer"

            var notes = ([record.notes] + record.referenceLines).filter { !$0.isEmpty }.joined(separator: "\n\n")
            if !record.source.isEmpty {
                if !notes.isEmpty { notes += "\n\n" }
                notes += "Source: \(record.source) (retrieved \(directory.retrievedAt))."
            }
            agency.notes = notes

            context.insert(agency)
            created += 1
        }

        try? context.save()
        return created
    }
}
