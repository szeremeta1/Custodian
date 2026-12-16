//
//  LogFollowUpSheet.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Records a follow-up the user sent the agency (a chase, a status
//  inquiry, a final notice, a request for mediation) and when to follow
//  up next. After the due date this is what moves a request from Overdue
//  to Chased, Waiting until that date.
//

import SwiftData
import SwiftUI

struct LogFollowUpSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest

    @State private var channel: FollowUpChannel = .email
    @State private var date = Date.now
    @State private var summary = ""
    @State private var nextFollowUp = Date.now
    @State private var didSetDefault = false

    /// A working week after the follow-up, on the request's own calendar:
    /// the default wait for an answer.
    private func defaultNext(after sent: Date) -> Date {
        environment.deadlineEngine.calculator(lawID: request.lawID, closures: request.agencyClosures)
            .addingBusinessDays(FollowUpPolicy.chaseWindowBusinessDays, to: sent)
    }

    private var nextIsValid: Bool {
        let calendar = environment.deadlineEngine.calendar
        return calendar.startOfDay(for: nextFollowUp) > calendar.startOfDay(for: date)
    }

    var body: some View {
        SheetScaffold(title: "Log Follow-Up", confirmTitle: "Log", confirmDisabled: !nextIsValid) {
            Picker("How", selection: $channel) {
                ForEach(FollowUpChannel.allCases) { channel in
                    Text(channel.displayName).tag(channel)
                }
            }
            DatePicker("Sent", selection: $date)
                .onChange(of: date) { _, newValue in nextFollowUp = defaultNext(after: newValue) }
            TextField("What it asked", text: $summary, prompt: Text("Optional, e.g. Status of the request; records by Dec 30"), axis: .vertical)
                .lineLimit(1...4)
            DatePicker("Follow up again", selection: $nextFollowUp, displayedComponents: .date)
                .help("If the agency hasn't answered by this day, the request is overdue again.")
        } onConfirm: {
            environment.workflow.logFollowUp(
                request, channel: channel, summary: summary, on: date,
                nextFollowUp: nextFollowUp, context: modelContext
            )
        }
        .onAppear {
            guard !didSetDefault else { return }
            didSetDefault = true
            nextFollowUp = defaultNext(after: date)
        }
    }
}
