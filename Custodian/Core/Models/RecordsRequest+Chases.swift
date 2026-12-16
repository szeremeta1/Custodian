//
//  RecordsRequest+Chases.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What we have sent the agency since filing: the facts behind "past due,
//  chased, waiting". A chase is anything that went out from us: an email
//  we sent, a follow-up or contact we logged, an appeal or a request for
//  mediation. Notes, attachments, filed emails from the agency and status
//  edits are bookkeeping and never count.
//

import Foundation

extension TimelineEventKind {
    /// Timeline entries that record something we sent or did toward the
    /// agency, as opposed to what it sent us or our own bookkeeping.
    nonisolated var isChase: Bool {
        switch self {
        case .followUpSent, .contactLogged, .appealed, .litigation: true
        default: false
        }
    }
}

extension RecordsRequest {
    /// Every time we chased the agency: emails we sent, follow-ups and
    /// contacts logged on the timeline, appeals filed. Unsorted.
    var chaseDates: [Date] {
        var dates = eventList.filter(\.kind.isChase).map(\.occurredAt)
        dates += emailList.filter { $0.direction == .outgoing }.compactMap(\.sentAt)
        dates += appealList.compactMap(\.filedOn)
        return dates
    }

    /// The most recent chase, if we ever sent one.
    var lastChaseAt: Date? {
        chaseDates.max()
    }

    /// The most recent chase on a day after `day`: what took a past-due
    /// request off the Overdue list. A chase on the due date itself was
    /// early (the agency had the rest of the day), so it doesn't count.
    func lastChase(afterDay day: Date, calendar: Calendar) -> Date? {
        let end = calendar.startOfDay(for: day)
        return chaseDates.filter { calendar.startOfDay(for: $0) > end }.max()
    }
}
