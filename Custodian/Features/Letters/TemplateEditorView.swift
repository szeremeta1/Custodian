//
//  TemplateEditorView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Edits a letter template: its name, summary, kind, agency and the
//  wording with its {{TOKEN}} placeholders.
//

import SwiftData
import SwiftUI

/// The template side of Letters: name, kind and wording.
struct TemplateEditorView: View {
    @Bindable var template: RequestTemplate

    var body: some View {
        VStack(spacing: 0) {
            Form {
                TextField("Name", text: $template.name)
                TextField("Summary", text: $template.summary)
                Picker("Kind", selection: $template.kind) {
                    ForEach(TemplateKind.allCases) { kind in
                        Label(kind.displayName, systemImage: kind.systemImage).tag(kind)
                    }
                }
                AgencyPicker(title: "Agency (optional)", selection: $template.agency, noneTitle: "Any Agency")
            }
            .formStyle(.grouped)
            .frame(maxHeight: 210)

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Body")
                        .font(.headline)
                    Spacer()
                    let tokens = TemplateRenderer.placeholders(in: template.bodyText)
                    if !tokens.isEmpty {
                        Text("Tokens: " + tokens.map { "{{\($0)}}" }.joined(separator: "  "))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .help("These placeholders are filled in when the letter is written.")
                    }
                }
                TextEditor(text: $template.bodyText)
                    .font(.system(.body, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
            }
            .padding()
        }
        .navigationTitle("Letters")
        .navigationSubtitle(template.displayName)
        .onChange(of: template.bodyText) {
            template.updatedAt = .now
        }
    }
}
