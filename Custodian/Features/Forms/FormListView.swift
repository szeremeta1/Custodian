//
//  FormListView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The form library: official municipal OPRA request PDFs and similar
//  documents, stored once and reused across requests.
//

import QuickLook
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct FormListView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \FormTemplate.name) private var forms: [FormTemplate]
    @State private var searchText = ""
    @State private var isFileImporterPresented = false
    @State private var isConfirmingDelete = false
    @State private var formPendingDelete: FormTemplate?

    private var filtered: [FormTemplate] {
        guard !searchText.isEmpty else { return forms }
        return forms.filter {
            "\($0.name) \($0.municipality) \($0.county) \($0.summary)"
                .localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        @Bindable var appState = appState

        List(selection: $appState.selectedForm) {
            ForEach(filtered) { form in
                HStack(spacing: 10) {
                    Image(systemName: form.category.systemImage)
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(form.displayName)
                            .font(.body.weight(.medium))
                        let location = [form.municipality, form.county]
                            .filter { !$0.isEmpty }.joined(separator: ", ")
                        if !location.isEmpty {
                            Text(location)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 3)
                .tag(form)
                .contextMenu {
                    Button("Delete Form…", role: .destructive) {
                        formPendingDelete = form
                        isConfirmingDelete = true
                    }
                }
            }
        }
        .listStyle(.inset)
        .onDeleteCommand {
            // ⌫ asks the same question as the context menu's Delete.
            if let selected = appState.selectedForm {
                formPendingDelete = selected
                isConfirmingDelete = true
            }
        }
        .confirmationDialog(
            "Delete “\(formPendingDelete?.displayName ?? "")”?",
            isPresented: $isConfirmingDelete,
            presenting: formPendingDelete
        ) { form in
            Button("Delete Form", role: .destructive) {
                deleteForm(form)
                // The dialog title reads this on the next render — it must
                // not point at a deleted model.
                formPendingDelete = nil
            }
        } message: { _ in
            Text("The stored form file is also deleted. This cannot be undone.")
        }
        .searchable(text: $searchText, placement: .sidebar, prompt: "Filter forms")
        .navigationTitle("Forms")
        .overlay {
            if filtered.isEmpty {
                ContentUnavailableView(
                    "No Forms Yet",
                    systemImage: "doc.badge.gearshape",
                    description: Text("Add each municipality's official OPRA form once and reuse it forever.")
                )
            }
        }
        .toolbar {
            ToolbarItem {
                Button {
                    isFileImporterPresented = true
                } label: {
                    Label("Add Form", systemImage: "plus")
                }
            }
        }
        .fileImporter(
            isPresented: $isFileImporterPresented,
            allowedContentTypes: [.pdf, .item],
            allowsMultipleSelection: true
        ) { result in
            guard case .success(let urls) = result else { return }
            importForms(from: urls)
        }
    }

    private func importForms(from urls: [URL]) {
        let store = environment.attachmentStore
        let context = modelContext
        Task {
            for url in urls {
                do {
                    let stored = try await store.importFile(at: url, mode: .copied)
                    let form = FormTemplate(name: url.deletingPathExtension().lastPathComponent)
                    form.fileName = stored.fileName
                    form.relativePath = stored.relativePath
                    form.contentTypeIdentifier = stored.contentTypeIdentifier
                    form.byteCount = stored.byteCount
                    context.insert(form)
                } catch {
                    NSAlert(error: error).runModal()
                }
            }
            try? context.save()
        }
    }

    private func deleteForm(_ form: FormTemplate) {
        if appState.selectedForm == form {
            appState.selectedForm = nil
        }
        let path = form.relativePath
        modelContext.delete(form)
        try? modelContext.save()
        let store = environment.attachmentStore
        Task {
            await store.removeFile(atRelativePath: path)
        }
    }
}

// MARK: - Detail

struct FormDetailView: View {
    @Environment(AppEnvironment.self) private var environment
    @Bindable var form: FormTemplate
    @Query(sort: \Agency.name) private var agencies: [Agency]

    @State private var quickLookURL: URL?

    private var fileURL: URL? {
        form.relativePath.isEmpty
            ? nil
            : environment.attachmentStore.url(forRelativePath: form.relativePath)
    }

    var body: some View {
        Form {
            Section("Form") {
                TextField("Name", text: $form.name)
                TextField("Summary", text: $form.summary, axis: .vertical)
                    .lineLimit(2...4)
                TextField("Municipality", text: $form.municipality)
                TextField("County", text: $form.county)
                Picker("Agency", selection: $form.agency) {
                    Text("None").tag(Agency?.none)
                    ForEach(agencies) { agency in
                        Text(agency.displayName).tag(Agency?.some(agency))
                    }
                }
            }

            Section("File") {
                LabeledRow(label: "File name", value: form.fileName)
                LabeledRow(label: "Size", value: ByteCountFormatter.string(fromByteCount: form.byteCount, countStyle: .file))
                LabeledRow(label: "Added", value: form.addedAt.custodianDateText)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(form.displayName)
        .toolbar {
            ToolbarItemGroup {
                Button {
                    quickLookURL = fileURL
                } label: {
                    Label("Quick Look", systemImage: "eye")
                }
                .disabled(fileURL == nil)

                Button {
                    if let fileURL {
                        NSWorkspace.shared.open(fileURL)
                    }
                } label: {
                    Label("Open", systemImage: "arrow.up.forward.app")
                }
                .disabled(fileURL == nil)
            }
        }
        .quickLookPreview($quickLookURL)
    }
}
