//
//  ImportChooserView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The first step of an import: what are you bringing in? Also the hub
//  the Setup Assistant shows. Every card accepts a drop as well.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct ImportChooserView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var model: ImportFlowModel

    @State private var picker: ImportPicker?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Bring in what you have")
                        .font(.title2.weight(.semibold))
                    Text("Nothing is saved until you review it. Every import can be undone, and taken back later from Import History.")
                        .foregroundStyle(.secondary)
                }
                ImportSourceGrid { source in
                    switch source {
                    case .spreadsheet: picker = .spreadsheet
                    case .paste: model.step = .pasteTable
                    case .documents: picker = .documents
                    case .emails: picker = .emails
                    }
                } onDrop: { urls in
                    model.start(with: urls, context: modelContext)
                }
            }
            .padding(24)
        }
        .fileImporter(
            isPresented: Binding(get: { picker != nil }, set: { if !$0 { picker = nil } }),
            allowedContentTypes: picker?.types ?? [.item],
            allowsMultipleSelection: picker != .spreadsheet
        ) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            if picker == .spreadsheet, let url = urls.first {
                model.loadSpreadsheet(url, context: modelContext)
            } else {
                model.scanDocuments(urls, context: modelContext)
            }
        }
    }
}

private enum ImportPicker: Equatable {
    case spreadsheet, documents, emails

    var types: [UTType] {
        switch self {
        case .spreadsheet: ImportFlowModel.spreadsheetTypes
        case .documents: [.item, .folder]
        case .emails: [.emailMessage, UTType(filenameExtension: "emlx") ?? .data, .folder]
        }
    }
}

/// The kinds of import, as cards. Shared with the Setup Assistant.
enum ImportSource: CaseIterable, Identifiable {
    case spreadsheet, paste, documents, emails

    var id: Self { self }

    var title: String {
        switch self {
        case .spreadsheet: "A spreadsheet"
        case .paste: "Paste a table"
        case .documents: "Documents and folders"
        case .emails: "Emails"
        }
    }

    var detail: String {
        switch self {
        case .spreadsheet: "A tracker in CSV, Excel (.xlsx) or JSON. From Numbers, choose File → Export To → CSV."
        case .paste: "Copy rows from any spreadsheet, headers included, and paste them here."
        case .documents: "Files, folders and zip archives. Custodian files each one on the request it belongs to."
        case .emails: "Messages saved from Mail (.eml, .emlx). Replies join the request their thread began on."
        }
    }

    var systemImage: String {
        switch self {
        case .spreadsheet: "tablecells"
        case .paste: "doc.on.clipboard"
        case .documents: "folder"
        case .emails: "envelope"
        }
    }
}

struct ImportSourceGrid: View {
    let choose: (ImportSource) -> Void
    let onDrop: ([URL]) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 14)], spacing: 14) {
            ForEach(ImportSource.allCases) { source in
                ImportSourceCard(source: source) { choose(source) }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            onDrop(urls)
            return !urls.isEmpty
        }
    }
}

private struct ImportSourceCard: View {
    let source: ImportSource
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: source.systemImage)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.tint)
                    .font(.title)
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 4) {
                    Text(source.title).font(.headline)
                    Text(source.detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(source.detail)
    }
}

struct PasteTableView: View {
    @Bindable var model: ImportFlowModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Paste a table").font(.title2.weight(.semibold))
            Text("Include the header row. Rows copied from Numbers, Excel or Google Sheets paste as they are.")
                .foregroundStyle(.secondary)
            TextEditor(text: $model.pastedText)
                .font(.body.monospaced())
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("Table to import")
        }
        .padding(24)
    }
}
