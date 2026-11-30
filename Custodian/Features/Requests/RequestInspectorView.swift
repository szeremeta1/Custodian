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

    @Query(sort: \Agency.name) private var agencies: [Agency]
    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]
    @State private var newTagName = ""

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
                Picker("Agency", selection: Binding(
                    get: { request.agency },
                    set: { updateAgency($0) }
                )) {
                    Text("None").tag(Agency?.none)
                    ForEach(agencies) { agency in
                        Text(agency.displayName).tag(Agency?.some(agency))
                    }
                }
                TextField("Custodian", text: tracked(\.custodianName))
                TextField("Municipality", text: tracked(\.municipality))
                TextField("County", text: tracked(\.county))
            }

            Section("Submission") {
                if let submitted = request.submittedAt {
                    LabeledRow(label: "Submitted", value: submitted.custodianDateText)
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
            }

            Section("Tracking") {
                TextField("Assigned to", text: tracked(\.assignedTo))
                TextField("Reference URL", text: tracked(\.referenceURLString))
                Toggle("Commercial use", isOn: tracked(\.isCommercialUse))
                TextField("Records received", text: tracked(\.recordsReceivedSummary), axis: .vertical)
                    .lineLimit(2...5)
            }

            Section("Tags") {
                if !request.tagList.isEmpty {
                    FlowingTags(request: request)
                }
                HStack {
                    TextField("Add tag", text: $newTagName)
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
                        Picker("Statute", selection: Binding(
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
                        )) {
                            ForEach(environment.lawRegistry.all, id: \.id) { law in
                                Text(law.displayName).tag(law.id)
                            }
                        }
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

    /// Mirrors the editor's agency behavior: a newly assigned agency
    /// contributes its venue defaults, and its law governs — picking the
    /// FBI makes this a FOIA request. An agency without a law of its own
    /// falls back to the workspace default. After submission the law that
    /// computed the deadline is part of the historical record, so it
    /// never flips.
    private func updateAgency(_ agency: Agency?) {
        guard agency != request.agency else { return }
        request.agency = agency
        if let agency {
            // On a submitted request the recorded submission method is how
            // it was actually sent — the new agency's preference must not
            // rewrite that history.
            let recordedMethod = request.submissionMethodRaw
            request.adoptAgencyDefaults(from: agency)
            if request.submittedAt != nil {
                request.submissionMethodRaw = recordedMethod
            }
        }
        if request.submittedAt == nil {
            let newLawID: String
            if let agencyLaw = agency?.defaultLawID, !agencyLaw.isEmpty {
                newLawID = agencyLaw
            } else {
                newLawID = request.workspace?.defaultLawID ?? NewJerseyOPRA.lawID
            }
            if request.lawID != newLawID {
                request.lawID = newLawID
                // FOIA-only facts don't belong on requests governed by
                // other laws.
                if newLawID != FederalFOIA.lawID {
                    request.feeCategoryRaw = ""
                    request.expeditedRequested = false
                }
            }
        }
        request.updatedAt = .now
        try? modelContext.saveForUndo()
    }

    private func addTag() {
        let name = newTagName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        request.addTag(TagService.findOrCreate(named: name, context: modelContext))
        newTagName = ""
        try? modelContext.saveForUndo()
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
