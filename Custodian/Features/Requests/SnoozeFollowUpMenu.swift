//
//  SnoozeFollowUpMenu.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  "Snooze Follow-Up" as a submenu: on a request's Tracking card, in the
//  request list's context menu and in the menu bar item. It applies to
//  whichever of the given requests have a follow-up due, and is disabled
//  when none does.
//

import SwiftData
import SwiftUI

struct SnoozeFollowUpMenu: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let requests: [RecordsRequest]

    private var due: [RecordsRequest] {
        requests.filter { environment.agenda.isFollowUpDue($0) }
    }

    var body: some View {
        let due = due
        Menu("Snooze Follow-Up") {
            ForEach(FollowUpSnooze.allCases) { snooze in
                Button(snooze.displayName) {
                    for request in due {
                        environment.workflow.snoozeFollowUp(request, for: snooze, context: modelContext)
                    }
                }
            }
        }
        .disabled(due.isEmpty)
        .help("Hide the follow-up until then. A snooze that would end on a weekend or holiday ends the next business day.")
    }
}
