//
//  AssistantActivityView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Window → Assistant Activity: everything assistants asked for, what it
//  changed, and one-click Undo for each change.
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct AssistantActivityView: View {
    static let windowID = "assistant-activity"

    @Environment(AppEnvironment.self) private var environment
    @State private var selection: AssistantActivityEntry.ID?
    @State private var showsChangesOnly = false
    @State private var pendingUndo: AssistantActivityEntry?
    @State private var confirmsClear = false
    @State private var errorMessage: String?

    private var hub: AssistantHub { environment.assistants }

    private var entries: [AssistantActivityEntry] {
        showsChangesOnly ? hub.log.entries.filter(\.isWrite) : hub.log.entries
    }

    private var selected: AssistantActivityEntry? {
        selection.flatMap { hub.log.entry(id: $0) }
    }

    var body: some View {
        VSplitView {
            Table(entries, selection: $selection) {
                TableColumn("Time") { entry in
                    Text(Self.timeText(entry.date))
                        .foregroundStyle(.secondary)
                }
                .width(min: 90, ideal: 130)
                TableColumn("Assistant") { entry in
                    Text(entry.clientName)
                }
                .width(min: 80, ideal: 110)
                TableColumn("What") { entry in
                    HStack(spacing: 6) {
                        Image(systemName: entry.isWrite ? "pencil" : "eye")
                            .foregroundStyle(.secondary)
                        Text(entry.summary)
                            .strikethrough(entry.undoneAt != nil)
                    }
                }
                .width(min: 200, ideal: 340)
                TableColumn("Result") { entry in
                    Text(entry.undoneAt != nil ? "Undone" : entry.outcome.displayName)
                        .foregroundStyle(entry.outcome == .succeeded ? Color.primary : Color.orange)
                }
                .width(min: 70, ideal: 90)
            }
            .contextMenu(forSelectionType: AssistantActivityEntry.ID.self) { ids in
                if let id = ids.first, let entry = hub.log.entry(id: id), entry.isUndoable {
                    Button("Undo This Change…") { pendingUndo = entry }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 200)

            Group {
                if let selected {
                    ActivityEntryDetail(entry: selected, undoBlocker: hub.undoBlocker(for: selected)) {
                        pendingUndo = selected
                    }
                } else {
                    ContentUnavailableView(
                        hub.log.entries.isEmpty ? "No Assistant Activity" : "No Selection",
                        systemImage: "sparkles.rectangle.stack",
                        description: Text(hub.log.entries.isEmpty
                            ? "When an assistant reads or changes your records, it shows up here."
                            : "Select an entry to see what it changed.")
                    )
                }
            }
            .frame(maxWidth: .infinity, minHeight: 160)
        }
        .frame(minWidth: 680, maxWidth: .infinity, minHeight: 460, maxHeight: .infinity)
        .onAppear {
            // Open on the latest change, the entry most worth a look.
            if selection == nil { selection = hub.log.entries.first(where: \.isWrite)?.id }
        }
        .toolbar {
            ToolbarItem {
                Toggle(isOn: $showsChangesOnly) {
                    Label("Changes Only", systemImage: "line.3.horizontal.decrease.circle")
                }
                .help("Show only changes")
            }
            ToolbarItem {
                Button {
                    exportLog()
                } label: {
                    Label("Export…", systemImage: "square.and.arrow.up")
                }
                .help("Export the activity log as JSON")
                .disabled(hub.log.entries.isEmpty)
            }
            ToolbarItem {
                Button {
                    confirmsClear = true
                } label: {
                    Label("Clear", systemImage: "trash")
                }
                .help("Clear the activity log")
                .disabled(hub.log.entries.isEmpty)
            }
        }
        .confirmationDialog(
            pendingUndo.map { "Undo “\($0.summary)”?" } ?? "",
            isPresented: Binding(get: { pendingUndo != nil }, set: { if !$0 { pendingUndo = nil } }),
            presenting: pendingUndo
        ) { entry in
            Button(entry.createdRequest ? "Delete Request" : "Undo", role: entry.createdRequest ? .destructive : nil) {
                undo(entry)
            }
        } message: { entry in
            Text(entry.createdRequest
                 ? "This deletes the request the assistant created, with everything added to it since."
                 : "The request goes back to how it was before this change.")
        }
        .confirmationDialog("Clear the assistant activity log?", isPresented: $confirmsClear) {
            Button("Clear Log", role: .destructive) { hub.log.removeAll() }
        } message: {
            Text("Changes already made stay made, but they can no longer be undone from here.")
        }
        .alert("Couldn't Undo", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .overlay {
            if environment.appLock.isLocked {
                LockScreenView()
            }
        }
    }

    /// "7:56 AM" today, "Nov 29, 7:56 AM" before.
    private static func timeText(_ date: Date) -> String {
        Calendar.current.isDateInToday(date)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(.dateTime.month(.abbreviated).day().hour().minute())
    }

    private func undo(_ entry: AssistantActivityEntry) {
        Task {
            do {
                try await hub.undo(entry.id)
            } catch let error as AssistantToolError {
                errorMessage = error.message
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func exportLog() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue =
            "Custodian-Assistant-Activity-\(Date.now.formatted(.iso8601.year().month().day().dateSeparator(.dash))).json"
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        do {
            try hub.log.exportData().write(to: destination, options: .atomic)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ActivityEntryDetail: View {
    let entry: AssistantActivityEntry
    let undoBlocker: String?
    let onUndo: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.summary).font(.headline)
                        Text("\(entry.clientName) \(entry.clientVersion) · \(entry.tool) · \(entry.date.formatted(date: .long, time: .standard))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if entry.isWrite {
                        if let undoneAt = entry.undoneAt {
                            Text("Undone \(undoneAt.formatted(date: .omitted, time: .shortened))")
                                .foregroundStyle(.secondary)
                        } else if entry.isUndoable {
                            Button(entry.createdRequest ? "Delete Request…" : "Undo…", action: onUndo)
                                .disabled(undoBlocker != nil)
                                .help(undoBlocker ?? "Put the request back as it was")
                        }
                    }
                }

                if !entry.message.isEmpty {
                    Text(entry.message)
                        .foregroundStyle(entry.outcome == .succeeded ? Color.secondary : Color.orange)
                }

                if !entry.changes.isEmpty {
                    AssistantChangeList(changes: entry.changes)
                }

                if let undoBlocker, entry.isUndoable {
                    Label(undoBlocker, systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                DisclosureGroup("Arguments") {
                    Text(entry.arguments)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Field, before and after: the shape of every change, here and in the
/// approval panel.
struct AssistantChangeList: View {
    let changes: [AssistantChange]

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 6) {
            GridRow {
                Text("Field")
                Text("Before")
                Text("After")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            Divider()
            ForEach(Array(changes.enumerated()), id: \.offset) { _, change in
                GridRow {
                    Text(change.displayField)
                        .fontWeight(.medium)
                    Text(change.before.isEmpty ? "—" : change.before)
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                    Text(change.after.isEmpty ? "—" : change.after)
                        .lineLimit(4)
                }
            }
        }
        .textSelection(.enabled)
    }
}
