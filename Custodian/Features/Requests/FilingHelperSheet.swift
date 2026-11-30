//
//  FilingHelperSheet.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Filing a request on FOIA.gov or an agency portal, one box at a time:
//  each answer the form asks for with its own Copy button, and buttons
//  that open the form, the portal or a new email. Nothing is submitted
//  for the requester; FOIA.gov's form has no public submission API.
//

import AppKit
import SwiftData
import SwiftUI

struct FilingHelperSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let request: RecordsRequest

    @State private var packet: FilingPacket?
    @State private var copiedFieldID: String?

    private var destinations: [FilingDestination] {
        let agency = request.agency
        let record = agency.flatMap { environment.federalDirectory.record(forAgencyNamed: $0.name) }
        return FilingDestination.all(
            portal: agency?.submissionPortalURL,
            foiaGovForm: record?.foiaGovURL,
            email: agency?.email ?? ""
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("Filing Helper")
                .font(.headline)
                .padding(.top, 18)

            Form {
                Section {
                    if destinations.isEmpty {
                        Text("This agency has no portal, FOIA.gov form or email on file. Add one in the agency's details, or import it from the federal directory.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(destinations) { destination in
                            Button {
                                open(destination)
                            } label: {
                                Label(destination.title, systemImage: destination.systemImage)
                            }
                            .buttonStyle(.link)
                        }
                    }
                } header: {
                    Text(request.agency?.name ?? "No agency")
                } footer: {
                    Text("Opening a form or portal also copies the full letter, for forms with a single text box or an upload.")
                }

                Section("Answers for the form") {
                    ForEach(packet?.fields ?? []) { field in
                        FilingFieldRow(field: field, copied: copiedFieldID == field.id) {
                            copy(field.value, id: field.id)
                        }
                    }
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Button("Copy All Answers") {
                    copy(packet?.plainText ?? "", id: "all")
                }
                .disabled(packet?.fields.isEmpty ?? true)
                if copiedFieldID == "all" {
                    Text("Copied").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 560, height: 640)
        .onAppear { buildPacket() }
    }

    private func buildPacket() {
        let letter = environment.generator.requestLetter(
            for: request, context: modelContext, settings: environment.settings
        ) ?? ""
        packet = FilingPacket(FilingPacket.Input(request: request, settings: environment.settings, letter: letter))
    }

    private func copy(_ text: String, id: String) {
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedFieldID = id
    }

    private func open(_ destination: FilingDestination) {
        switch destination.kind {
        case .foiaGovForm, .agencyPortal:
            if let letter = packet?.fields.first(where: { $0.id == "letter" })?.value {
                copy(letter, id: "letter")
            }
            if let url = destination.url {
                NSWorkspace.shared.open(url)
            }
        case .email:
            let law = environment.lawRegistry.law(id: request.lawID)
            let letter = packet?.fields.first(where: { $0.id == "letter" })?.value ?? request.requestText
            environment.email.compose(
                to: destination.email,
                subject: "\(law?.terminology.requestNoun ?? "Records Request"): \(request.displayTitle)",
                body: letter,
                client: environment.settings.preferredEmailClient
            )
        }
    }
}

private struct FilingFieldRow: View {
    let field: FilingField
    let copied: Bool
    let onCopy: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(field.label)
                    .font(.subheadline.weight(.semibold))
                Text(field.value)
                    .lineLimit(field.id == "letter" ? 3 : 6)
                    .textSelection(.enabled)
                if !field.help.isEmpty {
                    Text(field.help)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            Button {
                onCopy()
            } label: {
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            .controlSize(.small)
            .help("Copy \(field.label.lowercased())")
        }
    }
}

extension RequestGeneratorService {
    /// The request's letter from its law's request-letter template (the
    /// built-in one first); nil when the law has no letter template.
    func requestLetter(for request: RecordsRequest, context: ModelContext, settings: AppSettings) -> String? {
        let templates = (try? context.fetch(FetchDescriptor<RequestTemplate>())) ?? []
        guard let template = templates.first(where: { $0.kind == .requestLetter && $0.lawID == request.lawID && $0.isBuiltIn })
            ?? templates.first(where: { $0.kind == .requestLetter && $0.lawID == request.lawID })
        else { return nil }
        return generate(from: template, request: request, agency: request.agency, settings: settings).body
    }
}
