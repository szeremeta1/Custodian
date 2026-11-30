//
//  SetupLibrarySteps.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Setup Assistant's library steps: workspaces, bringing in what the
//  user already has, and the summary at the end.
//

import SwiftData
import SwiftUI

/// The workspaces the assistant offers, and renames of ones that exist.
struct WorkspaceSuggestions {
    struct Suggestion: Identifiable {
        var id: String { symbol }
        var name: String
        var symbol: String
        var isOn: Bool
    }

    var suggestions: [Suggestion] = [
        Suggestion(name: "Personal", symbol: "person", isOn: false),
        Suggestion(name: "Work", symbol: "briefcase", isOn: false),
        Suggestion(name: "Research", symbol: "magnifyingglass", isOn: false),
    ]
    var existing: [(workspace: Workspace, name: String)] = []

    mutating func load(context: ModelContext) {
        let workspaces = (try? context.fetch(FetchDescriptor<Workspace>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        existing = workspaces.filter { !$0.isArchived }.map { ($0, $0.name) }
        let names = Set(workspaces.map { $0.name.lowercased() })
        suggestions.removeAll { names.contains($0.name.lowercased()) }
    }

    /// Renames what was renamed and creates what was switched on, once.
    mutating func apply(lawID: String, context: ModelContext) {
        for entry in existing where entry.workspace.name != entry.name && !entry.name.isEmpty {
            entry.workspace.name = entry.name
            entry.workspace.updatedAt = .now
        }
        let next = (existing.map(\.workspace.sortOrder).max() ?? 0) + 1
        for (offset, suggestion) in suggestions.enumerated() where suggestion.isOn && !suggestion.name.isEmpty {
            let workspace = Workspace(name: suggestion.name, iconSystemName: suggestion.symbol, sortOrder: next + offset)
            workspace.defaultLawID = lawID
            context.insert(workspace)
        }
        try? context.save()
        load(context: context)
    }
}

struct SetupWorkspacesStep: View {
    @Binding var suggestions: WorkspaceSuggestions

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SetupHeading(
                symbol: "square.stack.3d.up",
                title: "Workspaces",
                detail: "Workspaces keep separate kinds of requests apart, each with its own sidebar entry."
            )
            Form {
                if !suggestions.existing.isEmpty {
                    Section("You have") {
                        ForEach($suggestions.existing, id: \.workspace.persistentModelID) { $entry in
                            TextField("Name", text: $entry.name)
                                .accessibilityLabel("Workspace name")
                        }
                    }
                }
                if !suggestions.suggestions.isEmpty {
                    Section("Add") {
                        ForEach($suggestions.suggestions) { $suggestion in
                            HStack {
                                Toggle(isOn: $suggestion.isOn) {
                                    Label(suggestion.name, systemImage: suggestion.symbol)
                                }
                                .toggleStyle(.checkbox)
                                if suggestion.isOn {
                                    TextField("Name", text: $suggestion.name)
                                        .labelsHidden()
                                }
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            SetupSettingsNote(text: "Rename, recolor or add workspaces later from the sidebar.")
        }
    }
}

struct SetupBringInStep: View {
    @Environment(AppState.self) private var appState
    @Query private var requests: [RecordsRequest]
    @Query private var attachments: [Attachment]

    @State private var isImporting = false
    @State private var startURLs: [URL] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SetupHeading(
                symbol: "tray.and.arrow.down",
                title: "Bring In What You Have",
                detail: "Requests you already track, and the letters and records that came back. Or skip this and start fresh."
            )
            ImportSourceGrid { _ in
                open([])
            } onDrop: { urls in
                open(urls)
            }
            Label("So far: \(requests.count.formatted()) \(requests.count == 1 ? "request" : "requests"), \(attachments.count.formatted()) \(attachments.count == 1 ? "document" : "documents").",
                  systemImage: "number")
                .foregroundStyle(.secondary)
            SetupSettingsNote(text: "Import any time with File → Import… (⇧⌘I) or by dropping files on the window.")
        }
        .sheet(isPresented: $isImporting) {
            ImportSheet(initialURLs: startURLs)
        }
    }

    private func open(_ urls: [URL]) {
        startURLs = urls
        isImporting = true
    }
}

struct SetupDoneStep: View {
    @Query private var requests: [RecordsRequest]
    @Query private var attachments: [Attachment]
    @Query private var workspaces: [Workspace]
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        let needsReview = attachments.count(where: \.needsReview)
        let overdue = requests.count {
            !$0.isArchived && environment.deadlineEngine.assessment(for: $0, statusCatalog: environment.statusCatalog).isOverdue
        }
        VStack(spacing: 18) {
            SetupHeading(
                symbol: "checkmark.seal",
                title: "You’re Set Up",
                detail: "\(requests.count.formatted()) \(requests.count == 1 ? "request" : "requests"), \(attachments.count.formatted()) \(attachments.count == 1 ? "document" : "documents"), \(workspaces.count.formatted()) \(workspaces.count == 1 ? "workspace" : "workspaces")."
            )
            if needsReview > 0 || overdue > 0 {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Worth a look first").font(.headline)
                    if needsReview > 0 {
                        Label("\(needsReview.formatted()) imported \(needsReview == 1 ? "document needs" : "documents need") a request confirmed. Find them under Documents → Needs Review.",
                              systemImage: "questionmark.circle")
                    }
                    if overdue > 0 {
                        Label("\(overdue.formatted()) \(overdue == 1 ? "request is" : "requests are") past due.", systemImage: "exclamationmark.circle")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            Text("Help → Setup Assistant… opens this again.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}
