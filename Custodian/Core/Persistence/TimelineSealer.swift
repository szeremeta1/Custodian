//
//  TimelineSealer.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Seals timeline entries as they are saved (see TimelineSeal.swift for
//  what a seal is). Both of the app's save paths call `sealPending`, so
//  an entry is sealed in the same save, and the same Undo step, that
//  writes it. Entries from before sealing existed are sealed the first
//  time the library opens, and say so: their sealing time is later than
//  the time they were written.
//

import Foundation
import SwiftData

enum TimelineSealer {
    /// Seals every entry that has no seal yet, oldest first within each
    /// request. Returns how many were sealed. Saves nothing itself.
    @discardableResult
    static func sealPending(in context: ModelContext, now: Date = .now) -> Int {
        let descriptor = FetchDescriptor<TimelineEvent>(predicate: #Predicate { $0.seal == "" })
        guard let pending = try? context.fetch(descriptor), !pending.isEmpty else { return 0 }

        var requests: [PersistentIdentifier: RecordsRequest] = [:]
        var grouped: [PersistentIdentifier: [TimelineEvent]] = [:]
        for event in pending where !event.isDeleted {
            guard let request = event.request, !request.isDeleted else { continue }
            requests[request.persistentModelID] = request
            grouped[request.persistentModelID, default: []].append(event)
        }

        var sealedCount = 0
        for (id, events) in grouped {
            guard let request = requests[id] else { continue }
            let ordered = events.sorted {
                ($0.createdAt, $0.occurredAt, $0.title) < ($1.createdAt, $1.occurredAt, $1.title)
            }
            for event in ordered {
                event.sealOrder = request.timelineSealCount + 1
                event.previousSeal = request.timelineHeadSeal
                event.sealedAt = now
                event.seal = TimelineSeal.seal(requestID: request.uid, entry: entry(for: event))
                request.timelineSealCount = event.sealOrder
                request.timelineHeadSeal = event.seal
                sealedCount += 1
            }
        }
        return sealedCount
    }

    /// Call when Custodian itself changes an entry that is already
    /// sealed. The entry gives up its number, which is remembered on it,
    /// and is sealed again under a new one at the next save.
    static func markChanged(_ event: TimelineEvent) {
        guard !event.seal.isEmpty else { return }
        let given = TimelineSeal.orders(in: event.supersededSealOrders) + [event.sealOrder]
        event.supersededSealOrders = given.map(String.init).joined(separator: ",")
        event.seal = ""
    }

    /// Checks one request's timeline as it stands in memory.
    static func report(for request: RecordsRequest) -> TimelineSealReport {
        TimelineSeal.verify(
            requestID: request.uid,
            entries: request.eventList.map(entry(for:)),
            count: request.timelineSealCount,
            headSeal: request.timelineHeadSeal
        )
    }

    static func entry(for event: TimelineEvent) -> TimelineSealEntry {
        TimelineSealEntry(
            order: event.sealOrder,
            seal: event.seal,
            previousSeal: event.previousSeal,
            supersededOrders: TimelineSeal.orders(in: event.supersededSealOrders),
            kindRaw: event.kindRaw,
            title: event.title,
            detail: event.detail,
            occurredAt: event.occurredAt,
            createdAt: event.createdAt,
            sealedAt: event.sealedAt
        )
    }
}
