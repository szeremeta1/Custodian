//
//  LogContactSheet.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Logs a phone call, portal message or conversation with the agency on
//  the request's timeline: who, when, what was said and what they
//  promised. The entry is sealed like the rest of the timeline, which is
//  what makes it a record of a verbal extension.
//

import SwiftData
import SwiftUI

struct LogContactSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest

    @State private var method: ContactMethod = .phone
    @State private var person = ""
    @State private var date = Date.now
    @State private var summary = ""
    @State private var promised = ""

    private var isEmpty: Bool {
        [person, summary, promised].allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        SheetScaffold(title: "Log Contact", confirmTitle: "Log", confirmDisabled: isEmpty) {
            Picker("How", selection: $method) {
                ForEach(ContactMethod.allCases) { method in
                    Text(method.displayName).tag(method)
                }
            }
            TextField("With", text: $person, prompt: Text("Name and title"))
            DatePicker("When", selection: $date)
            TextField("What was said", text: $summary, axis: .vertical)
                .lineLimit(2...5)
            TextField("What they promised", text: $promised, prompt: Text("Optional, e.g. Records by Friday"), axis: .vertical)
                .lineLimit(1...3)
        } onConfirm: {
            environment.workflow.logContact(
                request, method: method, person: person, summary: summary, promised: promised,
                on: date, context: modelContext
            )
        }
    }
}
