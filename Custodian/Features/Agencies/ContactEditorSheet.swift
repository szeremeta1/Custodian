//
//  ContactEditorSheet.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A contact's details: a person relevant to records work (a custodian,
//  clerk or attorney), kept on the page of the agency they belong to.
//  Opened from that page, from the contacts that have no agency yet, and
//  from Search Everything.
//

import SwiftData
import SwiftUI

struct ContactEditorSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Bindable var contact: Contact
    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]

    var body: some View {
        NavigationStack {
            Form {
                Section("Contact") {
                    TextField("Name", text: $contact.name)
                    TextField("Role", text: $contact.role, prompt: Text("e.g. Municipal Clerk"))
                    TextField("Organization", text: $contact.organization)
                }
                Section("Reach") {
                    TextField("Email", text: $contact.email)
                    TextField("Phone", text: $contact.phone)
                }
                Section {
                    AgencyPicker(title: "Agency", selection: $contact.agency, noneTitle: "No Agency")
                    Picker("Workspace", selection: $contact.workspace) {
                        Text("None").tag(Workspace?.none)
                        ForEach(workspaces) { workspace in
                            Text(workspace.displayName).tag(Workspace?.some(workspace))
                        }
                    }
                } header: {
                    Text("Links")
                } footer: {
                    Text("A contact is listed on its agency's page.")
                }
                Section("Notes") {
                    TextEditor(text: $contact.notes)
                        .frame(minHeight: 70)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(contact.displayName)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        contact.updatedAt = .now
                        try? modelContext.save()
                        dismiss()
                    }
                }
                ToolbarItem {
                    Button {
                        environment.email.compose(
                            to: contact.email,
                            subject: "",
                            body: "",
                            client: environment.settings.preferredEmailClient
                        )
                    } label: {
                        Label("Email", systemImage: "envelope")
                    }
                    .disabled(contact.email.isEmpty)
                    .help("Email this contact")
                }
            }
        }
        .frame(minWidth: 460, minHeight: 480)
    }
}
