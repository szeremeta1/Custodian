//
//  ContactListView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  People relevant to records work — custodians, clerks, attorneys —
//  optionally linked to agencies and workspaces.
//

import SwiftData
import SwiftUI

struct ContactListView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Contact.name) private var contacts: [Contact]
    @State private var searchText = ""
    @State private var isConfirmingDelete = false
    @State private var contactPendingDelete: Contact?

    private var filtered: [Contact] {
        guard !searchText.isEmpty else { return contacts }
        return contacts.filter {
            "\($0.name) \($0.role) \($0.organization) \($0.email)"
                .localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        @Bindable var appState = appState

        List(selection: $appState.selectedContact) {
            ForEach(filtered) { contact in
                VStack(alignment: .leading, spacing: 3) {
                    Text(contact.displayName)
                        .font(.body.weight(.medium))
                    if !contact.subtitle.isEmpty {
                        Text(contact.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 3)
                .tag(contact)
                .contextMenu {
                    Button("Delete Contact…", role: .destructive) {
                        contactPendingDelete = contact
                        isConfirmingDelete = true
                    }
                }
            }
        }
        .listStyle(.inset)
        .onDeleteCommand {
            // ⌫ asks the same question as the context menu's Delete.
            if let selected = appState.selectedContact {
                contactPendingDelete = selected
                isConfirmingDelete = true
            }
        }
        .confirmationDialog(
            "Delete “\(contactPendingDelete?.displayName ?? "")”?",
            isPresented: $isConfirmingDelete,
            presenting: contactPendingDelete
        ) { contact in
            Button("Delete Contact", role: .destructive) {
                if appState.selectedContact == contact {
                    appState.selectedContact = nil
                }
                modelContext.delete(contact)
                try? modelContext.save()
                // The dialog title reads this on the next render — it must
                // not point at a deleted model.
                contactPendingDelete = nil
            }
        } message: { _ in
            Text("This removes the contact from your directory.")
        }
        .searchable(text: $searchText, placement: .sidebar, prompt: "Filter contacts")
        .navigationTitle("Contacts")
        .overlay {
            if filtered.isEmpty {
                ContentUnavailableView("No Contacts", systemImage: "person.2")
            }
        }
        .toolbar {
            ToolbarItem {
                Button {
                    let contact = Contact(name: "New Contact")
                    modelContext.insert(contact)
                    appState.selectedContact = contact
                } label: {
                    Label("New Contact", systemImage: "plus")
                }
            }
        }
    }
}

struct ContactDetailView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    @Bindable var contact: Contact
    @Query(sort: \Agency.name) private var agencies: [Agency]
    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]

    var body: some View {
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
            Section("Links") {
                Picker("Agency", selection: $contact.agency) {
                    Text("None").tag(Agency?.none)
                    ForEach(agencies) { agency in
                        Text(agency.displayName).tag(Agency?.some(agency))
                    }
                }
                Picker("Workspace", selection: $contact.workspace) {
                    Text("None").tag(Workspace?.none)
                    ForEach(workspaces) { workspace in
                        Text(workspace.displayName).tag(Workspace?.some(workspace))
                    }
                }
            }
            Section("Notes") {
                TextEditor(text: $contact.notes)
                    .frame(minHeight: 70)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(contact.displayName)
        .toolbar {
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
            }
        }
    }
}
