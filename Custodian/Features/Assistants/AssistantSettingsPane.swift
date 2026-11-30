//
//  AssistantSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Assistants: whether AI assistants may use Custodian, how far
//  they may go, which workspaces they see, how to connect each assistant,
//  and the way into the Activity log.
//

import AppKit
import SwiftData
import SwiftUI

struct AssistantSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.openWindow) private var openWindow
    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]
    @State private var copied: AssistantConnection?

    var body: some View {
        @Bindable var settings = environment.settings
        let hub = environment.assistants

        Form {
            Section {
                Toggle("Allow AI assistants to use Custodian", isOn: $settings.assistantAccessEnabled)
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Assistants such as Claude connect through the custodian-mcp helper inside Custodian, on this Mac only. Nothing is sent over the network by Custodian.")
                    if settings.assistantAccessEnabled {
                        if let problem = hub.listenerProblem {
                            Label(problem, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        } else if hub.isListening {
                            Label("Ready for assistants", systemImage: "checkmark.circle")
                                .foregroundStyle(.green)
                        }
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Section("Access") {
                Picker("Assistants can", selection: $settings.assistantAccessMode) {
                    ForEach(AssistantAccessMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)
                Text(settings.assistantAccessMode.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(!settings.assistantAccessEnabled)

            Section {
                Toggle("Only the workspaces I choose", isOn: $settings.assistantLimitsWorkspaces)
                if settings.assistantLimitsWorkspaces {
                    ForEach(workspaces) { workspace in
                        Toggle(workspace.displayName, isOn: workspaceBinding(workspace.assistantID))
                    }
                    Toggle("Requests in no workspace", isOn: $settings.assistantAllowsNoWorkspace)
                }
            } header: {
                Text("Workspaces")
            } footer: {
                Text("Requests outside these workspaces are invisible to assistants, and can't be changed by them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(!settings.assistantAccessEnabled)

            Section {
                ForEach(AssistantConnection.allCases) { connection in
                    LabeledContent(connection.title) {
                        Button(copied == connection ? "Copied" : connection.buttonTitle) {
                            copy(connection)
                        }
                    }
                }
            } header: {
                Text("Connect an Assistant")
            } footer: {
                Text("Copies what to add to each assistant's settings. Keep Custodian in Applications so the path stays the same.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Activity") {
                LabeledContent {
                    Button("Show Activity…") {
                        openWindow(id: AssistantActivityView.windowID)
                    }
                } label: {
                    Text(activitySummary(hub.log.entries))
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: settings.assistantAccessEnabled) {
            environment.assistants.refreshListener()
        }
    }

    private func workspaceBinding(_ id: String) -> Binding<Bool> {
        let settings = environment.settings
        return Binding(
            get: { settings.assistantWorkspaceIDs.contains(id) },
            set: { isOn in
                var ids = settings.assistantWorkspaceIDs.filter { $0 != id }
                if isOn { ids.append(id) }
                settings.assistantWorkspaceIDs = ids
            }
        )
    }

    private func activitySummary(_ entries: [AssistantActivityEntry]) -> String {
        let changes = entries.count(where: { $0.isWrite && $0.outcome == .succeeded })
        guard !entries.isEmpty else { return "No assistant activity yet" }
        return "\(entries.count) calls, \(changes) changes"
    }

    private func copy(_ connection: AssistantConnection) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(connection.text(helperPath: AssistantConnection.helperPath), forType: .string)
        copied = connection
        Task {
            try? await Task.sleep(for: .seconds(2))
            if copied == connection { copied = nil }
        }
    }
}

/// The configuration each assistant needs to start `custodian-mcp`.
enum AssistantConnection: String, CaseIterable, Identifiable {
    case claudeDesktop
    case claudeCode
    case codex
    case generic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .claudeDesktop: "Claude Desktop"
        case .claudeCode: "Claude Code"
        case .codex: "Codex"
        case .generic: "Other assistants (JSON)"
        }
    }

    var buttonTitle: String {
        self == .claudeCode ? "Copy Command" : "Copy Config"
    }

    /// The helper inside this copy of Custodian.
    static var helperPath: String {
        Bundle.main.bundleURL.appending(path: "Contents/MacOS/custodian-mcp").path
    }

    func text(helperPath: String) -> String {
        switch self {
        case .claudeDesktop:
            // Merged into claude_desktop_config.json's "mcpServers".
            Self.json(["mcpServers": ["custodian": ["command": helperPath]]])
        case .claudeCode:
            "claude mcp add custodian -- \(Self.shellQuoted(helperPath))"
        case .codex:
            "[mcp_servers.custodian]\ncommand = \(Self.tomlQuoted(helperPath))\n"
        case .generic:
            Self.json(["custodian": ["type": "stdio", "command": helperPath, "args": [String]()]])
        }
    }

    private static func json(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func shellQuoted(_ path: String) -> String {
        let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "/._-+"))
        guard path.unicodeScalars.contains(where: { !safe.contains($0) }) else { return path }
        return "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func tomlQuoted(_ path: String) -> String {
        "\"" + path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}
