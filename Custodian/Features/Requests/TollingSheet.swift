//
//  TollingSheet.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Records that the agency stopped the response clock while it waited
//  for the requester (FOIA tolling). The new due date is previewed from
//  the deadline engine; the workflow service stores it.
//

import SwiftData
import SwiftUI

struct TollingSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest

    @State private var ruleID = ""
    @State private var tolledOn = Date.now
    @State private var resumedOn = Date.now
    @State private var note = ""

    private var rules: [TollingRule] {
        environment.lawRegistry.law(id: request.lawID)?.tollingRules ?? []
    }

    private var selectedRule: TollingRule? {
        rules.first { $0.id == ruleID } ?? rules.first
    }

    private var resumesBeforeStop: Bool {
        Calendar.current.startOfDay(for: resumedOn) <= Calendar.current.startOfDay(for: tolledOn)
    }

    private var previewDueDate: Date? {
        guard let due = request.effectiveDueDate else { return nil }
        return environment.deadlineEngine.tolledDueDate(
            dueDate: due, tolledOn: tolledOn, resumedOn: resumedOn, lawID: request.lawID
        )
    }

    var body: some View {
        SheetScaffold(
            title: "Record Tolling",
            confirmTitle: "Record Tolling",
            confirmDisabled: selectedRule == nil || resumesBeforeStop
        ) {
            Picker("Reason", selection: $ruleID) {
                ForEach(rules) { rule in
                    Text(rule.name).tag(rule.id)
                }
            }

            if let rule = selectedRule {
                Text("\(rule.citation). \(rule.note)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            DatePicker("Agency stopped the clock", selection: $tolledOn, displayedComponents: .date)
            DatePicker("Agency received your answer", selection: $resumedOn, displayedComponents: .date)

            if resumesBeforeStop {
                Label("The answer must come after the day the clock stopped.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else if let previewDueDate {
                LabeledContent("New response date", value: previewDueDate.custodianDateText)
            }

            TextField("Note (optional)", text: $note, axis: .vertical)
                .lineLimit(2...4)
        } onConfirm: {
            guard let rule = selectedRule else { return }
            environment.workflow.recordTolling(
                request,
                rule: rule,
                tolledOn: tolledOn,
                resumedOn: resumedOn,
                note: note,
                context: modelContext
            )
        }
        .onAppear {
            ruleID = rules.first?.id ?? ""
            // Most tolling letters arrive a week or two after submission.
            if let submitted = request.submittedAt {
                tolledOn = max(submitted, Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now)
            }
        }
    }
}
