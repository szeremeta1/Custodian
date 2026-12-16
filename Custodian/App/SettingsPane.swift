//
//  SettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The panes of the Settings window, in sidebar order. A new pane is one
//  case here (title, symbol, search words, group) and one view in
//  Features/Settings.
//

import SwiftUI

nonisolated enum SettingsPane: String, CaseIterable, Identifiable, Sendable {
    case general
    case requester
    case printing
    case requests
    case notifications
    case agencies
    case storage
    case backup
    case assistants
    case security

    var id: String { rawValue }

    /// The sidebar, top to bottom: the app and you, how requests behave,
    /// where the library lives, and who else may get in.
    static let groups: [[SettingsPane]] = [
        [.general, .requester, .printing],
        [.requests, .notifications, .agencies],
        [.storage, .backup],
        [.assistants, .security],
    ]

    var title: String {
        switch self {
        case .general: "General"
        case .requester: "Requester"
        case .printing: "Printing"
        case .notifications: "Notifications"
        case .requests: "Requests"
        case .agencies: "Agencies"
        case .storage: "Storage"
        case .backup: "Backup"
        case .assistants: "Assistants"
        case .security: "Privacy & Security"
        }
    }

    var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .requester: "person.crop.circle"
        case .printing: "printer"
        case .notifications: "bell.badge"
        case .requests: "tray.full"
        case .agencies: "building.columns"
        case .storage: "externaldrive"
        case .backup: "clock.arrow.circlepath"
        case .assistants: "sparkles"
        case .security: "lock"
        }
    }

    /// The sidebar icon's background, as in System Settings.
    var tint: Color {
        switch self {
        case .general, .storage: .gray
        case .requester, .security: .blue
        case .printing: .teal
        case .notifications: .red
        case .requests: .orange
        case .agencies: .indigo
        case .backup: .green
        case .assistants: .purple
        }
    }

    /// What the pane holds, in the words someone would type to find it.
    var keywords: [String] {
        switch self {
        case .general:
            ["appearance", "light", "dark", "theme", "email", "mail", "outlook", "compose", "menu bar",
             "software update", "updates", "version", "check for updates"]
        case .requester:
            ["name", "address", "email", "phone", "identity", "about you", "letters", "fees", "fee limit", "signature", "contact"]
        case .printing:
            ["print", "printing", "pdf", "letterhead", "logo", "watermark", "draft", "confidential", "privileged", "banner",
             "header", "footer", "page numbers", "bates", "page id", "paper", "a4", "letter", "margins", "font", "date stamp",
             "notes", "redact", "case file", "cover sheet", "fax"]
        case .notifications:
            ["deadlines", "reminders", "alerts", "due soon", "due today", "overdue", "business days", "reschedule",
             "follow-up", "snooze", "dock", "badge"]
        case .requests:
            ["usual law", "default law", "jurisdiction", "deadline", "statuses", "status", "color", "rename",
             "custom status", "counts as open"]
        case .agencies:
            ["federal", "FOIA.gov", "directory", "refresh", "api key", "api.data.gov", "components"]
        case .storage:
            ["attachments", "documents", "files", "copy", "link", "library size", "database", "location", "finder", "disk"]
        case .backup:
            ["back up", "restore", "zip", "archive", "last backup", "recover", "encrypt", "passphrase", "password"]
        case .assistants:
            ["AI", "Claude", "Codex", "MCP", "access", "read only", "workspaces", "connect", "activity"]
        case .security:
            ["lock", "Touch ID", "password", "app lock", "auto-lock", "idle", "sleep", "screen lock", "privacy", "security"]
        }
    }

    /// The pane for an identifier, including the ones the tabbed window
    /// used ("deadlines", "statuses", "email") before the panes were
    /// regrouped.
    init?(identifier: String) {
        switch identifier {
        case "deadlines": self = .notifications
        case "statuses": self = .requests
        case "email": self = .general
        default: self.init(rawValue: identifier)
        }
    }

    /// True when every word of `query` appears in the title or a keyword.
    func matches(_ query: String) -> Bool {
        let haystack = ([title] + keywords).joined(separator: "\n")
        return query.split(whereSeparator: \.isWhitespace).allSatisfy { word in
            haystack.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    /// The sidebar for a search: the groups with only matching panes, or
    /// every group when the search is empty.
    static func groups(matching query: String) -> [[SettingsPane]] {
        groups.map { $0.filter { $0.matches(query) } }.filter { !$0.isEmpty }
    }

    /// The pane Settings opens on at launch. A library that didn't open
    /// starts where Restore is; a demo launch can name a pane.
    @MainActor
    static var launchDefault: SettingsPane {
        #if DEBUG
        if DemoLibrary.isRequested, let name = DemoLibrary.argument("-demoSettingsTab"),
           let pane = SettingsPane(identifier: name) {
            return pane
        }
        #endif
        return PersistenceController.openFailure == nil ? .general : .backup
    }
}
