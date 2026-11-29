//
//  FollowUpSheet.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  On-device AI drafts a follow-up for an unanswered request; the user
//  reviews and edits before anything leaves the app. Only reachable when
//  Apple Intelligence is available.
//

import SwiftData
import SwiftUI

struct FollowUpSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    let request: RecordsRequest

    @State private var draft = ""
    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var didCopy = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(.tint)
                Text("Follow-Up Draft")
                    .font(.headline)
                Spacer()
                Text("Generated on this Mac")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(16)

            Divider()

            ZStack {
                TextEditor(text: $draft)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .padding(12)

                if isGenerating {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("Drafting…")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.regularMaterial)
                }
            }
            .frame(minHeight: 320)

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal)
                    .padding(.bottom, 6)
            }

            Divider()

            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)

                Button {
                    generate()
                } label: {
                    Label("Regenerate", systemImage: "arrow.clockwise")
                }
                .disabled(isGenerating)

                Spacer()

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(draft, forType: .string)
                    didCopy = true
                } label: {
                    Label(didCopy ? "Copied" : "Copy", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                }
                .disabled(draft.isEmpty || isGenerating)

                Button {
                    composeEmail()
                } label: {
                    Label("Compose Email", systemImage: "envelope")
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(draft.isEmpty || isGenerating)
            }
            .padding()
        }
        .frame(width: 620, height: 520)
        .task { generate() }
        // "Copied" describes the clipboard; once the draft is edited the
        // clipboard holds an older version.
        .onChange(of: draft) { didCopy = false }
    }

    private func generate() {
        guard let intelligence = environment.intelligence else { return }
        isGenerating = true
        errorMessage = nil
        didCopy = false

        let law = environment.lawRegistry.law(id: request.lawID)
        let context = FollowUpContext(
            requestTitle: request.displayTitle,
            agencyName: request.agency?.displayName ?? request.municipality,
            custodianName: request.custodianName,
            requestText: request.requestText,
            submittedDate: request.submittedAt.map { Formatters.letterDate.string(from: $0) } ?? "not recorded",
            dueDate: request.effectiveDueDate.map { Formatters.letterDate.string(from: $0) } ?? "not recorded",
            statusName: environment.statusCatalog.name(for: request.statusKey),
            requesterName: environment.settings.requesterName,
            lawName: law?.displayName ?? "the public records law",
            citation: law?.citation ?? ""
        )

        Task {
            defer { isGenerating = false }
            do {
                draft = try await intelligence.draftFollowUp(for: context)
            } catch {
                errorMessage = "Drafting failed — the on-device model may still be downloading."
            }
        }
    }

    private func composeEmail() {
        let law = environment.lawRegistry.law(id: request.lawID)
        environment.email.compose(
            to: request.agency?.email ?? "",
            subject: "Follow-up: \(law?.terminology.requestNoun ?? "Records Request") — \(request.displayTitle)",
            body: draft,
            client: environment.settings.preferredEmailClient
        )
        dismiss()
    }
}
