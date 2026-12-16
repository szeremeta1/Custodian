//
//  RequestTimelineView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Chronological history of a request: a quiet vertical rail of milestone
//  dots, timestamps, and detail. Users can add custom milestones and
//  remove noise.
//

import SwiftData
import SwiftUI

struct RequestTimelineView: View {
    @Environment(\.modelContext) private var modelContext
    let request: RecordsRequest
    @Binding var isMilestoneSheetPresented: Bool
    @Binding var isContactSheetPresented: Bool
    @Binding var isFollowUpLogPresented: Bool
    /// A follow-up needs a filed request to follow up on.
    var canLogFollowUp = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                DetailSectionHeader(title: "Timeline", systemImage: "clock.arrow.circlepath")
                Button {
                    isMilestoneSheetPresented = true
                } label: {
                    Label("Add Milestone", systemImage: "plus")
                        .labelStyle(.titleAndIcon)
                }
                .controlSize(.small)
                Button {
                    isContactSheetPresented = true
                } label: {
                    Label("Log Contact", systemImage: "phone")
                        .labelStyle(.titleAndIcon)
                }
                .controlSize(.small)
                .help("Log a phone call, portal message or conversation with the agency")
                if canLogFollowUp {
                    Button {
                        isFollowUpLogPresented = true
                    } label: {
                        Label("Log Follow-Up", systemImage: "arrowshape.turn.up.right")
                            .labelStyle(.titleAndIcon)
                    }
                    .controlSize(.small)
                    .help("Record a chase, status inquiry or mediation request you sent, and when to follow up next")
                }
            }

            let events = request.eventsByDate
            if events.isEmpty {
                Text("Milestones will appear here as the request moves forward.")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(events.enumerated()), id: \.element.persistentModelID) { index, event in
                        TimelineEventRow(
                            event: event,
                            isFirst: index == 0,
                            isLast: index == events.count - 1
                        )
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

private struct TimelineEventRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    let event: TimelineEvent
    let isFirst: Bool
    let isLast: Bool
    @State private var isConfirmingDelete = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            // The rail: connector – dot – connector.
            VStack(spacing: 0) {
                Rectangle()
                    .fill(.quaternary)
                    .frame(width: 2)
                    .frame(minHeight: 8)
                    .opacity(isFirst ? 0 : 1)

                ZStack {
                    Circle()
                        .fill(Color(hex: event.kind.colorHex).opacity(0.18))
                        .frame(width: 26, height: 26)
                    Image(systemName: event.kind.systemImage)
                        // .subheadline is 11 pt on macOS: the same glyph
                        // size, but a text style rather than a fixed size.
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(hex: event.kind.colorHex))
                }

                Rectangle()
                    .fill(.quaternary)
                    .frame(width: 2)
                    .frame(maxHeight: .infinity)
                    .opacity(isLast ? 0 : 1)
            }
            .frame(width: 26)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(event.title)
                        .font(.callout.weight(.semibold))
                    Spacer()
                    Text(event.occurredAt.custodianDateTimeText)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                if !event.detail.isEmpty {
                    Text(event.detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            .padding(.bottom, isLast ? 0 : 18)
        }
        .contextMenu {
            Button("Delete Event…", role: .destructive) {
                isConfirmingDelete = true
            }
        }
        .confirmationDialog("Delete “\(event.title)”?", isPresented: $isConfirmingDelete) {
            Button("Delete Event", role: .destructive) {
                environment.workflow.deleteEvent(event, context: modelContext)
            }
        } message: {
            Text("Deleting timeline events edits the request’s audit history.")
        }
    }
}
