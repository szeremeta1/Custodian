//
//  RequesterSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Requester: who the letters are from, and the fee limit
//  they state.
//

import SwiftData
import SwiftUI

struct RequesterSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @State private var newAddress = ""
    @State private var addressProblem: String?
    @State private var pendingRecheck: [EmailDirectionCorrection]?
    @State private var recheckNote: String?

    var body: some View {
        @Bindable var settings = environment.settings

        Form {
            Section {
                TextField("Name", text: $settings.requesterName)
                    .textContentType(.name)
                TextField("Address", text: $settings.requesterAddress, axis: .vertical)
                    .lineLimit(2...3)
                TextField("Email", text: $settings.requesterEmail)
                    .textContentType(.emailAddress)
                TextField("Phone", text: $settings.requesterPhone)
                    .textContentType(.telephoneNumber)
            } header: {
                Text("Identity")
            } footer: {
                Text("Fills the {{REQUESTER_…}} tokens in generated letters, forms and certifications. Some laws only let a named requester appeal. Nothing here leaves this Mac except in what you send.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                ForEach(settings.otherOwnAddresses, id: \.self) { address in
                    HStack {
                        Text(address)
                            .textSelection(.enabled)
                        Spacer()
                        Button(role: .destructive) {
                            settings.otherOwnAddresses.removeAll { $0 == address }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove \(address)")
                    }
                }
                HStack {
                    TextField("Add an address", text: $newAddress, prompt: Text("name@example.com"))
                        .textContentType(.emailAddress)
                        .onSubmit(addAddress)
                    Button("Add", action: addAddress)
                        .disabled(newAddress.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if let addressProblem {
                    Text(addressProblem)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("Other addresses that are mine")
            } footer: {
                Text("Mail sent from your email above or from any of these is filed as sent by you; everything else is filed as received. Addresses are matched whole, so a similar-looking address is not yours.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("Mail saved earlier") {
                    Button("Recheck Saved Mail…", action: prepareRecheck)
                }
            } footer: {
                Text("Mail filed before an address was added keeps its old sent or received mark until you recheck it. Each request that changes gets a timeline entry, and you can undo the recheck from the Edit menu afterwards.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                TextField("Contact me if fees exceed ($)", text: $settings.feeContactThreshold)
            } header: {
                Text("Fees")
            } footer: {
                Text("Generated letters ask the agency to check with you before charging more than this.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(
            pendingRecheck.map { Self.recheckTitle($0) } ?? "",
            isPresented: Binding(get: { pendingRecheck != nil }, set: { if !$0 { pendingRecheck = nil } }),
            presenting: pendingRecheck
        ) { corrections in
            Button("Recheck \(corrections.count) Email\(corrections.count == 1 ? "" : "s")") {
                let requests = (try? modelContext.fetch(FetchDescriptor<RecordsRequest>())) ?? []
                let done = environment.workflow.recomputeEmailDirections(in: requests, context: modelContext)
                recheckNote = "\(done.count) email\(done.count == 1 ? "" : "s") changed. Edit → Undo takes it back."
            }
        } message: { corrections in
            Text("\(corrections.count(where: { $0.now == .outgoing })) will be marked sent by you and \(corrections.count(where: { $0.now == .incoming })) as received. Nothing else about them changes.")
        }
        .alert("Saved Mail", isPresented: Binding(get: { recheckNote != nil }, set: { if !$0 { recheckNote = nil } })) {
            Button("OK") { recheckNote = nil }
        } message: {
            Text(recheckNote ?? "")
        }
    }

    private static func recheckTitle(_ corrections: [EmailDirectionCorrection]) -> String {
        "Change the direction of \(corrections.count) saved email\(corrections.count == 1 ? "" : "s")?"
    }

    private func addAddress() {
        let text = newAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let settings = environment.settings
        if settings.addOtherOwnAddress(text) {
            newAddress = ""
            addressProblem = nil
        } else if MailDirection.normalized(text) == nil {
            addressProblem = "That isn't an email address."
        } else {
            addressProblem = "That address is already yours."
        }
    }

    private func prepareRecheck() {
        let requests = (try? modelContext.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        let corrections = environment.workflow.emailDirectionCorrections(in: requests)
        if corrections.isEmpty {
            recheckNote = "Every saved email already has the right direction."
        } else {
            pendingRecheck = corrections
        }
    }
}
