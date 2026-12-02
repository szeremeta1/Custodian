//
//  DeadlineGlance.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What is late and what is coming, for the places that show it outside
//  the main window: the Dock icon's badge and the menu bar item. A glance
//  is a value copy of the deadline agenda (the same one the dashboard and
//  the request list read), so its counts are theirs, and it holds no live
//  models: the menu bar can show it while the library changes underneath.
//

import Foundation
import SwiftData

/// What the number on the Dock icon counts.
nonisolated enum DockBadgeMode: String, CaseIterable, Identifiable, Sendable {
    /// Requests whose response is overdue: the dashboard's Overdue tile.
    case overdue
    /// Requests it is time to chase: the Follow-Up Due filter. Snoozing
    /// a follow-up takes it off this count.
    case followUps = "follow-ups"
    case off

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .overdue: "Overdue Requests"
        case .followUps: "Follow-Ups Due"
        case .off: "None"
        }
    }
}

/// One request on the glance.
nonisolated struct GlanceItem: Identifiable, Equatable, Sendable {
    /// The request's identifier.
    var id: UUID
    var title: String
    var agencyName: String
    /// The response due date, or the follow-up date.
    var date: Date
    /// Business days past `date`, for overdue responses and follow-ups.
    var businessDaysLate: Int?

    /// The title, shortened so one long subject can't stretch a menu
    /// across the screen.
    var menuTitle: String {
        let limit = 60
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > limit else { return trimmed.isEmpty ? "Untitled Request" : trimmed }
        return trimmed.prefix(limit - 1).trimmingCharacters(in: .whitespaces) + "…"
    }

    /// "3 business days late", or nil when the item isn't late.
    var lateText: String? {
        guard let days = businessDaysLate, days > 0 else { return nil }
        return "\(days) business day\(days == 1 ? "" : "s") late"
    }
}

/// Everything late or coming up, at one moment.
nonisolated struct DeadlineGlance: Equatable, Sendable {
    /// Responses past due, most overdue first.
    var overdue: [GlanceItem] = []
    /// Responses due from today through the next seven days, soonest first.
    var dueThisWeek: [GlanceItem] = []
    /// Requests whose follow-up date has arrived, longest waiting first.
    var followUpsDue: [GlanceItem] = []

    static let empty = DeadlineGlance()

    var isEmpty: Bool {
        overdue.isEmpty && dueThisWeek.isEmpty && followUpsDue.isEmpty
    }

    /// The number a Dock badge in `mode` shows.
    func count(for mode: DockBadgeMode) -> Int {
        switch mode {
        case .overdue: overdue.count
        case .followUps: followUpsDue.count
        case .off: 0
        }
    }

    /// The Dock badge's text: nil (no badge) at zero or when it is off.
    func badgeLabel(for mode: DockBadgeMode) -> String? {
        let count = count(for: mode)
        return count > 0 ? String(count) : nil
    }

    /// One line saying what the glance holds.
    var summary: String {
        var parts: [String] = []
        if !overdue.isEmpty { parts.append("\(overdue.count) overdue") }
        if !dueThisWeek.isEmpty { parts.append("\(dueThisWeek.count) due this week") }
        if !followUpsDue.isEmpty {
            parts.append("\(followUpsDue.count) follow-up\(followUpsDue.count == 1 ? "" : "s") due")
        }
        return parts.isEmpty ? "Nothing overdue or due this week" : parts.joined(separator: " · ")
    }
}

extension DeadlineGlance {
    /// A value copy of the agenda's three lists, in the agenda's order.
    @MainActor
    init(agenda: DeadlineAgenda) {
        func item(_ request: RecordsRequest, date: Date, late: Int?) -> GlanceItem {
            GlanceItem(
                id: request.uid,
                title: request.displayTitle,
                agencyName: request.agency?.displayName ?? request.municipality,
                date: date,
                businessDaysLate: late
            )
        }
        self.init(
            overdue: agenda.overdue.map { item($0.request, date: $0.dueDate, late: $0.businessDaysOverdue) },
            dueThisWeek: agenda.dueThisWeek.map { item($0.request, date: $0.dueDate, late: nil) },
            followUpsDue: agenda.followUpsDue.map { item($0.request, date: $0.date, late: $0.businessDaysLate) }
        )
    }
}

/// Keeps the current glance. The workflow service asks for a refresh
/// after every change to the library; the app refreshes it when the day
/// changes.
@MainActor
@Observable
final class DeadlineGlanceService {
    private(set) var glance = DeadlineGlance.empty

    @ObservationIgnored private let agenda: DeadlineAgendaService
    @ObservationIgnored private var isRefreshPending = false

    init(agenda: DeadlineAgendaService) {
        self.agenda = agenda
    }

    /// Rebuilds the glance from every request in the store.
    func refresh(context: ModelContext, asOf now: Date = .now) {
        let requests = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        let fresh = DeadlineGlance(agenda: agenda.agenda(for: requests, asOf: now))
        // Leave observers alone when nothing they show has changed.
        if fresh != glance { glance = fresh }
    }

    /// Refreshes once the current work is done. A step that changes many
    /// requests asks once per request; they share one rebuild.
    func setNeedsRefresh(context: ModelContext) {
        guard !isRefreshPending else { return }
        isRefreshPending = true
        // A context doesn't keep its container alive, and a fetch on a
        // context whose container is gone crashes: the wait holds both.
        let container = context.container
        Task { [weak self] in
            guard let self else { return }
            isRefreshPending = false
            withExtendedLifetime(container) {
                refresh(context: context)
            }
        }
    }
}
