//
//  RequestEditorView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Sheet for creating a request. Live validation from the governing law
//  provider appears beneath the editor — advisory, never blocking (only
//  an empty title blocks creation).
//

import SwiftData
import SwiftUI

struct RequestEditorView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    var workspace: Workspace?

    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]
    @Query(sort: \Agency.name) private var agencies: [Agency]

    @State private var title = ""
    /// Starts as the library's next number (empty when it doesn't number
    /// its requests); the user can change or clear it.
    @State private var referenceNumber = ""
    @State private var requestText = ""
    @State private var selectedWorkspace: Workspace?
    @State private var selectedAgency: Agency?
    @State private var assignedTo = ""
    @State private var isCommercialUse = false
    @State private var selectedLawID = NewJerseyOPRA.lawID

    // FOIA-specific facts, shown only when a fee-category law governs.
    /// Unset until the user chooses: the letter omits the fee statement
    /// rather than claiming a category nobody picked (as the inspector).
    @State private var feeCategory: FOIAFeeCategory?
    @State private var expeditedRequested = false

    @State private var aiSuggestions: RequestFieldSuggestions?
    @State private var isExtracting = false
    @State private var extractionError: String?

    private var law: (any PublicRecordsLaw)? {
        environment.lawRegistry.law(id: selectedLawID)
    }

    private var isFOIA: Bool {
        selectedLawID == FederalFOIA.lawID
    }

    private var validationIssues: [ValidationIssue] {
        guard let law else { return [] }
        let draft = RequestDraft(
            title: title,
            bodyText: requestText,
            agencyName: selectedAgency?.name ?? "",
            custodianName: selectedAgency?.custodianName ?? "",
            isCommercialUse: isCommercialUse,
            submissionMethod: selectedAgency?.preferredSubmissionMethod,
            requesterName: environment.settings.requesterName
        )
        return law.validate(draft).sorted { $0.severity > $1.severity }
    }

    /// The request already using the typed reference number, if any.
    private var referenceNumberOwner: RecordsRequest? {
        environment.workflow.requestUsing(referenceNumber: referenceNumber, context: modelContext)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Title", text: $title, prompt: Text("e.g. Police reports — Main St, March 2026"))

                    ReferenceNumberField(number: $referenceNumber, takenBy: referenceNumberOwner)

                    Picker("Workspace", selection: $selectedWorkspace) {
                        Text("None").tag(Workspace?.none)
                        ForEach(workspaces.filter { !$0.isArchived }) { workspace in
                            Text(workspace.displayName).tag(Workspace?.some(workspace))
                        }
                    }

                    Picker("Agency", selection: $selectedAgency) {
                        Text("None").tag(Agency?.none)
                        ForEach(agencies) { agency in
                            Text(agency.displayName).tag(Agency?.some(agency))
                        }
                    }

                    Picker("Governing law", selection: $selectedLawID) {
                        ForEach(environment.lawRegistry.all, id: \.id) { law in
                            Text(law.displayName).tag(law.id)
                        }
                    }

                    TextField("Assigned To", text: $assignedTo)

                    Toggle("Commercial use", isOn: $isCommercialUse)
                }

                if isFOIA {
                    Section("FOIA") {
                        Picker("Fee category", selection: $feeCategory) {
                            Text("Not Set").tag(FOIAFeeCategory?.none)
                            ForEach(FOIAFeeCategory.allCases) { category in
                                Text(category.displayName).tag(FOIAFeeCategory?.some(category))
                            }
                        }
                        Toggle("Request expedited processing", isOn: $expeditedRequested)
                        if expeditedRequested {
                            Text("Expedited processing requires a certified statement of compelling need — the Generator adds the section and prompts for the justification.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Records Requested") {
                    TextEditor(text: $requestText)
                        .font(.body)
                        .frame(minHeight: 140)

                    if environment.intelligence != nil {
                        HStack(spacing: 8) {
                            Button {
                                autofillFromDescription()
                            } label: {
                                Label("Autofill from Description", systemImage: "sparkles")
                            }
                            .disabled(isExtracting || requestText.trimmingCharacters(in: .whitespaces).count < 20)
                            .help("Apple Intelligence fills in the title, agency, and tags from the text above. Runs entirely on this Mac.")

                            if isExtracting {
                                ProgressView()
                                    .controlSize(.small)
                            }
                            if let extractionError {
                                Text(extractionError)
                                    .font(.caption)
                                    .foregroundStyle(.red)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                    }
                }

                if !validationIssues.isEmpty {
                    Section("\(law?.terminology.statuteShortName ?? "Law") Review") {
                        ForEach(validationIssues) { issue in
                            ValidationIssueRow(issue: issue)
                        }
                    }
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Create Request") { create() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || referenceNumberOwner != nil)
            }
            .padding()
        }
        .frame(width: 560, height: 620)
        .navigationTitle("New Request")
        .onAppear {
            selectedWorkspace = workspace ?? workspaces.first(where: { !$0.isArchived })
            selectedLawID = selectedWorkspace?.defaultLawID ?? NewJerseyOPRA.lawID
            referenceNumber = environment.workflow.nextReferenceNumber(context: modelContext) ?? ""
        }
        .onChange(of: selectedAgency) {
            // The agency knows its own law: picking the FBI flips the
            // request to FOIA. An agency without a law of its own (every
            // ordinary NJ agency) falls back to the workspace default —
            // otherwise switching FBI → Maplewood would leave a township
            // request on the federal clock.
            if let agencyLaw = selectedAgency?.defaultLawID, !agencyLaw.isEmpty {
                selectedLawID = agencyLaw
            } else {
                selectedLawID = selectedWorkspace?.defaultLawID ?? NewJerseyOPRA.lawID
            }
        }
        .onChange(of: selectedWorkspace) {
            if selectedAgency?.defaultLawID.isEmpty != false {
                selectedLawID = selectedWorkspace?.defaultLawID ?? NewJerseyOPRA.lawID
            }
        }
    }

    private func autofillFromDescription() {
        guard let intelligence = environment.intelligence else { return }
        isExtracting = true
        extractionError = nil
        let text = requestText
        Task {
            defer { isExtracting = false }
            do {
                let suggestions = try await intelligence.extractRequestDetails(from: text)
                apply(suggestions)
            } catch {
                extractionError = "Couldn't analyze the description."
            }
        }
    }

    private func apply(_ suggestions: RequestFieldSuggestions) {
        aiSuggestions = suggestions
        if title.trimmingCharacters(in: .whitespaces).isEmpty, !suggestions.title.isEmpty {
            title = suggestions.title
        }
        if selectedAgency == nil, !suggestions.agencyName.isEmpty {
            selectedAgency = agencies.first {
                $0.name.localizedCaseInsensitiveContains(suggestions.agencyName)
                    || suggestions.agencyName.localizedCaseInsensitiveContains($0.name)
            }
        }
        if suggestions.isCommercialUse {
            isCommercialUse = true
        }
    }

    private func create() {
        let request = environment.workflow.createRequest(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            in: selectedWorkspace,
            agency: selectedAgency,
            referenceNumber: referenceNumber,
            context: modelContext
        )
        request.requestText = requestText
        request.assignedTo = assignedTo
        request.isCommercialUse = isCommercialUse
        request.lawID = selectedLawID
        if isFOIA {
            request.foiaFeeCategory = feeCategory
            request.expeditedRequested = expeditedRequested
        }

        // Venue details and tags inferred by Apple Intelligence, when the
        // agency record didn't already supply them.
        if let aiSuggestions {
            if request.municipality.isEmpty { request.municipality = aiSuggestions.municipality }
            if request.county.isEmpty { request.county = aiSuggestions.county }
            for tagName in aiSuggestions.suggestedTags {
                request.addTag(TagService.findOrCreate(named: tagName, context: modelContext))
            }
        }
        try? modelContext.saveForUndo()
        dismiss()
        appState.open(request)
    }
}

struct ValidationIssueRow: View {
    let issue: ValidationIssue

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: issue.severity.systemImage)
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(issue.message)
                    .font(.callout)
                if let suggestion = issue.suggestion {
                    Text(suggestion)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var color: Color {
        switch issue.severity {
        case .error: .red
        case .warning: .orange
        case .info: .blue
        }
    }
}
