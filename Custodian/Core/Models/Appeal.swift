//
//  Appeal.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A challenge to a denial (or inadequate response): prepared, filed with
//  a venue, and eventually decided. Venue metadata is denormalized from
//  the law provider's `AppealVenue` at creation so history survives law
//  updates. A request may accumulate several appeals over its life
//  (e.g. GRC first, Superior Court later).
//

import Foundation
import SwiftData

/// Lifecycle of an appeal. Raw values are persisted.
nonisolated enum AppealStatus: String, CaseIterable, Codable, Sendable, Identifiable {
    case preparing
    case filed
    case decided
    case withdrawn

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .preparing: "Preparing"
        case .filed: "Filed"
        case .decided: "Decided"
        case .withdrawn: "Withdrawn"
        }
    }

    var colorHex: String {
        switch self {
        case .preparing: "#FF9F0A"
        case .filed: "#0A84FF"
        case .decided: "#30D158"
        case .withdrawn: "#98989D"
        }
    }

    var systemImage: String {
        switch self {
        case .preparing: "doc.badge.ellipsis"
        case .filed: "paperplane.fill"
        case .decided: "checkmark.seal"
        case .withdrawn: "arrow.uturn.backward.circle"
        }
    }

    /// Whether the appeal is still in play (drives reminders and badges).
    var isActive: Bool {
        self == .preparing || self == .filed
    }
}

/// How a decided appeal came out. Raw values are persisted.
nonisolated enum AppealOutcome: String, CaseIterable, Codable, Sendable, Identifiable {
    case accessGranted = "access-granted"
    case partialAccess = "partial-access"
    case accessDenied = "access-denied"
    case settled
    case dismissed

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .accessGranted: "Access Granted"
        case .partialAccess: "Partial Access Granted"
        case .accessDenied: "Access Denied"
        case .settled: "Settled"
        case .dismissed: "Dismissed"
        }
    }

    var colorHex: String {
        switch self {
        case .accessGranted: "#30D158"
        case .partialAccess: "#BF5AF2"
        case .accessDenied: "#FF453A"
        case .settled: "#64D2FF"
        case .dismissed: "#98989D"
        }
    }

    /// The request status that usually follows this outcome — offered as a
    /// default in the decision sheet, never applied silently.
    var suggestedRequestStatus: BuiltInStatus {
        switch self {
        case .accessGranted, .partialAccess: .awaitingResponse
        case .accessDenied, .dismissed: .closed
        case .settled: .completed
        }
    }
}

@Model
final class Appeal {
    /// Stable venue identifier from the law provider (e.g. "nj-grc").
    var venueID: String = ""
    /// Display name captured at creation.
    var venueName: String = ""

    var statusRaw: String = AppealStatus.preparing.rawValue
    /// Empty until decided.
    var outcomeRaw: String = ""

    /// The denial (or deficient response) being challenged.
    var deniedOn: Date = Date.now
    /// Statutory filing deadline computed by the deadline engine;
    /// nil when the venue has no fixed window (e.g. the GRC).
    var filingDeadline: Date?
    var filedOn: Date?
    var docketNumber: String = ""
    var decidedOn: Date?
    var decisionSummary: String = ""
    var notes: String = ""

    /// The request's status and resolution date at the moment of filing,
    /// so withdrawing (or deleting) a filed appeal can restore them instead
    /// of stranding the request in "Appealed".
    var previousStatusKey: String = ""
    var previousCompletedAt: Date?

    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    var request: RecordsRequest?

    /// Exemption claims this appeal challenges. Nullify: the ledger row
    /// survives the appeal's deletion — the claim happened either way.
    @Relationship(deleteRule: .nullify, inverse: \ExemptionClaim.appeal)
    var exemptions: [ExemptionClaim]?

    init(venueID: String = "", venueName: String = "", deniedOn: Date = .now) {
        self.venueID = venueID
        self.venueName = venueName
        self.deniedOn = deniedOn
    }
}

extension Appeal {
    var status: AppealStatus {
        get { AppealStatus(rawValue: statusRaw) ?? .preparing }
        set { statusRaw = newValue.rawValue }
    }

    var outcome: AppealOutcome? {
        get { AppealOutcome(rawValue: outcomeRaw) }
        set { outcomeRaw = newValue?.rawValue ?? "" }
    }

    var displayVenueName: String {
        venueName.isEmpty ? "Appeal" : venueName
    }

    /// Filing deadline countdown in calendar days (appeal windows are
    /// calendar-day limitations periods, unlike response deadlines).
    /// Negative when the window has closed; nil when not applicable.
    func calendarDaysUntilFilingDeadline(asOf now: Date = .now, calendar: Calendar = .current) -> Int? {
        guard status == .preparing, let filingDeadline else { return nil }
        return calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: now),
            to: calendar.startOfDay(for: filingDeadline)
        ).day
    }
}
