//
//  RequestWorkflowService+EmailDirection.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Recomputing whether saved mail is sent or received. Direction is
//  decided when a message is filed, from the requester email and the
//  "other addresses that are mine" then in Settings; mail filed before an
//  address was added, or before the list existed, keeps the old answer
//  until this runs. Each request that changes gets one timeline entry,
//  and the whole step is one Edit → Undo.
//

import Foundation
import SwiftData

/// One saved message whose direction would change.
struct EmailDirectionCorrection {
    let email: EmailMessage
    let was: EmailDirection
    let now: EmailDirection
}

extension RequestWorkflowService {
    /// The messages on `requests` whose direction differs from what
    /// Settings says today. Changes nothing.
    func emailDirectionCorrections(in requests: [RecordsRequest]) -> [EmailDirectionCorrection] {
        let own = settings.ownAddresses
        var corrections: [EmailDirectionCorrection] = []
        for request in requests {
            for email in request.emailList {
                let now = MailDirection.of(sender: email.sender, own: own)
                if now != email.direction {
                    corrections.append(EmailDirectionCorrection(email: email, was: email.direction, now: now))
                }
            }
        }
        return corrections
    }

    /// Sets every message on `requests` to the direction Settings gives
    /// it, logs one timeline entry on each request that changed, and
    /// saves as one undoable step. `eventAdded` hears of each entry so a
    /// caller that keeps its own record of the change can include them.
    /// Returns what changed (empty when nothing did, and nothing is
    /// written then).
    @discardableResult
    func recomputeEmailDirections(
        in requests: [RecordsRequest],
        context: ModelContext,
        eventAdded: (TimelineEvent) -> Void = { _ in }
    ) -> [EmailDirectionCorrection] {
        let corrections = emailDirectionCorrections(in: requests)
        guard !corrections.isEmpty else { return [] }
        var byRequest: [PersistentIdentifier: (request: RecordsRequest, sent: Int, received: Int)] = [:]
        for correction in corrections {
            correction.email.direction = correction.now
            guard let request = correction.email.request else { continue }
            var entry = byRequest[request.persistentModelID] ?? (request, 0, 0)
            if correction.now == .outgoing { entry.sent += 1 } else { entry.received += 1 }
            byRequest[request.persistentModelID] = entry
        }
        for entry in byRequest.values {
            let parts = [
                entry.sent > 0 ? "\(entry.sent) now marked as sent by you" : nil,
                entry.received > 0 ? "\(entry.received) now marked as received" : nil,
            ].compactMap { $0 }
            let count = entry.sent + entry.received
            let event = TimelineEvent(
                kind: .custom, title: "Email Direction Corrected",
                detail: "\(count) saved email\(count == 1 ? "" : "s") rechecked against your addresses: \(parts.joined(separator: ", "))."
            )
            event.request = entry.request
            context.insert(event)
            eventAdded(event)
            entry.request.updatedAt = .now
        }
        save(context, undoName: "Recheck Sent and Received Mail")
        return corrections
    }
}
