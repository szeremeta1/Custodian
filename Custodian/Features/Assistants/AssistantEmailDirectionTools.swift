//
//  AssistantEmailDirectionTools.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  recompute_email_direction: settles again whether saved mail is sent or
//  received, from the requester email and the other addresses in Settings,
//  as Settings → Requester → Recheck Saved Mail does. One Activity entry,
//  one Undo.
//

import Foundation
import SwiftData

extension AssistantToolCatalog {
    static let emailDirectionTools: [AssistantTool] = [
        AssistantTool(
            name: "recompute_email_direction",
            title: "Recheck sent and received mail",
            description: "Settles again whether each saved email was sent by the user or received, from the requester email and the “other addresses that are mine” setting (other_addresses in update_settings), matching whole addresses. Fixes mail filed before an address was added. Checks every request assistants may use, or only the one named. Logs a timeline entry on each request that changes, and Undo puts every direction and entry back. Says so, and changes nothing, when every email is already right.",
            kind: .write,
            properties: [requestArgument],
            required: [], idempotent: true
        ),
    ]
}

extension CustodianAssistantToolbox {
    func prepareRecomputeEmailDirection(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let requests = try arguments.string("request").map { [try resolveRequest($0, scope)] } ?? scope.requests(allRequests())
        let checked = requests.reduce(0) { $0 + $1.emailList.count }
        let corrections = workflow.emailDirectionCorrections(in: requests)
        guard !corrections.isEmpty else {
            return .unchanged(
                request: requests.count == 1 ? requests.first : nil,
                summary: "Checked \(checked) saved email\(checked == 1 ? "" : "s"): none needed a new direction",
                result: ["emails_checked": .int(checked), "emails_changed": .int(0), "emails": .array([]),
                         "own_addresses": .array(settings.ownAddresses.map(JSONValue.string))]
            )
        }

        // One line per request for the approval panel.
        var lines: [(title: String, sent: Int, received: Int)] = []
        for group in Dictionary(grouping: corrections, by: { $0.email.request?.persistentModelID }).values {
            let title = group.first?.email.request?.displayTitle ?? "(no request)"
            lines.append((title, group.count(where: { $0.now == .outgoing }), group.count(where: { $0.now == .incoming })))
        }
        lines.sort { $0.title < $1.title }
        let preview = lines.map { line in
            AssistantChange(field: "emails on “\(line.title)”",
                   before: "\(line.sent + line.received) saved with the other direction",
                   after: [line.sent > 0 ? "\(line.sent) sent" : nil, line.received > 0 ? "\(line.received) received" : nil].compactMap { $0 }.joined(separator: ", "))
        }

        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(
            request: requests.count == 1 ? requests.first : nil,
            summary: "Recheck sent and received mail: \(corrections.count) email\(corrections.count == 1 ? "" : "s") on \(lines.count) request\(lines.count == 1 ? "" : "s") change",
            preview: preview
        ) { [self] in
            for correction in corrections { recorder.watch(correction.email) }
            let done = workflow.recomputeEmailDirections(in: requests, context: context) { recorder.created($0) }
            let changed: [JSONValue] = done.map { item in
                [
                    "email_id": .string(item.email.assistantID),
                    "request": .string(item.email.request?.uid.uuidString ?? ""),
                    "from": untrusted(item.email.sender),
                    "was": .string(item.was.rawValue),
                    "now": .string(item.now.rawValue),
                ]
            }
            return (["emails_checked": .int(checked), "emails_changed": .int(done.count), "emails": .array(changed)], requests.count == 1 ? requests.first : nil)
        }
        change.recorder = recorder
        return change
    }
}
