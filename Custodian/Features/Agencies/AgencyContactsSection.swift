//
//  AgencyContactsSection.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The people at an agency (its clerk, records liaison, counsel), kept on
//  the agency's own page: add, open, email and delete. Contacts that have
//  no agency yet are placed from `UnfiledContactsSheet`.
//

import SwiftData
import SwiftUI

struct AgencyContactsSection: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let agency: Agency

    var body: some View {
        Section("Contacts") {
            ForEach(agency.contactList) { contact in
                ContactRow(contact: contact) {
                    appState.contactBeingEdited = contact
                }
            }
            Button {
                let contact = Contact(name: "New Contact")
                contact.agency = agency
                modelContext.insert(contact)
                appState.contactBeingEdited = contact
            } label: {
                Label("New Contact", systemImage: "plus")
            }
            .buttonStyle(.link)
            .help("Add a person at this agency")
        }
    }
}

// MARK: - Row

/// One contact: name and role, with email beside it and the rest in the
/// context menu. Clicking the row opens the contact's details.
struct ContactRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let contact: Contact
    let open: () -> Void

    @State private var isConfirmingDelete = false

    var body: some View {
        HStack(spacing: 10) {
            Button(action: open) {
                HStack(spacing: 10) {
                    Image(systemName: "person.crop.circle")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(contact.displayName)
                            .lineLimit(1)
                        if !contact.reachSummary.isEmpty {
                            Text(contact.reachSummary)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Show this contact's details")

            Button {
                email()
            } label: {
                Label("Email", systemImage: "envelope")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .disabled(contact.email.isEmpty)
            .help(contact.email.isEmpty ? "No email address" : "Email \(contact.displayName)")
        }
        .contextMenu {
            Button {
                open()
            } label: {
                Text("Contact Details…")
            }
            Button {
                email()
            } label: {
                Text("Email")
            }
            .disabled(contact.email.isEmpty)
            Divider()
            Button("Delete Contact…", role: .destructive) {
                isConfirmingDelete = true
            }
        }
        .confirmationDialog(
            "Delete “\(contact.displayName)”?",
            isPresented: $isConfirmingDelete
        ) {
            Button("Delete Contact", role: .destructive) {
                modelContext.delete(contact)
                try? modelContext.save()
            }
        } message: {
            Text("This removes the contact from your directory.")
        }
    }

    private func email() {
        environment.email.compose(
            to: contact.email,
            subject: "",
            body: "",
            client: environment.settings.preferredEmailClient
        )
    }
}

// MARK: - Contacts with no agency

/// Contacts no agency lists: made before contacts lived on agencies, tied
/// only to a workspace, or added by an assistant without one. Each can be
/// given its agency here, or opened and kept as it is.
struct UnfiledContactsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(filter: #Predicate<Contact> { $0.agency == nil }, sort: \Contact.name)
    private var contacts: [Contact]

    @State private var contactBeingEdited: Contact?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(contacts) { contact in
                        VStack(alignment: .leading, spacing: 6) {
                            ContactRow(contact: contact) {
                                contactBeingEdited = contact
                            }
                            UnfiledContactAgencyPicker(contact: contact)
                        }
                    }
                } footer: {
                    Text("A contact moves to its agency's page as soon as you choose one.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Contacts Without an Agency")
            .overlay {
                if contacts.isEmpty {
                    ContentUnavailableView(
                        "Every Contact Has an Agency",
                        systemImage: "checkmark.circle",
                        description: Text("Contacts are kept on each agency's page.")
                    )
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        try? modelContext.save()
                        dismiss()
                    }
                }
            }
            .sheet(item: $contactBeingEdited) { contact in
                ContactEditorSheet(contact: contact)
            }
        }
        .frame(minWidth: 520, minHeight: 420)
    }
}

private struct UnfiledContactAgencyPicker: View {
    @Bindable var contact: Contact

    var body: some View {
        AgencyPicker(title: "Agency", selection: $contact.agency, noneTitle: "No Agency Yet")
    }
}
