//
//  SearchService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Universal search across every entity, including attachment OCR text.
//  At personal-library scale an in-memory scan over fetched models is
//  effectively instant; if the corpus outgrows that, this service is the
//  single place to introduce an inverted index.
//

import Foundation
import SwiftData

/// What kind of thing a search hit points at.
nonisolated enum SearchHitKind: String, CaseIterable, Identifiable, Sendable {
    case request
    case agency
    case contact
    case attachment
    case email
    case note
    case template

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .request: "Requests"
        case .agency: "Agencies"
        case .contact: "Contacts"
        case .attachment: "Attachments"
        case .email: "Emails"
        case .note: "Notes"
        case .template: "Templates"
        }
    }

    var systemImage: String {
        switch self {
        case .request: "doc.text.magnifyingglass"
        case .agency: "building.2"
        case .contact: "person"
        case .attachment: "paperclip"
        case .email: "envelope"
        case .note: "note.text"
        case .template: "doc.on.doc"
        }
    }
}

/// A single search result, carrying enough to render a row and navigate.
@MainActor
struct SearchHit: Identifiable {
    let id = UUID()
    var kind: SearchHitKind
    var title: String
    var subtitle: String
    var snippet: String?
    /// The request to open when the hit is chosen (the owning request for
    /// attachments, emails, and notes).
    var request: RecordsRequest?
    var agency: Agency?
    var contact: Contact?
    var template: RequestTemplate?
}

/// Optional structured filters layered on top of the text query.
@MainActor
struct SearchFilters {
    var statusKey: String?
    var county: String = ""
    var municipality: String = ""
    var assignedTo: String = ""
    var tagName: String = ""
    var submittedAfter: Date?
    var submittedBefore: Date?
    var hasFees = false
    var hasRecordsReceived = false

    var isEmpty: Bool {
        statusKey == nil && county.isEmpty && municipality.isEmpty
            && assignedTo.isEmpty && tagName.isEmpty
            && submittedAfter == nil && submittedBefore == nil
            && !hasFees && !hasRecordsReceived
    }
}

@MainActor
enum SearchService {
    /// Runs a search. An empty query with filters returns filtered requests;
    /// an empty query without filters returns nothing.
    static func search(
        query: String,
        kinds: Set<SearchHitKind>,
        filters: SearchFilters,
        context: ModelContext,
        limit: Int = 200
    ) -> [SearchHit] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty || !filters.isEmpty else { return [] }

        var hits: [SearchHit] = []

        if kinds.contains(.request) {
            let requests = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
            for request in requests where matches(request, needle: needle, filters: filters) {
                hits.append(SearchHit(
                    kind: .request,
                    title: request.displayTitle,
                    // Archived requests stay findable, and say so.
                    subtitle: [request.isArchived ? "Archived" : nil, request.agency?.displayName, request.municipality]
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                    snippet: snippet(request.requestText, around: needle),
                    request: request
                ))
            }
        }

        // The remaining kinds are text-only matches; skip them when the
        // query is empty (filters are request-specific).
        guard !needle.isEmpty else { return Array(hits.prefix(limit)) }

        if kinds.contains(.agency) {
            let agencies = (try? context.fetch(FetchDescriptor<Agency>())) ?? []
            for agency in agencies {
                let haystack = "\(agency.name) \(agency.municipality) \(agency.county) \(agency.custodianName) \(agency.email) \(agency.phone) \(agency.fax) \(agency.website) \(agency.mailingAddress) \(agency.parentOrganization) \(agency.portalURL) \(agency.notes)"
                if haystack.localizedCaseInsensitiveContains(needle) {
                    hits.append(SearchHit(
                        kind: .agency,
                        title: agency.displayName,
                        subtitle: agency.locationSummary,
                        snippet: nil,
                        agency: agency
                    ))
                }
            }
        }

        if kinds.contains(.contact) {
            let contacts = (try? context.fetch(FetchDescriptor<Contact>())) ?? []
            for contact in contacts {
                let haystack = "\(contact.name) \(contact.role) \(contact.organization) \(contact.email) \(contact.phone) \(contact.notes)"
                if haystack.localizedCaseInsensitiveContains(needle) {
                    hits.append(SearchHit(
                        kind: .contact,
                        title: contact.displayName,
                        subtitle: contact.subtitle,
                        snippet: nil,
                        contact: contact
                    ))
                }
            }
        }

