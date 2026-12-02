//
//  DocumentLibraryView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The document library: a visual gallery of every document obtained
//  through records requests — real Quick Look thumbnails, workspace and
//  type filters, and one click back to the owning request. Emails are
//  deliberately excluded; they live in each request's Correspondence.
//

import QuickLook
import QuickLookThumbnailing
import SwiftData
import SwiftUI

// MARK: - Shared state & thumbnails

nonisolated enum DocumentSortOrder: String, CaseIterable, Identifiable, Sendable {
    case newest
    case oldest
    case name
    case largest

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .newest: "Newest First"
        case .oldest: "Oldest First"
        case .name: "Name"
        case .largest: "Largest First"
        }
    }
}

/// Which documents to show, by where they are in review.
nonisolated enum DocumentReviewFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case needsReview = "needs-review"
    case inbox
    case importedToday = "imported-today"
    /// PDFs whose redactions left the text in the file.
    case hiddenText = "hidden-text"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: "All Documents"
        case .needsReview: "Needs Review"
        case .inbox: "Inbox"
        case .importedToday: "Imported Today"
        case .hiddenText: "Hidden Text"
        }
    }

    var systemImage: String {
        switch self {
        case .all: "doc.on.doc"
        case .needsReview: "questionmark.circle"
        case .inbox: "tray"
        case .importedToday: "clock.arrow.circlepath"
        case .hiddenText: RedactionFlagView.systemImage
        }
    }

    /// `hasHiddenText` is the redaction check's answer for `attachment`
    /// (kept outside the library, so the caller supplies it).
    @MainActor
    func includes(_ attachment: Attachment, hasHiddenText: Bool, calendar: Calendar = .current) -> Bool {
        switch self {
        case .all: true
        case .needsReview: attachment.needsReview
        case .inbox: attachment.request == nil
        case .importedToday: attachment.importBatchID != nil && calendar.isDateInToday(attachment.addedAt)
        case .hiddenText: hasHiddenText
        }
    }
}

/// Filter/sort state shared by the filter column and the gallery, plus a
/// bounded in-memory thumbnail cache.
@MainActor
@Observable
final class DocumentLibraryModel {
    var workspace: Workspace?
    var category: AttachmentCategory?
    var reviewFilter: DocumentReviewFilter = .all
    /// What the document is (response letter, invoice, …), as imports classify it.
    var documentKind: DocumentKind?
    var sortOrder: DocumentSortOrder = .newest
    var searchText = ""

    @ObservationIgnored private let thumbnails: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 400
        return cache
    }()

    func cachedThumbnail(for key: String) -> NSImage? {
        thumbnails.object(forKey: key as NSString)
    }

    func thumbnail(for url: URL, key: String, side: CGFloat) async -> NSImage? {
        if let cached = cachedThumbnail(for: key) {
            return cached
        }
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: side, height: side),
            scale: 2,
            representationTypes: .thumbnail
        )
        guard let representation = try? await QLThumbnailGenerator.shared
            .generateBestRepresentation(for: request) else {
            return nil
        }
        let image = representation.nsImage
        thumbnails.setObject(image, forKey: key as NSString)
        return image
    }
}

extension Attachment {
    /// Shown in the document library: everything except mail filed as a
    /// request's correspondence. Unfiled mail waits in the Inbox here.
    var isLibraryDocument: Bool {
        request == nil || (category != .email && !fileName.lowercased().hasSuffix(".eml"))
    }
}

// MARK: - Filter column

