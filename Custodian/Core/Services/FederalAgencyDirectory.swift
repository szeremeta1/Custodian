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
            agency.portalURL = record.portalURL
            agency.website = record.website
            agency.phone = record.phone
            agency.fax = record.fax
            agency.mailingAddress = record.mailingAddress
            agency.preferredSubmissionMethod = record.submissionMethod
            agency.defaultLawID = directory.lawID
            agency.custodianName = "FOIA Officer"

            var notes = record.notes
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
