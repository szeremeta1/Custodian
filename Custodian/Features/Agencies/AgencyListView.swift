//
//  AgencyListView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The agency directory: reusable custodian and contact details for every
//  public body the user works with, and the people at each one.
//

import SwiftData
import SwiftUI

struct AgencyListView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Agency.name) private var agencies: [Agency]
    @State private var searchText = ""
    @State private var isFederalImportPresented = false
    @State private var isConfirmingDelete = false
    @State private var agencyPendingDelete: Agency?

    /// Forms from before forms lived on agencies that no agency claimed.
    @Query(filter: #Predicate<FormTemplate> { $0.agency == nil }) private var unfiledForms: [FormTemplate]
    @State private var isUnfiledFormsPresented = false

    /// Contacts no agency's page lists.
    @Query(filter: #Predicate<Contact> { $0.agency == nil }) private var unfiledContacts: [Contact]
    @State private var isUnfiledContactsPresented = false

    private var filtered: [Agency] {
        guard !searchText.isEmpty else { return agencies }
        return agencies.filter {
            "\($0.name) \($0.municipality) \($0.county) \($0.custodianName) \($0.fax) \($0.parentOrganization) \($0.contactNames)"
                .localizedCaseInsensitiveContains(searchText)
        }
    }

    /// What deleting an agency leaves behind: its requests and its
    /// contacts are kept, without the agency.
    static func deleteMessage(requestCount: Int, contactCount: Int) -> String {
        var sentences = [
            requestCount == 0
                ? "This removes the agency from your directory."
                : "\(requestCount) request\(requestCount == 1 ? " references" : "s reference") this agency; requests keep their venue text but lose the directory link.",
        ]
        if contactCount > 0 {
            sentences.append("Its \(contactCount) contact\(contactCount == 1 ? " is" : "s are") kept, with no agency.")
        }
        return sentences.joined(separator: " ")
    }

    var body: some View {
        @Bindable var appState = appState

        List(selection: $appState.selectedAgency) {
            if !unfiledForms.isEmpty {
                let count = unfiledForms.count
                Button {
                    isUnfiledFormsPresented = true
                } label: {
                    Label(
                        "\(count) form\(count == 1 ? " has" : "s have") no agency",
                        systemImage: "doc.badge.ellipsis"
                    )
                    .lineLimit(1)
                }
                .buttonStyle(.link)
                .help("Give each form its agency")
            }
            if !unfiledContacts.isEmpty {
                let count = unfiledContacts.count
                Button {
                    isUnfiledContactsPresented = true
                } label: {
                    Label(
                        "\(count) contact\(count == 1 ? " has" : "s have") no agency",
                        systemImage: "person.crop.circle.badge.questionmark"
                    )
                    .lineLimit(1)
                }
                .buttonStyle(.link)
                .help("Open these contacts, or give each its agency")
            }
            ForEach(filtered) { agency in
                VStack(alignment: .leading, spacing: 3) {
                    Text(agency.displayName)
                        .font(.body.weight(.medium))
                    HStack(spacing: 6) {
                        if !agency.locationSummary.isEmpty {
                            Text(agency.locationSummary)
                        }
                        Spacer()
                        if !agency.requestList.isEmpty {
                            let count = agency.requestList.count
                            Text("\(count)")
                                .monospacedDigit()
                                .help("\(count) request\(count == 1 ? "" : "s")")
                                .accessibilityLabel("\(count) request\(count == 1 ? "" : "s")")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(.vertical, 3)
                .tag(agency)
                .contextMenu {
                    Button("Delete Agency…", role: .destructive) {
                        agencyPendingDelete = agency
                        isConfirmingDelete = true
                    }
                }
            }
        }
        .listStyle(.inset)
        .onDeleteCommand {
            // ⌫ asks the same question as the context menu's Delete.
            if let selected = appState.selectedAgency {
                agencyPendingDelete = selected
                isConfirmingDelete = true
            }
        }
        .confirmationDialog(
            "Delete “\(agencyPendingDelete?.displayName ?? "")”?",
            isPresented: $isConfirmingDelete,
            presenting: agencyPendingDelete
        ) { agency in
            Button("Delete Agency", role: .destructive) {
                if appState.selectedAgency == agency {
                    appState.selectedAgency = nil
                }
                modelContext.delete(agency)
                try? modelContext.save()
                // The dialog title reads this on the next render — it must
                // not point at a deleted model.
                agencyPendingDelete = nil
            }
        } message: { agency in
            Text(Self.deleteMessage(requestCount: agency.requestList.count, contactCount: agency.contactList.count))
        }
        .searchable(text: $searchText, placement: .sidebar, prompt: "Filter agencies")
        .navigationTitle("Agencies")
        .navigationSubtitle("\(filtered.count)")
        .overlay {
            if filtered.isEmpty {
                ContentUnavailableView(
                    "No Agencies",
                    systemImage: "building.2",
                    description: Text("Add the public bodies you request records from.")
                )
            }
        }
        .toolbar {
            ToolbarItem {
                Menu {
                    Button("New Agency") {
                        let agency = Agency(name: "New Agency")
                        modelContext.insert(agency)
                        appState.selectedAgency = agency
                    }
                    Button("Add Federal Agencies…") {
                        isFederalImportPresented = true
                    }
                } label: {
                    Label("Add", systemImage: "plus")
                } primaryAction: {
                    let agency = Agency(name: "New Agency")
                    modelContext.insert(agency)
                    appState.selectedAgency = agency
                }
                .help("New agency, or browse the federal FOIA directory")
            }
        }
        .sheet(isPresented: $isFederalImportPresented) {
            FederalAgencyImportView()
        }
        .sheet(isPresented: $isUnfiledFormsPresented) {
            UnfiledFormsSheet()
        }
        .sheet(isPresented: $isUnfiledContactsPresented) {
            UnfiledContactsSheet()
        }
    }
}

// MARK: - Detail / editor

struct AgencyDetailView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Bindable var agency: Agency

    /// A busy agency lists its newest requests; the rest are one click away.
    @State private var isShowingAllRequests = false
    private static let requestPreviewCount = 8

    /// The agency's closed days. A change counts its open requests' due
    /// dates again, through the workflow like every deadline change.
    private var closedDays: Binding<String> {
        Binding(
            get: { agency.closedDays },
            set: { text in
                guard text != agency.closedDays else { return }
                agency.closedDays = text
                agency.updatedAt = .now
                environment.workflow.recomputeDeadlines(for: agency, context: modelContext)
            }
        )
    }

    var body: some View {
        Form {
            AgencyScorecardSection(agency: agency)

            Section("Agency") {
                TextField("Name", text: $agency.name, prompt: Text("e.g. Township of Maplewood"))
                TextField("Parent organization", text: $agency.parentOrganization,
                          prompt: Text("e.g. U.S. Department of Justice"))
                TextField("Municipality", text: $agency.municipality)
                TextField("County", text: $agency.county)
                LawPicker(title: "Requests governed by", selection: $agency.defaultLawID, inheritTitle: "Workspace Default")
            }

            Section("Records Custodian") {
                TextField("Custodian name", text: $agency.custodianName)
                TextField("Email", text: $agency.email)
                TextField("Phone", text: $agency.phone)
                TextField("Fax", text: $agency.fax)
                TextField("Website", text: $agency.website)
                TextField("Submission portal URL", text: $agency.portalURL,
                          prompt: Text("e.g. https://efoia.fbi.gov"))
                TextField("Mailing address", text: $agency.mailingAddress, axis: .vertical)
                    .lineLimit(2...4)
                TextField("Appeal office (if different)", text: $agency.appealOfficeContact, axis: .vertical)
                    .lineLimit(2...4)
                Picker("Preferred submission", selection: $agency.preferredSubmissionMethod) {
                    ForEach(SubmissionMethod.allCases) { method in
                        Label(method.displayName, systemImage: method.systemImage).tag(method)
                    }
                }
            }

            AgencyContactsSection(agency: agency)

            AgencyFormsSection(agency: agency)

            Section {
                TextEditor(text: closedDays)
                    .font(.body.monospacedDigit())
                    .frame(minHeight: 44)
                    .accessibilityLabel("Closed days")
            } header: {
                Text("Closed Days")
            } footer: {
                Text("Days this agency's offices are closed beyond its law's holidays, one per line, like “2026-11-27 Day after Thanksgiving”. They don't count as business days for its requests, and open requests' due dates are counted again when the list changes.")
                    .foregroundStyle(.secondary)
            }

            Section("Notes") {
                TextEditor(text: $agency.notes)
                    .frame(minHeight: 70)
            }

            if !agency.requestList.isEmpty {
                Section("Requests (\(agency.requestList.count))") {
                    // Newest filing first (drafts by creation date), like All
                    // Requests. Only the latest few show until asked, so the
                    // agency's own details aren't buried under a long list.
                    let requests = agency.requestList.sorted {
                        ($0.submittedAt ?? $0.createdAt) > ($1.submittedAt ?? $1.createdAt)
                    }
                    ForEach(isShowingAllRequests ? requests : Array(requests.prefix(Self.requestPreviewCount))) { request in
                        Button {
                            appState.open(request)
                        } label: {
                            HStack {
                                Text(request.displayTitle)
                                    .lineLimit(1)
                                Spacer()
                                StatusBadgeView(statusKey: request.statusKey)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if requests.count > Self.requestPreviewCount {
                        Button(isShowingAllRequests ? "Show Fewer" : "Show All \(requests.count) Requests") {
                            isShowingAllRequests.toggle()
                        }
                        .buttonStyle(.link)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: agency) { isShowingAllRequests = false }
        .navigationTitle(agency.displayName)
        .toolbar {
            ToolbarItemGroup {
                if let portal = agency.submissionPortalURL {
                    Link(destination: portal) {
                        Label("Portal", systemImage: "rectangle.portrait.and.arrow.forward")
                    }
                    .help("Open the agency's records submission portal")
                }
                if let url = agency.websiteURL {
                    Link(destination: url) {
                        Label("Website", systemImage: "globe")
                    }
                    .help("Open agency website")
                }
                Button {
                    environment.email.compose(
                        to: agency.email,
                        subject: "",
                        body: "",
                        client: environment.settings.preferredEmailClient
                    )
                } label: {
                    Label("Email", systemImage: "envelope")
                }
                .disabled(agency.email.isEmpty)
                .help("Email the custodian")
                Button {
                    printSummary()
                } label: {
                    Label("Print", systemImage: "printer")
                }
                .help("Print this agency's contact details, track record and requests")
            }
        }
        .focusedSceneValue(\.printCommand, PrintCommand(
            subject: "Agency Summary",
            print: { printSummary() },
            saveAsPDF: { environment.printing.saveAsPDF(summaryJob) }
        ))
    }

    private var summaryJob: PrintJob {
        environment.printing.agencyJob(for: agency, scorecard: environment.reporting.scorecard(for: agency))
    }

    private func printSummary() {
        environment.printing.present(summaryJob)
    }
}
