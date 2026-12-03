//
//  AgencyFormsSection.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  An agency's blank forms (its official request PDF and the like), kept
//  on the agency's own page: add, preview, open, rename, move and delete.
//  Forms that have no agency yet are placed from `UnfiledFormsSheet`.
//

import QuickLook
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct AgencyFormsSection: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let agency: Agency

    @State private var isFileImporterPresented = false
    @State private var quickLookURL: URL?
    @State private var formBeingEdited: FormTemplate?

    var body: some View {
        Section("Official Forms") {
            ForEach(agency.formList) { form in
                FormRow(form: form, quickLookURL: $quickLookURL, formBeingEdited: $formBeingEdited)
            }
            Button("Add Form…", systemImage: "plus") {
                isFileImporterPresented = true
            }
            .buttonStyle(.link)
            .help("Keep this agency's official request form here")
            .fileImporter(
                isPresented: $isFileImporterPresented,
                allowedContentTypes: [.pdf, .item],
                allowsMultipleSelection: true
            ) { result in
                guard case .success(let urls) = result else { return }
                FormFiles.importForms(from: urls, for: agency, environment: environment, context: modelContext)
            }
            .quickLookPreview($quickLookURL)
            .sheet(item: $formBeingEdited) { form in
                FormDetailsSheet(form: form)
            }
        }
    }
}

// MARK: - Row

/// One form: its name and file, with Quick Look beside it and the rest in
/// the context menu.
struct FormRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let form: FormTemplate
    @Binding var quickLookURL: URL?
    @Binding var formBeingEdited: FormTemplate?

    @State private var isConfirmingDelete = false

    private var fileURL: URL? {
        form.relativePath.isEmpty
            ? nil
            : environment.attachmentStore.url(forRelativePath: form.relativePath)
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: form.category.systemImage)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(form.displayName)
                    .lineLimit(1)
                Text(form.fileSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Button("Quick Look", systemImage: "eye") {
                quickLookURL = fileURL
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .disabled(fileURL == nil)
            .help("Quick Look")
            Menu {
                actions
            } label: {
                Label("Form Actions", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .contentShape(Rectangle())
        .contextMenu { actions }
        .confirmationDialog(
            "Delete “\(form.displayName)”?",
            isPresented: $isConfirmingDelete
        ) {
            Button("Delete Form", role: .destructive) {
                FormFiles.delete(form, environment: environment, context: modelContext)
            }
        } message: {
            Text("The stored form file is also deleted. This cannot be undone.")
        }
    }

    @ViewBuilder
    private var actions: some View {
        Button("Open Form") {
            if let fileURL {
                NSWorkspace.shared.open(fileURL)
            }
        }
        .disabled(fileURL == nil)
        Button("Form Details…") {
            formBeingEdited = form
        }
        Divider()
        Button("Delete Form…", role: .destructive) {
            isConfirmingDelete = true
        }
    }
}

// MARK: - Details

/// Renames a form, describes it, or moves it to another agency.
struct FormDetailsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Bindable var form: FormTemplate

    var body: some View {
        NavigationStack {
            Form {
                Section("Form") {
                    TextField("Name", text: $form.name)
                    TextField("Summary", text: $form.summary, axis: .vertical)
                        .lineLimit(2...4)
                    AgencyPicker(title: "Agency", selection: $form.agency)
                }
                Section("File") {
                    LabeledRow(label: "File name", value: form.fileName)
                    LabeledRow(
                        label: "Size",
                        value: ByteCountFormatter.string(fromByteCount: form.byteCount, countStyle: .file)
                    )
                    LabeledRow(label: "Added", value: form.addedAt.custodianDateText)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(form.displayName)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        form.updatedAt = .now
                        try? modelContext.save()
                        dismiss()
                    }
                }
            }
        }
        .frame(minWidth: 440, minHeight: 360)
    }
}

// MARK: - Forms with no agency

/// Forms added before forms lived on agencies, where no single agency
/// could be told from the municipality. Each gets an agency here.
struct UnfiledFormsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(filter: #Predicate<FormTemplate> { $0.agency == nil }, sort: \FormTemplate.name)
    private var forms: [FormTemplate]

    @State private var quickLookURL: URL?
    @State private var formBeingEdited: FormTemplate?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(forms) { form in
                        VStack(alignment: .leading, spacing: 6) {
                            FormRow(form: form, quickLookURL: $quickLookURL, formBeingEdited: $formBeingEdited)
                            UnfiledFormAgencyPicker(form: form)
                        }
                    }
                } footer: {
                    Text("A form moves to its agency's page as soon as you choose one.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Forms Without an Agency")
            .overlay {
                if forms.isEmpty {
                    ContentUnavailableView(
                        "Every Form Has an Agency",
                        systemImage: "checkmark.circle",
                        description: Text("Forms are kept on each agency's page.")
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
            .quickLookPreview($quickLookURL)
            .sheet(item: $formBeingEdited) { form in
                FormDetailsSheet(form: form)
            }
        }
        .frame(minWidth: 520, minHeight: 420)
    }
}

private struct UnfiledFormAgencyPicker: View {
    @Bindable var form: FormTemplate

    var body: some View {
        AgencyPicker(title: "Agency", selection: $form.agency, noneTitle: "No Agency Yet")
    }
}

// MARK: - Files

/// Storing and removing a form's file alongside its record.
@MainActor
enum FormFiles {
    static func importForms(
        from urls: [URL],
        for agency: Agency?,
        environment: AppEnvironment,
        context: ModelContext
    ) {
        let store = environment.attachmentStore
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
                    form.agency = agency
                } catch {
                    NSAlert(error: error).runModal()
                }
            }
            try? context.save()
        }
    }

    static func delete(_ form: FormTemplate, environment: AppEnvironment, context: ModelContext) {
        let path = AgencyForms.remove(form, context: context)
        let store = environment.attachmentStore
        Task {
            await store.removeFile(atRelativePath: path)
        }
    }
}
