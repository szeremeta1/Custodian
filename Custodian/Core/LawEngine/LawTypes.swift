//
//  LawTypes.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Value types shared by every public-records law provider.
//

import Foundation

nonisolated struct Jurisdiction: Sendable, Hashable, Codable {
    enum Level: String, Sendable, Codable {
        case federal
        case state
        case local
    }

    /// ISO-style code, e.g. "US-NJ" or "US" for federal.
    var code: String
    var name: String
    var level: Level
}

/// The vocabulary a law uses. Keeping terminology out of the UI layer means
/// FOIA can say "FOIA Officer" where OPRA says "Records Custodian" without
/// any view changes.
nonisolated struct LawTerminology: Sendable {
    /// Short statute name, e.g. "OPRA" or "FOIA".
    var statuteShortName: String
    /// What a request is called, e.g. "OPRA Request".
    var requestNoun: String
    /// Title of the responsible official, e.g. "Records Custodian".
    var custodianTitle: String
    /// Term used for a refusal, e.g. "Denial of Access".
    var denialTerm: String
    /// Bodies that hear appeals, in order of typical preference.
    var appealVenues: [String]
}

/// How long an agency has to respond.
nonisolated enum ResponsePeriod: Sendable, Hashable, Codable {
    case businessDays(Int)
    case calendarDays(Int)
    /// The law sets no fixed number of days: Ohio's "promptly … within a
    /// reasonable period of time", Wisconsin's "as soon as practicable and
    /// without delay". No due date is computed, so no countdown or overdue
    /// state appears; the user can still set a due date by hand.
    case noFixedDeadline

    var displayText: String {
        switch self {
        case .businessDays(let n): "\(n) business days"
        case .calendarDays(let n): "\(n) calendar days"
        case .noFixedDeadline: "No fixed deadline"
        }
    }
}

/// A problem (or advisory) found while validating a draft request.
nonisolated struct ValidationIssue: Sendable, Hashable, Identifiable {
    enum Severity: Int, Sendable, Hashable, Comparable {
        case info = 0
        case warning
        case error

        static func < (lhs: Severity, rhs: Severity) -> Bool {
            lhs.rawValue < rhs.rawValue
        }

        var displayName: String {
            switch self {
            case .info: "Note"
            case .warning: "Warning"
            case .error: "Problem"
            }
        }

        var systemImage: String {
            switch self {
            case .info: "info.circle"
            case .warning: "exclamationmark.triangle"
            case .error: "xmark.octagon"
            }
        }
    }

    var severity: Severity
    var message: String
    var suggestion: String?

    var id: String { message }
}

/// A snapshot of a request handed to a law provider for validation.
/// Deliberately a plain value type: providers never touch SwiftData.
nonisolated struct RequestDraft: Sendable {
    var title: String = ""
    var bodyText: String = ""
    var agencyName: String = ""
    var custodianName: String = ""
    var isCommercialUse: Bool = false
    var submissionMethod: SubmissionMethod?
    /// The requester identity that will go on the letter; empty means an
    /// anonymous request (which OPRA 2024 strips of appeal rights).
    var requesterName: String = ""
}

