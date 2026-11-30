//
//  ExportView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Export requests to CSV, Excel-friendly CSV, JSON, or Markdown, scoped
//  to a workspace or the whole library.
//

import SwiftData
import SwiftUI

struct ExportView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \RecordsRequest.createdAt, order: .reverse) private var allRequests: [RecordsRequest]
    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]

    @State private var scopeWorkspace: Workspace?
    @State private var format: ExportFormat = .csv
    @State private var openOnlyFilter = false
    /// On by default: an export is a copy of the library, and an archived
    /// request is still part of it.
    @State private var includeArchived = true
    @State private var errorMessage: String?

    private var requests: [RecordsRequest] {
        var result = allRequests
        if let scopeWorkspace {
            result = result.filter { $0.workspace == scopeWorkspace }
        }
        if openOnlyFilter {
            result = result.filter { environment.statusCatalog.isOpen($0.statusKey) }
        }
        if !includeArchived {
            result = result.unarchived
        }
        return result
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("Export Requests")
                .font(.headline)
                .padding(.top, 18)

            Form {
                Picker("Scope", selection: $scopeWorkspace) {
                    Text("All Workspaces").tag(Workspace?.none)
                    ForEach(workspaces) { workspace in
                        Text(workspace.displayName).tag(Workspace?.some(workspace))
                    }
                }
                Toggle("Open requests only", isOn: $openOnlyFilter)
                Toggle("Include archived requests", isOn: $includeArchived)
                Picker("Format", selection: $format) {
                    ForEach(ExportFormat.allCases) { format in
                        Text(format.displayName).tag(format)
                    }
                }
                LabeledContent("Requests", value: "\(requests.count)")
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Export…") { runExport() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(requests.isEmpty)
            }
            .padding()
        }
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .alert("Export Failed", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func runExport() {
        let data: Data
        do {
            data = try ExportService.data(
                for: format,
                requests: requests,
                statusCatalog: environment.statusCatalog
            )
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        let scopeName = scopeWorkspace?.displayName.replacingOccurrences(of: " ", with: "-") ?? "All"
        if ExportService.save(
            data: data,
            suggestedName: "Custodian-\(scopeName).\(format.fileExtension)",
            contentType: format.contentType
        ) != nil {
            dismiss()
        }
    }
}