struct DocumentFiltersColumnView: View {
    @Environment(AppState.self) private var appState
    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]
    @Query private var attachments: [Attachment]

    var body: some View {
        @Bindable var model = appState.documentLibrary

        Form {
            Section("Show") {
                Picker("Show", selection: $model.reviewFilter) {
                    ForEach(DocumentReviewFilter.allCases) { filter in
                        Label(filter.displayName, systemImage: filter.systemImage).tag(filter)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            Section("Scope") {
                Picker("Workspace", selection: $model.workspace) {
                    Text("All Workspaces").tag(Workspace?.none)
                    ForEach(workspaces.filter { !$0.isArchived }) { workspace in
                        Text(workspace.displayName).tag(Workspace?.some(workspace))
                    }
                }
            }

            Section("Kind") {
                Picker("Kind", selection: $model.category) {
                    Text("All Documents").tag(AttachmentCategory?.none)
                    ForEach(documentCategories) { category in
                        Label(category.displayName, systemImage: category.systemImage)
                            .tag(AttachmentCategory?.some(category))
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            Section("Document Type") {
                Picker("Document Type", selection: $model.documentKind) {
                    Text("Any Type").tag(DocumentKind?.none)
                    ForEach(DocumentKind.allCases) { kind in
                        Label(kind.displayName, systemImage: kind.systemImage).tag(DocumentKind?.some(kind))
                    }
                }
                .labelsHidden()
            }

            Section {
                LabeledContent("Documents", value: "\(documentCount)")
                LabeledContent("Total size", value: totalSizeText)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Documents")
    }

    /// Categories that can actually appear in the library (emails excluded).
    private var documentCategories: [AttachmentCategory] {
        AttachmentCategory.allCases.filter { $0 != .email }
    }

    private var libraryAttachments: [Attachment] {
        attachments.filter { $0.isLibraryDocument }
    }

    private var documentCount: Int {
        libraryAttachments.count
    }

    private var totalSizeText: String {
        ByteCountFormatter.string(
            fromByteCount: libraryAttachments.reduce(0) { $0 + $1.byteCount },
            countStyle: .file
        )
    }
}

// MARK: - Gallery

struct DocumentGridView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState

    @Query(sort: \Attachment.addedAt, order: .reverse) private var attachments: [Attachment]

    @Environment(\.modelContext) private var modelContext

    @State private var selectedID: PersistentIdentifier?
    @State private var quickLookURL: URL?
    /// Documents still in Acrobat's portfolio form, found in the background.
    @State private var portfolios: [Attachment] = []
    @State private var isUnpacking = false

    private var model: DocumentLibraryModel { appState.documentLibrary }

    private var documents: [Attachment] {
        var result = attachments.filter(\.isLibraryDocument)
        if let workspace = model.workspace {
            result = result.filter { $0.request?.workspace == workspace }
        }
        if let category = model.category {
            result = result.filter { $0.category == category }
        }
        if model.reviewFilter != .all {
            let redactions = environment.redactions
            result = result.filter { model.reviewFilter.includes($0, hasHiddenText: redactions.hasHiddenText($0)) }
        }
        if let kind = model.documentKind {
            result = result.filter { $0.documentKind == kind }
        }
        if !model.searchText.isEmpty {
            result = result.filter {
                $0.fileName.localizedCaseInsensitiveContains(model.searchText)
                    || ($0.request?.title.localizedCaseInsensitiveContains(model.searchText) ?? false)
            }
        }
        switch model.sortOrder {
        case .newest: result.sort { $0.addedAt > $1.addedAt }
        case .oldest: result.sort { $0.addedAt < $1.addedAt }
        case .name: result.sort { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
        case .largest: result.sort { $0.byteCount > $1.byteCount }
        }
        return result
    }

    var body: some View {
        @Bindable var model = appState.documentLibrary
        let documents = documents

        Group {
            if documents.isEmpty {
                ContentUnavailableView {
                    Label("No Documents", systemImage: "square.grid.2x2")
                } description: {
                    Text(model.searchText.isEmpty
                         ? (model.reviewFilter == .all
                            ? "Documents you attach to requests — records received, generated letters, scans — appear here. Drop a folder here to import it."
                            : "Nothing here right now.")
                         : "No documents match “\(model.searchText)”.")
                }
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 156, maximum: 200), spacing: 18)],
                        spacing: 18
                    ) {
                        ForEach(documents) { attachment in
                            DocumentCell(
                                attachment: attachment,
                                isSelected: selectedID == attachment.persistentModelID,
                                onSelect: { selectedID = attachment.persistentModelID },
                                onOpen: { quickLook(attachment) }
                            )
                        }
                    }
                    .padding(20)
                }
            }
        }
        // Fill the column so the portfolio banner's inset pins to its top.
        // ContentUnavailableView alone only takes its own height, and the
        // banner would float in the middle with it.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Documents")
        .navigationSubtitle("\(documents.count) document\(documents.count == 1 ? "" : "s")")
        .searchable(text: $model.searchText, placement: .toolbar, prompt: "Filter by name or request")
        .toolbar {
            ToolbarItem {
                Button {
                    appState.startImport()
                } label: {
                    Label("Import", systemImage: "square.and.arrow.down")
                }
                .help("Import documents, folders, zip archives and email")
            }
            ToolbarItem {
                Menu {
                    Picker("Sort", selection: $model.sortOrder) {
                        ForEach(DocumentSortOrder.allCases) { order in
                            Text(order.displayName).tag(order)
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down")
                }
                .help("Sort documents")
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !portfolios.isEmpty {
                PortfolioBanner(count: portfolios.count, isUnpacking: isUnpacking, unpack: unpackPortfolios)
            }
        }
        .task(id: attachments.count) {
            portfolios = await environment.portfolios.portfolios(context: modelContext)
        }
        .quickLookPreview($quickLookURL)
        .onKeyPress(.space) {
            if let selectedID, let selected = documents.first(where: { $0.persistentModelID == selectedID }) {
                quickLook(selected)
                return .handled
            }
            return .ignored
        }
    }

    private func quickLook(_ attachment: Attachment) {
        quickLookURL = environment.ocr.fileURL(for: attachment)
    }

    private func unpackPortfolios() {
        guard !isUnpacking else { return }
        isUnpacking = true
        Task {
            await environment.portfolios.unpack(portfolios, context: modelContext)
            portfolios = await environment.portfolios.portfolios(context: modelContext)
            isUnpacking = false
        }
    }
}

// MARK: - Portfolio banner

/// Offers to unpack Acrobat PDF portfolios already in the library: like
/// Mail's banner over a message, it sits above the documents until the
/// job is done. Internal, not private, so a test can check its height.
struct PortfolioBanner: View {
    let count: Int
    let isUnpacking: Bool
    let unpack: () -> Void

    @State private var isConfirming = false

    private var noun: String { count == 1 ? "1 document is an Acrobat PDF portfolio" : "\(count) documents are Acrobat PDF portfolios" }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "doc.on.doc")
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(noun)
                    .font(.callout.weight(.medium))
                Text("Outside Acrobat they show only a cover page. Custodian can turn each into a PDF of the documents inside and keep the original.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    // Wrap rather than truncate, but never past three lines:
                    // the banner sits outside the scroll view, so an
                    // unbounded height here becomes the window's minimum
                    // height and pushes the whole window up.
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if isUnpacking {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Unpacking portfolios")
            } else {
                Button("Unpack…") { isConfirming = true }
                    .fixedSize()
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityElement(children: .combine)
        .confirmationDialog(
            count == 1 ? "Unpack 1 PDF Portfolio?" : "Unpack \(count) PDF Portfolios?",
            isPresented: $isConfirming
        ) {
            Button("Unpack") { unpack() }
        } message: {
            Text("Each becomes a PDF of the documents inside, with a bookmark for each one. The original portfolio is kept in its folder, and files inside that aren't documents are added to the same request. This changes stored data: back up first if you haven't (Settings → Backup).")
        }
    }
}

// MARK: - Cell

private struct DocumentCell: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let attachment: Attachment
    let isSelected: Bool
    let onSelect: () -> Void
    let onOpen: () -> Void

    @State private var thumbnail: NSImage?
    @State private var isConfirmingDelete = false
    @State private var isChoosingRequest = false

    private var fileURL: URL? {
        environment.ocr.fileURL(for: attachment)
    }

    var body: some View {
        VStack(spacing: 8) {
            thumbnailView
                .frame(width: 140, height: 140)

            VStack(spacing: 2) {
                Text(attachment.fileName)
                    .font(.callout.weight(.medium))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)

                if let request = attachment.request {
                    Text(request.displayTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if attachment.needsReview {
                    Label(attachment.request == nil ? "In the Inbox" : "Needs review", systemImage: "questionmark.circle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .help(attachment.matchNote)
                }
                RedactionFlagView(attachment: attachment, title: "Hidden text under redactions")

                Text("\(attachment.byteCountText) · \(attachment.addedAt.custodianDateText)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
        )
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { onOpen() }
        .onTapGesture { onSelect() }
        .task(id: "\(attachment.persistentModelID.hashValue)-\(attachment.relativePath)-\(attachment.byteCount)") {
            await loadThumbnail()
        }
        .contextMenu {
            Button("Quick Look") { onOpen() }
            Button("Open") {
                if let fileURL { NSWorkspace.shared.open(fileURL) }
            }
            Button("Show in Finder") {
                if let fileURL { NSWorkspace.shared.activateFileViewerSelecting([fileURL]) }
            }
            if let original = environment.portfolios.originalURL(for: attachment) {
                Button("Show Original Portfolio in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([original])
                }
            }
            Divider()
            if let request = attachment.request {
                Button("Go to Request") {
                    appState.open(request)
                }
            }
            DocumentFilingMenu(attachment: attachment, isChoosingRequest: $isChoosingRequest)
            AttachmentAuthenticityMenu(attachment: attachment)
            if attachment.ocrState == .failed || attachment.ocrState == .completed {
                Button("Re-run Text Recognition") {
                    environment.ocr.retry(attachment)
                }
            }
            RedactionCheckMenuItem(attachment: attachment)
            Divider()
            Button("Remove from Custodian…", role: .destructive) {
                isConfirmingDelete = true
            }
        }
        .sheet(isPresented: $isChoosingRequest) {
            FileDocumentSheet(attachment: attachment)
        }
        .confirmationDialog("Remove “\(attachment.fileName)”?", isPresented: $isConfirmingDelete) {
            Button("Remove from Custodian", role: .destructive) {
                let workflow = environment.workflow
                let context = modelContext
                let target = attachment
                Task {
                    await workflow.removeAttachment(target, context: context)
                }
            }
        } message: {
            Text(attachment.storageMode == .referenced
                 ? "The document is removed from its request; the original file stays where it is on disk."
                 : environment.portfolios.originalURL(for: attachment) == nil
                    ? "The stored file is deleted with it and cannot be recovered."
                    : "The stored file and the original PDF portfolio kept with it are deleted and cannot be recovered.")
        }
    }

    @ViewBuilder
    private var thumbnailView: some View {
        if let thumbnail {
            Image(nsImage: thumbnail)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.background.secondary)
                .overlay {
                    Image(systemName: attachment.category.systemImage)
                        .font(.system(size: 34, weight: .light))
                        .foregroundStyle(.tertiary)
                }
        }
    }

    private func loadThumbnail() async {
        guard let fileURL else { return }
        let key = "\(attachment.persistentModelID.hashValue)-\(attachment.relativePath)-\(attachment.byteCount)"
        thumbnail = await appState.documentLibrary.thumbnail(for: fileURL, key: key, side: 280)
    }
}