        if kinds.contains(.attachment) {
            let attachments = (try? context.fetch(FetchDescriptor<Attachment>())) ?? []
            for attachment in attachments where attachment.searchableText.localizedCaseInsensitiveContains(needle) {
                hits.append(SearchHit(
                    kind: .attachment,
                    title: attachment.fileName,
                    subtitle: attachment.request?.displayTitle ?? "",
                    snippet: snippet(attachment.ocrText, around: needle),
                    request: attachment.request
                ))
            }
        }

        if kinds.contains(.email) {
            let emails = (try? context.fetch(FetchDescriptor<EmailMessage>())) ?? []
            for email in emails where email.searchableText.localizedCaseInsensitiveContains(needle) {
                hits.append(SearchHit(
                    kind: .email,
                    title: email.displaySubject,
                    subtitle: email.sender,
                    snippet: snippet(email.bodyPreview, around: needle),
                    request: email.request
                ))
            }
        }

        if kinds.contains(.note) {
            let notes = (try? context.fetch(FetchDescriptor<Note>())) ?? []
            for note in notes where note.text.localizedCaseInsensitiveContains(needle) {
                hits.append(SearchHit(
                    kind: .note,
                    title: note.headline,
                    subtitle: note.request?.displayTitle ?? note.workspace?.displayName ?? "",
                    snippet: snippet(note.text, around: needle),
                    request: note.request
                ))
            }
        }

        if kinds.contains(.template) {
            let templates = (try? context.fetch(FetchDescriptor<RequestTemplate>())) ?? []
            for template in templates {
                let haystack = "\(template.name) \(template.summary) \(template.bodyText)"
                if haystack.localizedCaseInsensitiveContains(needle) {
                    hits.append(SearchHit(
                        kind: .template,
                        title: template.displayName,
                        subtitle: template.kind.displayName,
                        snippet: snippet(template.bodyText, around: needle),
                        template: template
                    ))
                }
            }
        }

        return Array(hits.prefix(limit))
    }

    // MARK: Matching

    private static func matches(_ request: RecordsRequest, needle: String, filters: SearchFilters) -> Bool {
        if !needle.isEmpty {
            var haystack = request.searchableText
            haystack += " " + request.tagList.map(\.name).joined(separator: " ")
            guard haystack.localizedCaseInsensitiveContains(needle) else { return false }
        }
        if let statusKey = filters.statusKey, request.statusKey != statusKey { return false }
        if !filters.county.isEmpty,
           !request.county.localizedCaseInsensitiveContains(filters.county) { return false }
        if !filters.municipality.isEmpty,
           !request.municipality.localizedCaseInsensitiveContains(filters.municipality) { return false }
        if !filters.assignedTo.isEmpty,
           !request.assignedTo.localizedCaseInsensitiveContains(filters.assignedTo) { return false }
        if !filters.tagName.isEmpty,
           !request.tagList.contains(where: { $0.name.localizedCaseInsensitiveContains(filters.tagName) }) { return false }
        // The date pickers carry a time of day; the range is whole calendar
        // days, both ends inclusive.
        let calendar = Calendar.current
        if let after = filters.submittedAfter {
            let firstDay = calendar.startOfDay(for: after)
            guard let submitted = request.submittedAt, submitted >= firstDay else { return false }
        }
        if let before = filters.submittedBefore {
            let lastDay = calendar.startOfDay(for: before)
            guard let submitted = request.submittedAt,
                  let dayAfter = calendar.date(byAdding: .day, value: 1, to: lastDay),
                  submitted < dayAfter else { return false }
        }
        if filters.hasFees, request.feeList.isEmpty { return false }
        if filters.hasRecordsReceived, request.recordsReceivedSummary.isEmpty { return false }
        return true
    }

    /// A short context window around the first occurrence of the query.
    private static func snippet(_ text: String, around needle: String, radius: Int = 60) -> String? {
        guard !needle.isEmpty, !text.isEmpty,
              let range = text.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) else {
            return nil
        }
        let start = text.index(range.lowerBound, offsetBy: -radius, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(range.upperBound, offsetBy: radius, limitedBy: text.endIndex) ?? text.endIndex
        var result = String(text[start..<end]).replacingOccurrences(of: "\n", with: " ")
        if start > text.startIndex { result = "…" + result }
        if end < text.endIndex { result += "…" }
        return result
    }
}