/// A statutory extension track a custodian can invoke — e.g. OPRA 2024's
/// 14-business-day redaction window, FOIA's 10-working-day "unusual
/// circumstances" extension, or Pennsylvania's 30 calendar days after the
/// five-business-day deadline. `window` is counted from `anchor`.
nonisolated struct ExtensionTier: Sendable, Hashable, Identifiable {
    /// Stable identifier persisted on requests, e.g. "nj-redaction".
    var id: String
    var name: String
    /// How long the extended response period runs, counted from `anchor`.
    /// Calendar-day windows follow the last-day rule: a final day on a
    /// weekend or legal holiday moves to the next business day.
    var window: ResponsePeriod
    /// The day the window is counted from.
    var anchor: ExtensionAnchor
    var citation: String
    /// Practice pointer shown in the extension sheet.
    var note: String
    /// Whether the law requires the custodian to give notice of the
    /// extension within the ORIGINAL response window.
    var requiresNoticeWithinOriginalWindow: Bool
    /// What a notice arriving after the original deadline means under this
    /// law, as a sentence for the timeline, e.g. "A late notice is a deemed
    /// denial under P.L. 2024, c. 16." Empty when the law attaches no
    /// specific consequence.
    var lateNoticeConsequence: String

    init(
        id: String,
        name: String,
        window: ResponsePeriod,
        anchor: ExtensionAnchor = .submission,
        citation: String,
        note: String = "",
        requiresNoticeWithinOriginalWindow: Bool = true,
        lateNoticeConsequence: String = ""
    ) {
        self.id = id
        self.name = name
        self.window = window
        self.anchor = anchor
        self.citation = citation
        self.note = note
        self.requiresNoticeWithinOriginalWindow = requiresNoticeWithinOriginalWindow
        self.lateNoticeConsequence = lateNoticeConsequence
    }

    /// A tier whose total window is `totalBusinessDays` business days from
    /// submission — the shape of OPRA 2024's tracks and FOIA's extension.
    init(
        id: String,
        name: String,
        totalBusinessDays: Int,
        citation: String,
        note: String = "",
        requiresNoticeWithinOriginalWindow: Bool = true,
        lateNoticeConsequence: String = ""
    ) {
        self.init(
            id: id,
            name: name,
            window: .businessDays(totalBusinessDays),
            anchor: .submission,
            citation: citation,
            note: note,
            requiresNoticeWithinOriginalWindow: requiresNoticeWithinOriginalWindow,
            lateNoticeConsequence: lateNoticeConsequence
        )
    }

    /// The total business days from submission, for tiers counted that
    /// way; nil for calendar-day windows or other anchors.
    var totalBusinessDays: Int? {
        guard anchor == .submission, case .businessDays(let count) = window else { return nil }
        return count
    }
}

/// The day an extension tier's window is counted from.
nonisolated enum ExtensionAnchor: String, Sendable, Hashable, Codable {
    /// The day the request was submitted (OPRA 2024, FOIA).
    case submission
    /// The day the custodian's extension notice or acknowledgment arrived
    /// (e.g. New York FOIL's twenty business days from acknowledgment).
    /// Falls back to the original deadline when no notice date is known.
    case notice
    /// The original statutory response deadline (e.g. Pennsylvania RTKL's
    /// thirty days following the five business days).
    case originalDeadline
}

/// One exemption a law allows an agency to claim — the vocabulary of the
/// exemption ledger. Advisory: custodians cite what they cite, so claims
/// store plain strings and free-form codes are allowed.
nonisolated struct ExemptionDescriptor: Sendable, Hashable, Identifiable {
    /// Stable code persisted on claims, e.g. "foia-b5" or "opra-acd".
    var id: String
    /// Short display name, e.g. "(b)(5) Deliberative process".
    var name: String
    var citation: String
    var summary: String = ""
}

/// Metadata about a form a jurisdiction uses (the actual documents live in
/// the user's form library).
nonisolated struct FormDescriptor: Sendable, Hashable, Identifiable {
    var id: String
    var name: String
    var summary: String
    var isRequired: Bool
}

/// A venue where a denial can be challenged, including its statutory
/// filing window. Jurisdiction-specific: OPRA offers the GRC (no fixed
/// window) or Superior Court (45 calendar days); FOIA would offer agency
/// administrative appeal (90 days) then federal district court.
nonisolated struct AppealVenue: Sendable, Hashable, Identifiable {
    /// Stable identifier persisted on appeals, e.g. "nj-grc".
    var id: String
    var name: String
    /// Whether the venue is a court (a suit, petition or writ) rather than
    /// an agency, official or board that takes an appeal by letter. The
    /// appeal-letter draft is offered only for venues that are not courts.
    var isCourt: Bool = false
    var summary: String
    /// Time limit to file, measured from the denial; nil when the venue
    /// imposes no fixed statutory deadline.
    var filingWindow: ResponsePeriod?
    /// Short practice pointer shown in the appeal sheet.
    var practiceNote: String = ""
}

/// A ground on which the agency may stop the response clock until the
/// requester answers — e.g. FOIA's one request for information. The days
/// left when the clock stops run again once the answer is received (see
/// `DeadlineTolling`).
nonisolated struct TollingRule: Sendable, Hashable, Identifiable {
    /// Stable identifier, e.g. "foia-information-request".
    var id: String
    var name: String
    var citation: String
    /// Practice pointer shown in the tolling sheet.
    var note: String = ""
}
