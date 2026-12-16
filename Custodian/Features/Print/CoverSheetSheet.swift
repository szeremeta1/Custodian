//
//  CoverSheetSheet.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A fax or certified-mail cover sheet for a request: who it goes to, who
//  it's from (the Printing sender block), how many pages follow, and an
//  optional tracking number and message. Prints, or saves as a PDF.
//

import SwiftUI

struct CoverSheetSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    let request: RecordsRequest

    @State private var options = CoverSheetOptions()

    var body: some View {
        let facts = environment.printing.coverSheetFacts(for: request)
        VStack(spacing: 0) {
            Form {
                Section {
                    Picker("Sent by", selection: $options.style) {
                        ForEach(CoverSheetStyle.allCases) { Text($0.displayName).tag($0) }
                    }
                    Stepper("Pages after the cover: \(options.pagesFollowing)", value: $options.pagesFollowing, in: 1...999)
                    TextField(options.style == .certifiedMail ? "Certified mail number" : "Tracking number", text: $options.trackingNumber)
                    Toggle("Mark urgent", isOn: $options.urgent)
                    TextField("Message", text: $options.message, axis: .vertical)
                        .lineLimit(3...6)
                } header: {
                    Text("Cover sheet for “\(request.displayTitle)”")
                } footer: {
                    Text(footer(facts))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)

            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save as PDF…") {
                    if environment.printing.saveAsPDF(environment.printing.coverSheetJob(facts: facts, options: options)) { dismiss() }
                }
                Button("Print…") {
                    dismiss()
                    environment.printing.present(environment.printing.coverSheetJob(facts: facts, options: options))
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 460)
    }

    private func footer(_ facts: CoverSheetFacts) -> String {
        var parts: [String] = []
        if options.style == .fax, facts.agencyFax.isEmpty { parts.append("This agency has no fax number on file; add one on its page.") }
        if options.style != .fax, facts.agencyAddress.isEmpty { parts.append("This agency has no mailing address on file.") }
        parts.append("Your name and address come from Settings → Printing.")
        return parts.joined(separator: " ")
    }
}
