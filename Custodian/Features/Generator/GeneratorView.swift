//
//  GeneratorView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Turns a template plus a request (or a bare agency) into a finished
//  document: live preview, unresolved-token warnings, then copy, export
//  as PDF or text, email, or file it back onto the request.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Content column for the Generator section: pick the template to compose.
struct GeneratorTemplatePickerView: View {
    @Environment(AppState.self) private var appState
    @Query(sort: \RequestTemplate.name) private var templates: [RequestTemplate]

    var body: some View {
        @Bindable var appState = appState

        List(selection: $appState.selectedTemplate) {
            ForEach(TemplateKind.allCases) { kind in
                let items = templates.filter { $0.kind == kind }
                if !items.isEmpty {
                    Section(kind.displayName) {
                        ForEach(items) { template in
                            Label(template.displayName, systemImage: kind.systemImage)
                                .tag(template)
                        }
                    }
                }
            }
        }
        .listStyle(.inset)
        .navigationTitle("Generator")
        .onAppear {
            // Prefer a letter matching the subject request's law, so
            // "Generate" on a FOIA request lands on the FOIA template.
            // A selection carried over from another subject (a template
            // for a different law) is replaced the same way; a selection
            // that already fits the subject's law is kept — the appeal
            // hand-off pre-selects the complaint template, for example.
            let subjectLawID = appState.selectedRequestForGeneration?.lawID
            if let selected = appState.selectedTemplate,
               subjectLawID == nil || selected.lawID == subjectLawID {
                return
            }
            appState.selectedTemplate =
                templates.first { $0.kind == .requestLetter && $0.lawID == subjectLawID }
                ?? appState.selectedTemplate
                ?? templates.first { $0.kind == .requestLetter }
        }
    }
}

