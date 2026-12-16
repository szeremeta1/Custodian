//
//  AttachmentSectionView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Attachments inside the request canvas: add via button or drag & drop,
//  preview with Quick Look (spacebar on the selected row, as in Finder),
//  monitor OCR state, and remove. Storage honors
//  the user's copy-vs-reference preference.
//

import QuickLook
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct AttachmentSectionView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest

    @State private var isFileImporterPresented = false
    @State private var quickLookURL: URL?
    /// The selected row: click to select, Tab to move, space to Quick Look.
    @FocusState private var focusedAttachment: PersistentIdentifier?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                DetailSectionHeader(title: "Attachments", systemImage: "paperclip")
                Button {
                    isFileImporterPresented = true
                } label: {
                    Label("Add Files", systemImage: "plus")
                }
                .controlSize(.small)
            }

            if request.attachmentList.isEmpty {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5]))
                    .foregroundStyle(.quaternary)
                    .frame(height: 64)
                    .overlay {
                        Label("Drop PDFs, images, emails, or any documents here", systemImage: "arrow.down.doc")
                            .font(.callout)
                            .foregroundStyle(.tertiary)
                    }
            } else {
                VStack(spacing: 0) {
                    ForEach(request.attachmentsByDate) { attachment in
                        AttachmentRowView(
                            attachment: attachment,
                            quickLookURL: $quickLookURL,
                            focusedAttachment: $focusedAttachment
                        )
                        Divider()
                    }
                }
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .fileImporter(
            isPresented: $isFileImporterPresented,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            guard case .success(let urls) = result else { return }
            let intake = environment.intake
            let context = modelContext
            Task {
                await intake.attachReplies(urls, to: request, context: context)
            }
        }
        // The preview pages through every attachment with the arrow keys.
        .quickLookPreview($quickLookURL, in: previewURLs)
    }

    private var previewURLs: [URL] {
        request.attachmentsByDate.compactMap { environment.ocr.fileURL(for: $0) }
    }
}

struct AttachmentRowView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let attachment: Attachment
    @Binding var quickLookURL: URL?
    var focusedAttachment: FocusState<PersistentIdentifier?>.Binding
    @State private var isConfirmingDelete = false

    private var isSelected: Bool { focusedAttachment.wrappedValue == attachment.persistentModelID }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: attachment.category.systemImage)
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(attachment.fileName)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(attachment.byteCountText)
                    Text("·")
                    Text(attachment.addedAt.custodianDateText)
                    if attachment.storageMode == .referenced {
                        Text("·")
                        Label("Referenced", systemImage: "link")
                            .labelStyle(.titleAndIcon)
                    }
                }
                .font(.caption)
                .foregroundStyle(.tertiary)
            }

            Spacer()

            RedactionFlagView(attachment: attachment)
            ocrStatus
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(.selection)
            }
        }
        .contentShape(Rectangle())
        .focusable()
        .focusEffectDisabled()
        .focused(focusedAttachment, equals: attachment.persistentModelID)
        .onTapGesture(count: 2) { preview() }
        .onTapGesture { focusedAttachment.wrappedValue = attachment.persistentModelID }
        .onKeyPress(.space) {
            preview()
            return .handled
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: "Quick Look") { preview() }
        .contextMenu {
            Button("Quick Look") { preview() }
            Button("Open") {
                if let url = environment.ocr.fileURL(for: attachment) {
                    NSWorkspace.shared.open(url)
                }
            }
            Button("Show in Finder") {
                if let url = environment.ocr.fileURL(for: attachment) {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            }
            if let original = environment.portfolios.originalURL(for: attachment) {
                Button("Show Original Portfolio in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([original])
                }
            }
            Button("Print with Page Stamps…") { printStamped() }
            Divider()
            AttachmentAuthenticityMenu(attachment: attachment)
            if attachment.ocrState == .failed || attachment.ocrState == .completed {
                Button("Re-run Text Recognition") {
                    environment.ocr.retry(attachment)
                }
            }
            RedactionCheckMenuItem(attachment: attachment)
            if let request = attachment.request {
                Button("Read for Updates…") {
                    let readings = [environment.intake.reading(of: attachment)].compactMap { $0 }
                    appState.replyReview = ReplyReview(request: request, readings: readings)
                }
                .disabled(attachment.ocrState != .completed)
            }
            Divider()
            Button("Remove Attachment…", role: .destructive) {
                isConfirmingDelete = true
            }
        }
        .confirmationDialog("Remove “\(attachment.fileName)”?", isPresented: $isConfirmingDelete) {
            Button("Remove Attachment", role: .destructive) {
                let workflow = environment.workflow
                let context = modelContext
                let target = attachment
                Task {
                    await workflow.removeAttachment(target, context: context)
                }
            }
        } message: {
            Text(attachment.storageMode == .referenced
                 ? "The attachment is removed from this request; the original file stays where it is on disk."
                 : environment.portfolios.originalURL(for: attachment) == nil
                    ? "The stored file is deleted with it and cannot be recovered."
                    : "The stored file and the original PDF portfolio kept with it are deleted and cannot be recovered.")
        }
    }

    @ViewBuilder
    private var ocrStatus: some View {
        switch attachment.ocrState {
        case .running:
            ProgressView()
                .controlSize(.small)
                .help("Recognizing text…")
        case .pending:
            Image(systemName: "clock")
                .foregroundStyle(.tertiary)
                .help("Waiting for text recognition")
        case .completed:
            Image(systemName: "text.magnifyingglass")
                .foregroundStyle(.secondary)
                .help("Text indexed for search")
        case .failed:
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(.orange)
                .help("Text recognition failed")
        case .unsupported:
            EmptyView()
        }
    }

    private func preview() {
        quickLookURL = environment.ocr.fileURL(for: attachment)
    }

    /// A copy of the document with the Printing page furniture and Bates-style page IDs on every page.
    private func printStamped() {
        guard let url = environment.ocr.fileURL(for: attachment) else {
            NSAlert(error: PrintSourceError.unreadable.alertError).runModal()
            return
        }
        switch environment.printing.stampedDocumentJob(title: attachment.fileName, url: url, request: attachment.request) {
        case .success(let job): environment.printing.present(job)
        case .failure(let error): NSAlert(error: error.alertError).runModal()
        }
    }
}
