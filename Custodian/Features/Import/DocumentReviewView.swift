//
//  DocumentReviewView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The dry run of a document import: where each file will go and why,
//  what Custodian thinks it is, and updates it could make to its request.
//  Nothing is filed, and no suggestion applied, until the user says so.
//

import SwiftData
import SwiftUI

struct DocumentReviewView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var model: ImportFlowModel
    @Query(sort: \RecordsRequest.title) private var requests: [RecordsRequest]

    var body: some View {
        let progress = model.documents
        let plan = progress.plan
        let items = plan?.items ?? []
        let titles = Dictionary(requests.map { ($0.uid, $0.displayTitle) }) { a, _ in a }
        List {
            Section {
                DocumentCountsSummary(counts: plan?.counts(decisions: progress.decisions) ?? DocumentImportCounts())
                DocumentOptionsRow(model: model)
            }
            group("Needs your review", items) { plan?.needsReview($0, decisions: progress.decisions) == true && placement($0) != .inbox }
            group("Going to the Inbox", items) { placement($0) == .inbox }
            group("Filed on their requests", items) { item in
                if case .request = placement(item) { plan?.needsReview(item, decisions: progress.decisions) == false } else { false }
            }
            group("Already in Custodian", items) { $0.duplicateOf != nil }
            group("Couldn’t be read", items) { $0.problem != nil }
            group("Skipped", items) { $0.isImportable && placement($0) == .skip }
        }
        .environment(\.requestTitles, titles)
    }

    private func placement(_ item: DocumentImportItem) -> DocumentPlacement {
        model.documents.plan?.placement(of: item, decisions: model.documents.decisions) ?? .skip
    }

    @ViewBuilder
    private func group(_ title: String, _ items: [DocumentImportItem], where include: (DocumentImportItem) -> Bool) -> some View {
        let matching = items.filter(include)
        if !matching.isEmpty {
            Section("\(title) (\(matching.count.formatted()))") {
                ForEach(matching) { item in
                    DocumentReviewRow(item: item, progress: model.documents, requests: requests)
                }
            }
        }
    }
}

private struct RequestTitlesKey: EnvironmentKey {
    static let defaultValue: [UUID: String] = [:]
}

extension EnvironmentValues {
    var requestTitles: [UUID: String] {
        get { self[RequestTitlesKey.self] }
        set { self[RequestTitlesKey.self] = newValue }
    }
}

struct DocumentCountsSummary: View {
    let counts: DocumentImportCounts

    var body: some View {
        HStack(spacing: 24) {
            count(counts.filed, "Will file", "checkmark.circle")
            count(counts.needsReview, "Needs review", "questionmark.circle")
            count(counts.inbox, "To the Inbox", "tray")
            count(counts.duplicates, "Already here", "doc.on.doc")
        }
        .padding(.vertical, 4)
    }

    private func count(_ value: Int, _ label: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(value.formatted(), systemImage: symbol)
                .font(.title2.weight(.semibold))
                .symbolRenderingMode(.hierarchical)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct DocumentOptionsRow: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var model: ImportFlowModel

    var body: some View {
        HStack {
            Toggle("Read scanned pages and photos", isOn: Binding(
                get: { model.documents.options.readScans },
                set: { model.documents.options.readScans = $0; model.rescan(context: modelContext) }
            ))
            .help("Recognizes the text of scans to find confirmation numbers. Slower; runs on this Mac.")
            Spacer()
            Picker("Files", selection: $model.documents.options.storageMode) {
                Text("Copy into Custodian").tag(AttachmentStorageMode.copied)
                Text("Link where they are").tag(AttachmentStorageMode.referenced)
            }
            .fixedSize()
            .help("Files from zip archives and emails are always copied.")
        }
    }
}

private struct DocumentReviewRow: View {
    @Environment(\.requestTitles) private var titles
    let item: DocumentImportItem
    @Bindable var progress: DocumentImportProgress
    let requests: [RecordsRequest]

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: item.isEmail ? "envelope" : item.kind.systemImage)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.secondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.displayName).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                ForEach(Array(item.suggestions.enumerated()), id: \.offset) { _, suggestion in
                    Toggle(suggestion.description, isOn: accepted(suggestion))
                        .toggleStyle(.checkbox)
                        .font(.caption)
                }
            }
            Spacer()
            if item.isImportable { placementMenu }
        }
        .padding(.vertical, 2)
    }

    private var detail: String {
        if let duplicate = item.duplicateOf { return "Already in Custodian, \(duplicate)." }
        if let problem = item.problem { return problem }
        let path = item.folders.joined(separator: " › ")
        return [item.kind.displayName, path, item.match.reason].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var placement: DocumentPlacement {
        progress.plan?.placement(of: item, decisions: progress.decisions) ?? .skip
    }

    private var placementTitle: String {
        switch placement {
        case .request(let uid): titles[uid] ?? "Request"
        case .inbox: "Inbox"
        case .skip: "Don’t Import"
        }
    }

    private var placementMenu: some View {
        Menu {
            Button("Inbox") { progress.decisions.placements[item.id] = .inbox }
            Button("Don’t Import") { progress.decisions.placements[item.id] = .skip }
            Divider()
            ForEach(requests.filter { !$0.isArchived }) { request in
                Button(request.displayTitle) { progress.decisions.placements[item.id] = .request(request.uid) }
            }
        } label: {
            // Long titles are cut short rather than pushing past the sheet.
            Text(placementTitle).lineLimit(1).truncationMode(.tail)
        }
        .frame(maxWidth: 220, alignment: .trailing)
        .help(placementTitle)
        .accessibilityLabel("File on")
        .accessibilityValue(placementTitle)
    }

    private func accepted(_ suggestion: DocumentSuggestion) -> Binding<Bool> {
        Binding(
            get: { progress.decisions.acceptedSuggestions[item.id]?.contains(suggestion) == true },
            set: { isOn in
                var list = progress.decisions.acceptedSuggestions[item.id] ?? []
                list.removeAll { $0 == suggestion }
                if isOn { list.append(suggestion) }
                progress.decisions.acceptedSuggestions[item.id] = list
            }
        )
    }
}