/// Detail canvas: subject picker, live preview, and output actions.
struct GeneratorView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \RecordsRequest.updatedAt, order: .reverse) private var requests: [RecordsRequest]
    @Query(sort: \Agency.name) private var agencies: [Agency]

    @State private var selectedAgency: Agency?
    @State private var commercialPurpose = ""
    @State private var expeditedJustification = ""
    @State private var feeWaiverJustification = ""
    @State private var didCopy = false

    /// AI-refined letter body; nil means the template output is shown.
    @State private var refinedBody: String?
    @State private var isRefining = false

    private var template: RequestTemplate? { appState.selectedTemplate }
    private var request: RecordsRequest? { appState.selectedRequestForGeneration }

    private var document: GeneratedDocument? {
        guard let template else { return nil }
        var overrides: [String: String] = [:]
        if !commercialPurpose.isEmpty {
            overrides[TemplateToken.commercialPurpose.rawValue] = commercialPurpose
        }
        if !expeditedJustification.isEmpty {
            overrides[TemplateToken.expeditedJustification.rawValue] = expeditedJustification
        }
        if !feeWaiverJustification.isEmpty {
            overrides[TemplateToken.feeWaiverJustification.rawValue] = feeWaiverJustification
        }
        return environment.generator.generate(
            from: template,
            request: request,
            agency: environment.generator.recipientAgency(selected: selectedAgency, request: request, template: template),
            settings: environment.settings,
            overrides: overrides
        )
    }

    var body: some View {
        if template == nil {
            ContentUnavailableView(
                "Choose a Template",
                systemImage: "wand.and.stars",
                description: Text("Select a template in the list to compose a document.")
            )
        } else {
            generatorBody
        }
    }

    @ViewBuilder
    private var generatorBody: some View {
        let document = document

        VStack(spacing: 0) {
            // Subject controls
            HStack(spacing: 12) {
                Picker("Request", selection: requestBinding) {
                    Text("No Request").tag(RecordsRequest?.none)
                    ForEach(pickerRequests) { request in
                        Text(request.displayTitle).tag(RecordsRequest?.some(request))
                    }
                }
                .frame(maxWidth: 320)

                Picker("Agency", selection: $selectedAgency) {
                    Text(request?.agency != nil ? "From Request" : "None").tag(Agency?.none)
                    ForEach(agencies) { agency in
                        Text(agency.displayName).tag(Agency?.some(agency))
                    }
                }
                .frame(maxWidth: 280)

                Spacer()
            }
            .padding(12)

            if template?.bodyText.contains(TemplateToken.commercialPurpose.rawValue) == true {
                TextField("Commercial purpose", text: $commercialPurpose,
                          prompt: Text("Describe the commercial purpose for the certification"))
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }

            if template?.bodyText.contains(TemplateToken.expeditedSection.rawValue) == true,
               request?.expeditedRequested == true {
                TextField("Compelling need", text: $expeditedJustification,
                          prompt: Text("Why expedited processing is warranted (threat to life/safety, or urgency to inform the public)"))
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }

            if template?.bodyText.contains(TemplateToken.feeWaiverJustification.rawValue) == true {
                TextField("Fee waiver justification", text: $feeWaiverJustification,
                          prompt: Text("How disclosure contributes significantly to public understanding of government operations"))
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }

            if let document, !document.unresolvedTokens.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                    Text("Missing: \(document.unresolvedTokens.map { $0.replacingOccurrences(of: "_", with: " ").lowercased() }.joined(separator: ", ")). Fill these in Settings or on the request.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.orange.opacity(0.08))
            }

            if refinedBody != nil {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(.tint)
                    Text("Refined with Apple Intelligence — review before sending.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Revert to Template") {
                        refinedBody = nil
                    }
                    .controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.blue.opacity(0.08))
            }

            Divider()

            // Preview
            ScrollView {
                Text(refinedBody ?? document?.body ?? "")
                    .font(.system(.body, design: .serif))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: 620, alignment: .leading)
                    .padding(48)
                    .background(.background, in: RoundedRectangle(cornerRadius: 4))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .overlay {
                        if isRefining {
                            ProgressView("Refining…")
                                .padding(24)
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
            }
            .background(.background.secondary)
        }
        .navigationTitle("Generator")
        .navigationSubtitle(template?.displayName ?? "")
        .onChange(of: appState.selectedTemplate) { resetComposerInputs() }
        .onChange(of: appState.selectedRequestForGeneration) { resetComposerInputs() }
        .toolbar {
            ToolbarItemGroup {
                if environment.intelligence != nil {
                    Button {
                        refineWithAI()
                    } label: {
                        Label("Refine", systemImage: "sparkles")
                    }
                    .help("Tighten the letter's wording on this Mac; substance is preserved")
                    .disabled(isRefining || (document?.body ?? "").isEmpty)
                }

                Button {
                    copyToClipboard()
                } label: {
                    Label(didCopy ? "Copied" : "Copy", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                }
                .help("Copy the document text")

                Button {
                    exportPDF()
                } label: {
                    Label("Export PDF", systemImage: "arrow.down.doc")
                }
                .help("Save as PDF")

                Button {
                    emailDocument()
                } label: {
                    Label("Email", systemImage: "envelope")
                }
                .help("Compose an email with this document")

                if request != nil {
                    Button {
                        fileOnRequest()
                    } label: {
                        Label("File on Request", systemImage: "tray.and.arrow.down")
                    }
                    .help("Save the generated document to the request's attachments")
                }
            }
        }
    }

    /// Recent requests that aren't archived, always including the current
    /// subject so the picker never shows an empty selection for an older
    /// or archived request.
    private var pickerRequests: [RecordsRequest] {
        var result = Array(requests.unarchived.prefix(40))
        if let request, !result.contains(where: { $0 === request }) {
            result.insert(request, at: 0)
        }
        return result
    }

    private var requestBinding: Binding<RecordsRequest?> {
        Binding(
            get: { appState.selectedRequestForGeneration },
            set: { appState.selectedRequestForGeneration = $0 }
        )
    }

    /// A new subject or template invalidates everything typed for the old
    /// one: the AI-refined body and the per-letter justifications.
    private func resetComposerInputs() {
        refinedBody = nil
        commercialPurpose = ""
        expeditedJustification = ""
        feeWaiverJustification = ""
    }

    // MARK: Output actions

    /// The body every output action uses — AI-refined when present.
    private var effectiveBody: String {
        refinedBody ?? document?.body ?? ""
    }

    private func refineWithAI() {
        guard let intelligence = environment.intelligence, let document else { return }
        isRefining = true
        let body = document.body
        Task {
            defer { isRefining = false }
            if let refined = try? await intelligence.refineLetter(body), !refined.isEmpty {
                refinedBody = refined
            }
        }
    }

    private func copyToClipboard() {
        guard document != nil else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(effectiveBody, forType: .string)
        didCopy = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            didCopy = false
        }
    }

    private func exportPDF() {
        guard let document,
              let data = PDFRenderer.renderLetter(title: document.title, body: effectiveBody) else { return }
        ExportService.save(
            data: data,
            suggestedName: document.suggestedFileName + ".pdf",
            contentType: .pdf
        )
    }

    private func emailDocument() {
        guard let document, let template else { return }
        let agency = environment.generator.recipientAgency(selected: selectedAgency, request: request, template: template)
        environment.email.compose(
            to: agency?.email ?? "",
            subject: document.title,
            body: effectiveBody,
            client: environment.settings.preferredEmailClient
        )
    }

    private func fileOnRequest() {
        guard let document, let request else { return }
        guard let data = PDFRenderer.renderLetter(title: document.title, body: effectiveBody) else { return }
        let store = environment.attachmentStore
        let workflow = environment.workflow
        let ocr = environment.ocr
        let context = modelContext
        Task {
            var stored: StoredFile?
            var inserted: [any PersistentModel] = []
            do {
                let file = try await store.store(
                    data: data,
                    fileName: document.suggestedFileName + ".pdf",
                    contentType: .pdf
                )
                stored = file
                let attachment = workflow.makeAttachment(from: file)
                attachment.request = request
                context.insert(attachment)
                inserted.append(attachment)

                let event = TimelineEvent(kind: .generated, detail: document.templateName)
                event.request = request
                context.insert(event)
                inserted.append(event)
                // The PDF is already on disk — a swallowed save failure
                // would leave an orphaned file and a phantom attachment,
                // so surface it and skip OCR.
                try context.saveForUndo()
                ocr.enqueue(attachment)
            } catch {
                // Take back only the rows this action added and remove the
                // orphaned PDF so a retry starts clean. A context-wide
                // rollback would also throw away every other unsaved edit
                // in the window.
                for model in inserted {
                    context.delete(model)
                }
                if let stored, !stored.relativePath.isEmpty {
                    await store.removeFile(atRelativePath: stored.relativePath)
                }
                NSAlert(error: error).runModal()
            }
        }
    }
}
