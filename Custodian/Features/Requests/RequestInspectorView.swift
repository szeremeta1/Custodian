//
//  RequestInspectorView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Structured metadata editing in the trailing inspector: venue, dates,
//  deadline override, tags, tracking fields, and the governing law's
//  guidance — everything that would clutter the main canvas.
//

import SwiftData
import SwiftUI

struct RequestInspectorView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    @Bindable var request: RecordsRequest

    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]
    @Query(sort: \Tag.name) private var allTags: [Tag]
    @State private var newTagName = ""
    @State private var recordSheet: RecordSheet?

    var body: some View {
        Form {
            Section("Workspace") {
                Picker("Workspace", selection: Binding(
                    get: { request.workspace },
                    set: { environment.workflow.move(request, to: $0, context: modelContext) }
                )) {
                    Text("None").tag(Workspace?.none)
                    ForEach(workspaces.filter { !$0.isArchived || $0 == request.workspace }) { workspace in
                        Text(workspace.displayName).tag(Workspace?.some(workspace))
                    }
                }
                .labelsHidden()
            }

            Section("Agency & Venue") {
                AgencyPicker(title: "Agency", selection: Binding(
                    get: { request.agency },
                    set: { environment.workflow.changeAgency(of: request, to: $0, context: modelContext) }
                ))
                TextField("Custodian", text: tracked(\.custodianName))
                TextField("Municipality", text: tracked(\.municipality))
                TextField("County", text: tracked(\.county))
            }

            Section("Submission") {
                if let submitted = request.submittedAt {
                    LabeledRow(label: "Submitted", value: submitted.custodianDateText)
                    if let received = request.agencyReceivedAt {
                        LabeledRow(label: "Received by agency", value: received.custodianDateText)
                    }
                    if let reply = request.lastReplyAt {
                        LabeledRow(label: "Last reply", value: reply.custodianDateText)
                    }
                    Button("Correct Filed Date…") { recordSheet = .filedDate }
                    Button(request.agencyReceivedAt == nil ? "Set Received Date…" : "Change Received Date…") {
                        recordSheet = .receivedDate
                    }
                    if request.agencyReceivedAt != nil {
                        Button("Clear Received Date") {
                            environment.workflow.setAgencyReceivedDate(request, to: nil, context: modelContext)
                        }
                    }
                }
                Picker("Method", selection: tracked(\.submissionMethod)) {
                    ForEach(SubmissionMethod.allCases) { method in
                        Text(method.displayName).tag(method)
                    }
                }
                TextField("Confirmation #", text: tracked(\.confirmationNumber))
            }

            Section("Deadline") {
                if let statutory = request.statutoryDueAt {
                    LabeledRow(label: "Statutory due", value: statutory.custodianDateText)
                }
                if let extended = request.extendedDueAt {
                    LabeledRow(label: "Extension until", value: extended.custodianDateText)
                    let tier = environment.lawRegistry.law(id: request.lawID)?
                        .extensionTiers.first(where: { $0.id == request.extensionTierID })
                    if let tier {
                        LabeledRow(label: "Extension type", value: tier.name)
                    }
                    if let notice = request.extensionNoticeOn {
                        LabeledRow(label: "Notice received", value: notice.custodianDateText)
                    }
                    if request.extensionNoticeWasLate {
                        Label(
                            ["Notice arrived after the original deadline.", tier?.lateNoticeConsequence ?? ""]
                                .filter { !$0.isEmpty }
                                .joined(separator: " "),
                            systemImage: "exclamationmark.triangle"
                        )
                        .font(.caption)
                        .foregroundStyle(.orange)
                    }
                }
                DeadlineOverrideControl(request: request)
                if request.submittedAt != nil {
                    if let pause = request.openClockPause {
                        Label(
                            "Clock stopped since \(pause.startedOn.custodianDateText)\(pause.reason.isEmpty ? "" : ": \(pause.reason)")",
                            systemImage: "pause.circle"
                        )
                        .font(.caption)
                        .foregroundStyle(.orange)
                        Button("Restart Clock…") { recordSheet = .restartClock }
                    } else {
                        Button("Stop Clock…") { recordSheet = .stopClock }
                    }
                    Button("Record Reply…") { recordSheet = .reply }
                }
            }

            Section("Tracking") {
                InspectorReferenceNumber(request: request)
                    .id(request.uid)
                WhenAssigneeInUse(orWhen: !request.assignedTo.isEmpty) {
                    TextField("Assigned to", text: tracked(\.assignedTo))
                }
                TextField("Topic", text: tracked(\.topic), prompt: Text("Investigation or subject"))
                TextField("Identifiers", text: tracked(\.identifiers), prompt: Text("Case, lot or permit numbers"), axis: .vertical)
                    .lineLimit(1...3)
                TextField("Reference URL", text: tracked(\.referenceURLString))
                Toggle("Commercial use", isOn: tracked(\.isCommercialUse))
                TextField("Records received", text: tracked(\.recordsReceivedSummary), axis: .vertical)
                    .lineLimit(2...5)
            }

            Section("Tags") {
                if !request.tagList.isEmpty {
                    FlowingTags(request: request)
                }
                if !allTags.isEmpty {
                    // Tick tags the library already has, so a second
                    // spelling of the same tag isn't typed by accident.
                    SearchableMultiPicker(
                        title: "Existing tags",
                        selection: tagSelection,
                        emptyTitle: "Choose",
                        choices: allTags.map { tag in
                            let count = tag.requests?.count ?? 0
                            return PickerChoice(value: tag, title: tag.displayName,
                                                subtitle: count == 1 ? "1 request" : "\(count) requests")
                        },
                        prompt: "Search tags"
                    )
                }
                HStack {
                    TextField("New tag", text: $newTagName)
                        .onSubmit(addTag)
                    Button("Add", action: addTag)
                        .disabled(newTagName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            if let law = environment.lawRegistry.law(id: request.lawID) {
                if request.lawID == FederalFOIA.lawID {
                    Section("FOIA") {
                        // Optional selection: an unset category is honestly
                        // "Not Set" — the letter omits the fee statement
                        // until the user actually chooses one.
                        Picker("Fee category", selection: Binding(
                            get: { request.foiaFeeCategory },
                            set: { request.foiaFeeCategory = $0; request.updatedAt = .now; try? modelContext.saveForUndo() }
                        )) {
                            Text("Not Set").tag(FOIAFeeCategory?.none)
                            ForEach(FOIAFeeCategory.allCases) { category in
                                Text(category.displayName).tag(FOIAFeeCategory?.some(category))
                            }
                        }
                        Toggle("Expedited processing requested", isOn: Binding(
                            get: { request.expeditedRequested },
                            set: { request.expeditedRequested = $0; request.updatedAt = .now; try? modelContext.saveForUndo() }
                        ))
                    }
                }

                Section("Governing Law") {
                    if request.submittedAt == nil {
                        // Changeable while the request is a draft; after
                        // submission the law that computed the deadline is
                        // part of the historical record.
                        LawPicker(title: "Statute", selection: Binding(
                            get: { request.lawID },
                            set: { newLawID in
                                request.lawID = newLawID
                                // FOIA-only facts don't belong on requests
                                // governed by other laws.
                                if newLawID != FederalFOIA.lawID {
                                    request.feeCategoryRaw = ""
                                    request.expeditedRequested = false
                                }
                                request.updatedAt = .now
                                try? modelContext.saveForUndo()
                            }
                        ))
                    } else {
                        LabeledRow(label: "Statute", value: law.displayName)
                    }
                    LabeledRow(label: "Citation", value: law.citation)
                    LabeledRow(label: "Response window", value: law.responsePeriod.displayText)

                    DisclosureGroup("Practice notes") {
                        ForEach(law.practiceNotes, id: \.self) { note in
                            Text(note)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 2)
                        }
                    }

                    if !law.officialResources.isEmpty {
                        DisclosureGroup("Official links") {
                            ForEach(law.officialResources) { resource in
                                Link(destination: resource.url) {
                                    Label(resource.title, systemImage: resource.kind.systemImage)
                                }
                                .font(.caption)
                                .help(resource.summary.isEmpty
                                      ? "\(resource.kind.displayName): \(resource.url.absoluteString)"
                                      : resource.summary)
                            }
                        }
                    }

                    let holidays = environment.deadlineEngine.upcomingHolidays(lawID: request.lawID)
                    if !holidays.isEmpty {
                        DisclosureGroup("Upcoming holidays") {
                            ForEach(holidays) { holiday in
                                LabeledContent(holiday.name) {
                                    Text(holiday.date.custodianDateText)
                                }
                                .font(.caption)
                            }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .sheet(item: $recordSheet) { sheet in
            RecordSheetView(request: request, sheet: sheet)
        }
    }

    /// Binding to a field on the request that also stamps `updatedAt`,
    /// so the list's recency sort tracks inspector edits.
    private func tracked<Value>(_ keyPath: ReferenceWritableKeyPath<RecordsRequest, Value>) -> Binding<Value> {
        Binding(
            get: { request[keyPath: keyPath] },
            set: {
                request[keyPath: keyPath] = $0
                request.updatedAt = .now
            }
        )
    }

    /// The request's tags as a set the tag picker can tick and untick.
    private var tagSelection: Binding<Set<Tag>> {
        Binding(
            get: { Set(request.tagList) },
            set: { chosen in
                let current = Set(request.tagList)
                current.subtracting(chosen).forEach(request.removeTag)
                chosen.subtracting(current).forEach(request.addTag)
                try? modelContext.saveForUndo()
            }
        )
    }

    private func addTag() {
        let name = newTagName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        request.addTag(TagService.findOrCreate(named: name, context: modelContext))
        newTagName = ""
        try? modelContext.saveForUndo()
    }
}

// MARK: - Reference number

/// Edits the reference number as a draft: a number another request uses
/// is named beneath the field and never saved; leaving the field with one
/// puts the saved number back.
private struct InspectorReferenceNumber: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest
    @State private var draft = ""

    private var owner: RecordsRequest? {
        environment.workflow.requestUsing(referenceNumber: draft, except: request, context: modelContext)
    }

    var body: some View {
        ReferenceNumberField(number: $draft, takenBy: owner, onCommit: commit)
            .onAppear { draft = request.registerID }
            // Undo, or an assistant, changed it.
            .onChange(of: request.registerID) { _, stored in draft = stored }
    }

    private func commit() {
        do {
            try environment.workflow.setReferenceNumber(request, to: draft, context: modelContext)
        } catch {
            draft = request.registerID
        }
    }
}

// MARK: - Record corrections

/// The small dated forms behind the inspector's record buttons.
private enum RecordSheet: String, Identifiable {
    case filedDate, receivedDate, stopClock, restartClock, reply
    var id: String { rawValue }

    var title: String {
        switch self {
        case .filedDate: "Correct Filed Date"
        case .receivedDate: "Received by Agency"
        case .stopClock: "Stop Clock"
        case .restartClock: "Restart Clock"
        case .reply: "Record Reply"
        }
    }

    var explanation: String {
        switch self {
        case .filedDate: "The statutory due date is worked out again from the corrected date."
        case .receivedDate: "Under laws that count from receipt, the deadline is worked out from this date."
        case .stopClock: "No deadline runs, counts or reminds until the clock restarts."
        case .restartClock: "The business days the clock was stopped move the due date out by as much."
        case .reply: "An interim reply sets the last reply date. An acknowledgement also marks the request acknowledged."
        }
    }
}

private struct RecordSheetView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let request: RecordsRequest
    let sheet: RecordSheet

    @State private var date = Date.now
    @State private var text = ""
    @State private var kind = InterimReplyKind.acknowledgement
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(sheet.title).font(.headline)
            Text(sheet.explanation).font(.callout).foregroundStyle(.secondary)
            Form {
                if sheet == .reply {
                    Picker("Kind", selection: $kind) {
                        ForEach(InterimReplyKind.allCases) { Text($0.displayName).tag($0) }
                    }
                }
                DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                switch sheet {
                case .stopClock: TextField("Reason", text: $text, prompt: Text("Waiting on clarification"))
                case .reply: TextField("Summary", text: $text, axis: .vertical).lineLimit(2...4)
                default: EmptyView()
                }
            }
            if let failure {
                Text(failure).font(.caption).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Record", action: record)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 380)
        .onAppear {
            switch sheet {
            case .filedDate: date = request.submittedAt ?? .now
            case .receivedDate: date = request.agencyReceivedAt ?? request.submittedAt ?? .now
            case .restartClock, .stopClock, .reply: date = .now
            }
        }
    }

    private func record() {
        let workflow = environment.workflow
        do {
            switch sheet {
            case .filedDate: workflow.correctFiledDate(request, to: date, context: modelContext)
            case .receivedDate: workflow.setAgencyReceivedDate(request, to: date, context: modelContext)
            case .stopClock: try workflow.pauseClock(request, on: date, reason: text.trimmingCharacters(in: .whitespacesAndNewlines), context: modelContext)
            case .restartClock: try workflow.resumeClock(request, on: date, context: modelContext)
            case .reply: workflow.recordReply(request, kind: kind, on: date, summary: text.trimmingCharacters(in: .whitespacesAndNewlines), context: modelContext)
            }
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}

// MARK: - Deadline override

private struct DeadlineOverrideControl: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    let request: RecordsRequest

    var body: some View {
        if request.overrideDueAt != nil {
            // Live adjustments don't log events (the initial set already did).
            DatePicker(
                "Override",
                selection: Binding(
                    get: { request.overrideDueAt ?? .now },
                    set: { environment.workflow.overrideDeadline(request, to: $0, logEvent: false, context: modelContext) }
                ),
                displayedComponents: .date
            )
            Button("Clear Override") {
                environment.workflow.overrideDeadline(request, to: nil, context: modelContext)
            }
        } else {
            Button("Set Manual Override…") {
                environment.workflow.overrideDeadline(
                    request,
                    to: request.effectiveDueDate ?? .now,
                    context: modelContext
                )
            }
        }
    }
}

// MARK: - Tag chips with removal

private struct FlowingTags: View {
    @Environment(\.modelContext) private var modelContext
    let request: RecordsRequest

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), alignment: .leading)], alignment: .leading, spacing: 4) {
            ForEach(request.tagList) { tag in
                TagChipView(tag: tag)
                    .contextMenu {
                        Button("Remove Tag") {
                            request.removeTag(tag)
                            try? modelContext.saveForUndo()
                        }
                    }
            }
        }
    }
}
