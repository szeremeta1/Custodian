//
//  FOIAGovDirectoryMapper.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Turns FOIA.gov's public agency-components API (JSON:API, one page of
//  up to 50 components at a time) into directory records, and lays the
//  curated bundled directory over the result. Pure parsing: the network
//  call lives in FederalDirectoryStore.
//
//  FOIA.gov's data is authoritative for contacts but not always current
//  (some components still name FOIAonline, retired in 2023), so curated
//  fields always win over fetched ones.
//

import Foundation

nonisolated enum FOIAGovDirectoryMapper {
    struct Page: Sendable {
        var records: [FederalAgencyRecord]
        var next: URL?
    }

    enum MappingError: Error, Equatable {
        case notAPage
    }

    /// Hosts whose portals no longer exist; such links are dropped.
    static let retiredPortalHosts = ["foiaonline.gov", "foiaonline.regulations.gov"]

    /// FOIA.gov's own request form for a component.
    static func requestFormURL(componentID: String) -> String {
        "https://www.foia.gov/request/agency-component/\(componentID)/"
    }

    /// FOIA.gov's directory page for a component (the record's source).
    static func directoryPageURL(componentID: String) -> String {
        "https://www.foia.gov/agency-search.html?id=\(componentID)&type=component"
    }

    static func parse(_ data: Data) throws -> Page {
        let root = try JSONDecoder().decode(JSONValue.self, from: data)
        guard let resources = root["data"]?.arrayValue else { throw MappingError.notAPage }

        var included: [String: JSONValue] = [:]
        for item in root["included"]?.arrayValue ?? [] {
            if let type = item["type"]?.stringValue, let id = item["id"]?.stringValue {
                included["\(type)|\(id)"] = item
            }
        }

        let records = resources.compactMap { record(from: $0, included: included) }
        let next = root["links"]?["next"]?["href"]?.stringValue.flatMap(URL.init(string:))
        return Page(records: records, next: next)
    }

    // MARK: One component

    static func record(from resource: JSONValue, included: [String: JSONValue]) -> FederalAgencyRecord? {
        guard let id = resource["id"]?.stringValue,
              let attributes = resource["attributes"],
              let title = text(attributes["title"]), !title.isEmpty else { return nil }
        // Unpublished components are not real intake points.
        if attributes["status"]?.boolValue == false { return nil }

        let relationships = resource["relationships"]
        let agency = related(relationships?["agency"], included: included).first
        let liaisons = related(relationships?["public_liaisons"], included: included)
        let hasRequestForm = relationships?["request_form"]?["data"]?.objectValue != nil

        let portal = uri(attributes["submission_web"]).flatMap { url in
            retiredPortalHosts.contains { url.lowercased().contains($0) } ? nil : url
        } ?? ""
        let email = attributes["email"]?.arrayValue?.compactMap(text).first ?? text(attributes["email"]) ?? ""
        let foiaGov = hasRequestForm ? requestFormURL(componentID: id) : ""

        var record = FederalAgencyRecord(
            name: title,
            abbreviation: text(attributes["abbreviation"]) ?? "",
            parentOrganization: parentName(agency.flatMap { text($0["attributes"]?["name"]) }, componentTitle: title),
            submissionEmail: email,
            portalURL: portal,
            website: uri(attributes["website"]) ?? "",
            phone: text(attributes["telephone"]) ?? "",
            fax: text(attributes["submission_fax"]) ?? "",
            mailingAddress: address(attributes["submission_address"]),
            preferredSubmissionMethod: preferredMethod(portal: portal, foiaGov: foiaGov, email: email).rawValue,
            notes: "",
            source: directoryPageURL(componentID: id)
        )
        record.foiaGovID = id
        record.foiaGovRequestURL = foiaGov
        record.publicLiaison = liaisons.compactMap(personLine).first ?? ""
        record.readingRoomURL = attributes["reading_rooms"]?.arrayValue?.compactMap(uri).first ?? ""
        record.medianDaysSimple = days(attributes["request_data_simple_median_days"])
        record.medianDaysComplex = days(attributes["request_data_complex_median_days"])
        record.medianDaysExpedited = days(attributes["request_data_expedited_median_days"])
        record.processingDataYear = text(attributes["request_data_year"]) ?? ""
        return record
    }

    /// The department a component sits under, worded like the curated
    /// directory ("U.S. Department of Justice"); empty for an independent
    /// agency whose only component is itself. Scripts/federal-directory/
    /// build.py applies the same rule.
    static func parentName(_ agencyName: String?, componentTitle: String) -> String {
        guard let agencyName, agencyName != componentTitle else { return "" }
        return agencyName.hasPrefix("Department of") ? "U.S. " + agencyName : agencyName
    }

    static func preferredMethod(portal: String, foiaGov: String, email: String) -> SubmissionMethod {
        if !portal.isEmpty || !foiaGov.isEmpty { return .portal }
        if !email.isEmpty { return .email }
        return .mail
    }

    /// "<1" (FOIA.gov's way of saying same-day) reads as 0.5 days.
    static func days(_ value: JSONValue?) -> Double? {
        if let number = value?.numberValue { return number }
        guard let raw = text(value) else { return nil }
        if raw.hasPrefix("<") { return 0.5 }
        return Double(raw.replacingOccurrences(of: ",", with: ""))
    }

    // MARK: Merge

    /// Fetched records with curated bundled data laid over them. Matching
    /// is by FOIA.gov id; a curated record keeps its name (agencies
    /// imported from it are matched by name), method, portal, notes and
    /// appeal data, and takes fresh contacts and processing times only
    /// where it has none. Curated records FOIA.gov no longer lists stay.
    static func merge(
        fetched: [FederalAgencyRecord],
        curated: FederalAgencyDirectory,
        retrievedAt: String
    ) -> FederalAgencyDirectory {
        var curatedByID: [String: FederalAgencyRecord] = [:]
        for record in curated.agencies where !record.foiaGovID.isEmpty {
            curatedByID[record.foiaGovID] = record
        }

        var seen: Set<String> = []
        var merged: [FederalAgencyRecord] = []
        for fresh in fetched {
            seen.insert(fresh.foiaGovID)
            guard var base = curatedByID[fresh.foiaGovID] else {
                merged.append(fresh)
                continue
            }
            func fill(_ keyPath: WritableKeyPath<FederalAgencyRecord, String>) {
                if base[keyPath: keyPath].isEmpty { base[keyPath: keyPath] = fresh[keyPath: keyPath] }
            }
            fill(\.abbreviation)
            fill(\.submissionEmail)
            fill(\.portalURL)
            fill(\.website)
            fill(\.phone)
            fill(\.fax)
            fill(\.mailingAddress)
            fill(\.publicLiaison)
            fill(\.readingRoomURL)
            base.foiaGovRequestURL = fresh.foiaGovRequestURL
            base.medianDaysSimple = fresh.medianDaysSimple ?? base.medianDaysSimple
            base.medianDaysComplex = fresh.medianDaysComplex ?? base.medianDaysComplex
            base.medianDaysExpedited = fresh.medianDaysExpedited ?? base.medianDaysExpedited
            if !fresh.processingDataYear.isEmpty { base.processingDataYear = fresh.processingDataYear }
            merged.append(base)
        }
        merged += curated.agencies.filter { $0.foiaGovID.isEmpty || !seen.contains($0.foiaGovID) }

        // Same-named components would collide on identity; keep the first.
        var ids: Set<String> = []
        merged = merged.filter { ids.insert($0.id).inserted }

        return FederalAgencyDirectory(
            version: max(curated.version, 2),
            retrievedAt: retrievedAt,
            lawID: curated.lawID,
            agencies: merged.sorted {
                ($0.parentOrganization, $0.name) < ($1.parentOrganization, $1.name)
            }
        )
    }

    // MARK: JSON helpers

    private static func text(_ value: JSONValue?) -> String? {
        guard let string = value?.stringValue else { return nil }
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Drupal link fields: {"uri": "..."}; plain strings also accepted.
    private static func uri(_ value: JSONValue?) -> String? {
        text(value?["uri"]) ?? text(value)
    }

    private static func related(_ relationship: JSONValue?, included: [String: JSONValue]) -> [JSONValue] {
        guard let data = relationship?["data"] else { return [] }
        let refs = data.arrayValue ?? [data]
        return refs.compactMap { ref in
            guard let type = ref["type"]?.stringValue, let id = ref["id"]?.stringValue else { return nil }
            return included["\(type)|\(id)"]
        }
    }

    private static func personLine(_ person: JSONValue) -> String? {
        let attributes = person["attributes"]
        let name = text(attributes?["title"])
        let emails = attributes?["email"]?.arrayValue?.compactMap(text) ?? [text(attributes?["email"])].compactMap { $0 }
        let phones = attributes?["phone"]?.arrayValue?.compactMap(text) ?? [text(attributes?["phone"])].compactMap { $0 }
        let parts = [name] + emails.prefix(1).map(Optional.some) + phones.prefix(1).map(Optional.some)
        let line = parts.compactMap { $0 }.joined(separator: " · ")
        return line.isEmpty ? nil : line
    }

    /// A Drupal address field as a mailing block.
    private static func address(_ value: JSONValue?) -> String {
        guard let value else { return "" }
        let lines = ["address_line1", "address_line2", "address_line3"].compactMap { text(value[$0]) }
        let city = [text(value["locality"]), [text(value["administrative_area"]), text(value["postal_code"])]
            .compactMap { $0 }.joined(separator: " ")]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        return (lines + (city.isEmpty ? [] : [city])).joined(separator: "\n")
    }
}
