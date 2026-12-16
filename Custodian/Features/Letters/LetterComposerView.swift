//
//  LetterComposerView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The letter side of Letters: turns the selected template plus a request
//  (or a bare agency) into a finished document, with a live preview and
//  unresolved-token warnings, then copy, export as PDF, email, or file it
//  back onto the request.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Detail canvas: subject picker, live preview, and output actions.
struct LetterComposerView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var selectedAgency: Agency?
    @State private var commercialPurpose = ""
    @State private var expeditedJustification = ""
    @State private var feeWaiverJustification = ""
    @State private var didCopy = false

    /// AI-refined letter body; nil means the template output is shown.
    @State private var refinedBody: String?
    @State private var isRefining = false

    let template: RequestTemplate

    private var request: RecordsRequest? { appState.selectedRequestForGeneration }

    private var document: GeneratedDocument {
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
        let document = document

        VStack(spacing: 0) {
            // Subject controls
            HStack(spacing: 12) {
                RequestPicker(title: "Request", selection: requestBinding, noneTitle: "No Request", style: .bordered)
                    .frame(maxWidth: 320)

                AgencyPicker(
                    title: "Agency",
                    selection: $selectedAgency,
                    noneTitle: request?.agency != nil ? "From Request" : "None",
                    style: .bordered
                )
                .frame(maxWidth: 280)

                Spacer()
            }
            .padding(12)

            if template.bodyText.contains(TemplateToken.commercialPurpose.rawValue) {
                TextField("Commercial purpose", text: $commercialPurpose,
                          prompt: Text("Describe the commercial purpose for the certification"))
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }

            if template.bodyText.contains(TemplateToken.expeditedSection.rawValue),
               request?.expeditedRequested == true {
                TextField("Compelling need", text: $expeditedJustification,
                          prompt: Text("Why expedited processing is warranted (threat to life/safety, or urgency to inform the public)"))
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }

            if template.bodyText.contains(TemplateToken.feeWaiverJustification.rawValue) {
                TextField("Fee waiver justification", text: $feeWaiverJustification,
                          prompt: Text("How disclosure contributes significantly to public understanding of government operations"))
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }

            if !document.unresolvedTokens.isEmpty {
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
                Text(refinedBody ?? document.body)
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
        .navigationTitle("Letters")
        .navigationSubtitle(template.displayName)
        .focusedSceneValue(\.printCommand, document.body.isEmpty ? nil : PrintCommand(
            subject: "Letter",
            print: { printLetter() },
            saveAsPDF: { exportPDF() }
        ))
        .onChange(of: template) { resetComposerInputs() }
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
                    .disabled(isRefining || document.body.isEmpty)
                }

                Button {
                    copyToClipboard()
                } label: {
                    Label(didCopy ? "Copied" : "Copy", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                }
                .help("Copy the document text")

                Button {
                    printLetter()
                } label: {
                    Label("Print", systemImage: "printer")
                }
                .help("Print the letter with your letterhead, page numbers and the rest of Settings → Printing")
                .disabled(document.body.isEmpty)

                Button {
                    exportPDF()
                } label: {
                    Label("Export PDF", systemImage: "arrow.down.doc")
                }
                .help("Save as PDF, with the same letterhead and page furniture as a printout")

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
        refinedBody ?? document.body
    }

    private func refineWithAI() {
        guard let intelligence = environment.intelligence else { return }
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
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(effectiveBody, forType: .string)
        didCopy = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            didCopy = false
        }
    }

    private var printJob: PrintJob {
        let document = document
        return environment.printing.letterJob(
            title: document.title,
            body: effectiveBody,
            fileName: document.suggestedFileName,
            agency: environment.generator.recipientAgency(selected: selectedAgency, request: request, template: template)?.displayName ?? "",
            reference: request.map { [$0.registerID, $0.confirmationNumber].first { !$0.isEmpty } ?? "" } ?? ""
        )
    }

    private func printLetter() {
        environment.printing.present(printJob)
    }

    private func exportPDF() {
        environment.printing.saveAsPDF(printJob)
    }

    private func emailDocument() {
        let document = document
        let agency = environment.generator.recipientAgency(selected: selectedAgency, request: request, template: template)
        environment.email.compose(
            to: agency?.email ?? "",
            subject: document.title,
            body: effectiveBody,
            client: environment.settings.preferredEmailClient
        )
    }

    private func fileOnRequest() {
        let document = document
        guard let request else { return }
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
