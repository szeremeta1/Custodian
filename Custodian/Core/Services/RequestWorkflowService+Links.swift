//
//  RequestWorkflowService+Links.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Three kinds of record a request gained in schema V9, each written
//  through the workflow like everything else on a request: links to
//  other requests, the release ledger (pages released in full, in part
//  and withheld), and the contact log (calls and portal messages, kept
//  on the sealed timeline).
//

import Foundation
import SwiftData

/// Why two requests can't be linked.
nonisolated enum RequestLinkError: Error, LocalizedError, Equatable {
    case sameRequest
    case alreadyLinked

    var errorDescription: String? {
        switch self {
        case .sameRequest: "A request can't be linked to itself."
        case .alreadyLinked: "These two requests are already linked. Remove that link first to change it."
        }
    }
}

/// Why a release can't be recorded.
nonisolated enum ReleaseEntryError: Error, LocalizedError, Equatable {
    case noPages
    case negativePages

    var errorDescription: String? {
        switch self {
        case .noPages: "Enter at least one page released or withheld."
        case .negativePages: "Page counts can't be negative."
        }
    }
}

/// How a conversation with the agency happened.
nonisolated enum ContactMethod: String, CaseIterable, Identifiable, Sendable {
    case phone
    case portal
    case inPerson = "in-person"
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .phone: "Phone Call"
        case .portal: "Portal Message"
        case .inPerson: "In Person"
        case .other: "Other"
        }
    }

    /// Start of the timeline entry's title: "Phone call with Jane Clerk".
    var titlePrefix: String {
        switch self {
        case .phone: "Phone call"
        case .portal: "Portal message"
        case .inPerson: "Conversation in person"
        case .other: "Contact"
        }
    }

    var systemImage: String {
        switch self {
        case .phone: "phone"
        case .portal: "rectangle.portrait.and.arrow.forward"
        case .inPerson: "person.2"
        case .other: "bubble.left.and.bubble.right"
        }
    }
}

extension RequestWorkflowService {
    // MARK: Linked requests

    /// Links `request` to `other`: "`request` is a follow-up of `other`".
    /// Two requests carry one link at most, whichever way it points.
    @discardableResult
    func linkRequests(
        _ request: RecordsRequest,
        to other: RecordsRequest,
        kind: RequestLinkKind,
        note: String = "",
        context: ModelContext
    ) throws -> RequestLink {
        guard request !== other else { throw RequestLinkError.sameRequest }
        guard request.link(with: other) == nil else { throw RequestLinkError.alreadyLinked }
        let link = RequestLink(kind: kind, note: note.trimmingCharacters(in: .whitespacesAndNewlines))
        context.insert(link)
        link.source = request
        link.target = other
        request.updatedAt = .now
        save(context, undoName: "Link Request")
        return link
    }

    /// Removes a link. Both requests stay exactly as they were.
    func removeLink(_ link: RequestLink, context: ModelContext) {
        link.source?.updatedAt = .now
        context.delete(link)
        save(context, undoName: "Remove Link")
    }

    // MARK: Release ledger

    /// Adds a line to the release ledger and notes it on the timeline.
    @discardableResult
    func recordRelease(
        receivedOn date: Date = .now,
        pagesReleasedInFull: Int,
        pagesReleasedInPart: Int,
        pagesWithheld: Int,
        note: String = "",
        to request: RecordsRequest,
        context: ModelContext
    ) throws -> ReleaseEntry {
        try Self.checkPages(pagesReleasedInFull, pagesReleasedInPart, pagesWithheld)
        let entry = ReleaseEntry(
            receivedOn: date,
            pagesReleasedInFull: pagesReleasedInFull,
            pagesReleasedInPart: pagesReleasedInPart,
            pagesWithheld: pagesWithheld,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        entry.request = request
        context.insert(entry)
        var totals = ReleaseTotals()
        totals.releasedInFull = pagesReleasedInFull
        totals.releasedInPart = pagesReleasedInPart
        totals.withheld = pagesWithheld
        appendEvent(.releaseRecorded, to: request, detail: totals.summary, occurredAt: date)
        request.updatedAt = .now
        save(context, undoName: "Record Release")
        return entry
    }

    /// Corrects a ledger line. The timeline entry written when it was
    /// first recorded stays as it was: the timeline is the history.
    func updateRelease(
        _ entry: ReleaseEntry,
        receivedOn date: Date,
        pagesReleasedInFull: Int,
        pagesReleasedInPart: Int,
        pagesWithheld: Int,
        note: String,
        context: ModelContext
    ) throws {
        try Self.checkPages(pagesReleasedInFull, pagesReleasedInPart, pagesWithheld)
        entry.receivedOn = date
        entry.pagesReleasedInFull = pagesReleasedInFull
        entry.pagesReleasedInPart = pagesReleasedInPart
        entry.pagesWithheld = pagesWithheld
        entry.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.request?.updatedAt = .now
        save(context, undoName: "Edit Release")
    }

    /// Removes a ledger line. Its timeline entry stays, as for fees.
    func deleteRelease(_ entry: ReleaseEntry, context: ModelContext) {
        entry.request?.updatedAt = .now
        context.delete(entry)
        save(context, undoName: "Delete Release")
    }

    private static func checkPages(_ counts: Int...) throws {
        guard counts.allSatisfy({ $0 >= 0 }) else { throw ReleaseEntryError.negativePages }
        guard counts.contains(where: { $0 > 0 }) else { throw ReleaseEntryError.noPages }
    }

    // MARK: Contact log

    /// The timeline title for a logged contact.
    nonisolated static func contactTitle(method: ContactMethod, person: String) -> String {
        let person = person.trimmingCharacters(in: .whitespacesAndNewlines)
        return person.isEmpty ? method.titlePrefix : "\(method.titlePrefix) with \(person)"
    }

    /// The timeline detail for a logged contact: what was said, then
    /// what the agency promised on its own line.
    nonisolated static func contactDetail(summary: String, promised: String) -> String {
        let summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let promised = promised.trimmingCharacters(in: .whitespacesAndNewlines)
        var lines: [String] = []
        if !summary.isEmpty { lines.append(summary) }
        if !promised.isEmpty { lines.append("Promised: \(promised)") }
        return lines.joined(separator: "\n")
    }

    /// Logs a call, portal message or conversation with the agency as a
    /// timeline entry, sealed like every other, so a verbal promise has a
    /// dated record.
    func logContact(
        _ request: RecordsRequest,
        method: ContactMethod,
        person: String,
        summary: String,
        promised: String = "",
        on date: Date = .now,
        context: ModelContext
    ) {
        appendEvent(
            .contactLogged,
            to: request,
            title: Self.contactTitle(method: method, person: person),
            detail: Self.contactDetail(summary: summary, promised: promised),
            occurredAt: date
        )
        request.updatedAt = .now
        save(context, undoName: "Log Contact")
        // A contact after the due date is a chase: the follow-up date moves.
        rescheduleNotifications(context: context)
    }
}
