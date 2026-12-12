//
//  AssistantSettingsTools.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  get_settings and update_settings: the Settings window's everyday
//  choices (requester details, reminders, appearance, how files are kept,
//  the default law, the request list's order). Some settings stay the
//  user's alone and are never offered here: assistant access itself, the
//  app lock, and updates.
//

import Foundation

/// One setting an assistant may read and change, as text.
struct AssistantSettingField {
    enum Kind {
        case text
        case bool
        case integer(ClosedRange<Int>)
        case choice([String])
    }

    let name: String
    let description: String
    let kind: Kind
    let read: @MainActor (AppSettings) -> String
    let assign: @MainActor (AppSettings, String) -> Void

    @MainActor
    func write(_ settings: AppSettings, _ value: String) throws {
        try validate(value)
        assign(settings, value)
    }

    func validate(_ value: String) throws {
        switch kind {
        case .text:
            break
        case .bool:
            guard value == "true" || value == "false" else { throw AssistantToolError.invalid("\(name) must be true or false.") }
        case .integer(let range):
            guard let number = Int(value), range.contains(number) else {
                throw AssistantToolError.invalid("\(name) must be a whole number from \(range.lowerBound) to \(range.upperBound).")
            }
        case .choice(let options):
            guard options.contains(value) else { throw AssistantToolError.invalid("\(name) must be one of: \(options.joined(separator: ", ")).") }
        }
    }

    var schema: JSONValue {
        switch kind {
        case .text: ["type": "string", "description": .string(description)]
        case .bool: ["type": "boolean", "description": .string(description)]
        case .integer(let range): ["type": "integer", "minimum": .int(range.lowerBound), "maximum": .int(range.upperBound), "description": .string(description)]
        case .choice(let options): ["type": "string", "enum": .array(options.map(JSONValue.string)), "description": .string(description)]
        }
    }

    /// The JSON an assistant reads for this setting's value.
    func json(_ text: String) -> JSONValue {
        switch kind {
        case .bool: .bool(text == "true")
        case .integer: .int(Int(text) ?? 0)
        default: .string(text)
        }
    }

    /// The text form of a JSON value an assistant sent.
    func text(from value: JSONValue) throws -> String {
        switch kind {
        case .bool:
            guard let flag = value.boolValue else { throw AssistantToolError.invalid("\(name) must be true or false.") }
            return flag ? "true" : "false"
        case .integer:
            guard let number = value.numberValue, number == number.rounded() else { throw AssistantToolError.invalid("\(name) must be a whole number.") }
            return String(Int(number))
        default:
            guard let text = value.stringValue else { throw AssistantToolError.invalid("\(name) must be text.") }
            return text
        }
    }

    static func field(named name: String) -> AssistantSettingField? {
        all.first { $0.name == name }
    }

    private static func text(_ name: String, _ description: String, _ path: ReferenceWritableKeyPath<AppSettings, String>) -> AssistantSettingField {
        AssistantSettingField(name: name, description: description, kind: .text,
                              read: { $0[keyPath: path] }, assign: { $0[keyPath: path] = $1 })
    }

    private static func flag(_ name: String, _ description: String, _ path: ReferenceWritableKeyPath<AppSettings, Bool>) -> AssistantSettingField {
        AssistantSettingField(name: name, description: description, kind: .bool,
                              read: { $0[keyPath: path] ? "true" : "false" }, assign: { $0[keyPath: path] = $1 == "true" })
    }

    static let all: [AssistantSettingField] = [
        text("requester_name", "Your name, as letters and forms sign it.", \.requesterName),
        text("requester_address", "Your mailing address, for letters and forms.", \.requesterAddress),
        text("requester_email", "Your email address, for letters and forms.", \.requesterEmail),
        text("requester_phone", "Your phone number, for letters and forms.", \.requesterPhone),
        AssistantSettingField(
            name: "other_addresses",
            description: "Other email addresses that are yours (a work or school account, an assistant's mailbox), separated by commas, besides requester_email. Mail from them is filed as sent by you, matching whole addresses. Replaces the list; run recompute_email_direction afterwards to fix mail already saved.",
            kind: .text,
            read: { $0.otherOwnAddresses.joined(separator: ", ") },
            assign: { $0.otherOwnAddresses = AppSettings.ownAddressList(from: $1) }
        ),
        AssistantSettingField(
            name: "appearance", description: "Light, dark, or following the system.",
            kind: .choice(AppearanceOption.allCases.map(\.rawValue)),
            read: { $0.appearanceRaw }, assign: { $0.appearanceRaw = $1 }
        ),
        AssistantSettingField(
            name: "attachment_storage", description: "How files dropped on requests are kept: copied into Custodian, or linked where they are.",
            kind: .choice(AttachmentStorageMode.allCases.map(\.rawValue)),
            read: { $0.attachmentStorageModeRaw }, assign: { $0.attachmentStorageModeRaw = $1 }
        ),
        flag("notifications", "Deadline reminders on or off.", \.notificationsEnabled),
        flag("notify_due_soon", "Remind before a response is due.", \.notifyDueSoon),
        AssistantSettingField(
            name: "due_soon_lead_days", description: "How many business days before the due date to remind.",
            kind: .integer(AppSettings.dueSoonLeadDayRange),
            read: { String($0.dueSoonLeadDays) }, assign: { $0.dueSoonLeadDays = Int($1) ?? $0.dueSoonLeadDays }
        ),
        flag("notify_due_today", "Remind on the day a response is due.", \.notifyDueToday),
        flag("notify_overdue", "Remind the day after a deadline passes.", \.notifyOverdue),
        flag("notify_follow_up", "Remind on the day a request's follow-up date arrives.", \.notifyFollowUp),
        AssistantSettingField(
            name: "dock_badge", description: "What the number on the Dock icon counts: overdue requests, follow-ups due, or nothing.",
            kind: .choice(DockBadgeMode.allCases.map(\.rawValue)),
            read: { $0.dockBadgeModeRaw }, assign: { $0.dockBadgeModeRaw = $1 }
        ),
        flag("menu_bar_item", "Whether Custodian shows in the menu bar while it runs.", \.showMenuBarItem),
        AssistantSettingField(
            name: "email_client", description: "The app Custodian opens to write emails.",
            kind: .choice(PreferredEmailClient.allCases.map(\.rawValue)),
            read: { $0.preferredEmailClientRaw }, assign: { $0.preferredEmailClientRaw = $1 }
        ),
        text("fee_contact_threshold", "Fees above this amount (dollars) prompt you to confirm with the agency first.", \.feeContactThreshold),
        AssistantSettingField(
            name: "request_sort", description: "The request list's order.",
            kind: .choice(RequestSortKey.allCases.map(\.rawValue)),
            read: { $0.requestSortKeyRaw }, assign: { $0.requestSortKeyRaw = $1 }
        ),
        flag("request_sort_ascending", "Whether the request list runs oldest (or soonest) first.", \.requestSortAscending),
        AssistantSettingField(
            name: "default_law", description: "The law new requests use when neither their agency nor workspace names one.",
            kind: .text,
            read: { $0.defaultLawID }, assign: { $0.defaultLawID = $1 }
        ),
    ]
}

extension AssistantToolCatalog {
    static let settingsTools: [AssistantTool] = [
        AssistantTool(
            name: "get_settings",
            title: "Get settings",
            description: "Custodian's settings an assistant may read and change (the Settings window's General, Requester, Requests, Notifications and Storage choices), with what each means. Assistant access, the app lock and updates are the user's alone.",
            kind: .read, properties: [], required: []
        ),
        AssistantTool(
            name: "update_settings",
            title: "Change settings",
            description: "Changes one or more of the settings get_settings lists: pass only those to change. Undoable. Needs access to every workspace.",
            kind: .write,
            properties: AssistantSettingField.all.map { ($0.name, $0.schema) },
            required: []
        ),
    ]
}

extension CustodianAssistantToolbox {
    func getSettings() -> AssistantReadOutcome {
        var values: [String: JSONValue] = [:]
        var about: [String: JSONValue] = [:]
        for field in AssistantSettingField.all {
            values[field.name] = field.json(field.read(settings))
            about[field.name] = .string(field.description)
        }
        values["laws"] = .array(lawRegistry.all.map { .string($0.id) })
        return AssistantReadOutcome(
            result: ["settings": .object(values), "about": .object(about),
                     "user_only": "Assistant access, the app lock, backups and updates are changed only by the user, in Custodian → Settings."],
            summary: "Read the settings",
            request: nil
        )
    }

    func prepareUpdateSettings(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        guard scope.policy.allowedWorkspaceIDs == nil else {
            throw AssistantToolError.outOfScope("Changing settings needs access to every workspace, because they apply to the whole library.")
        }
        var changes: [(field: AssistantSettingField, value: String)] = []
        for field in AssistantSettingField.all {
            guard let json = arguments.json[field.name] else { continue }
            let value = try field.text(from: json)
            try field.validate(value)
            if field.name == "default_law" { _ = try lawID(for: value) }
            guard value != field.read(settings) else { continue }
            changes.append((field, value))
        }
        guard !changes.isEmpty else { throw AssistantToolError.invalid("Nothing to change: pass at least one setting with a new value.") }
        let preview = changes.map { AssistantChange(field: $0.field.name, before: $0.field.read(settings), after: $0.value) }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Change \(changes.count == 1 ? "a setting" : "\(changes.count) settings")", preview: preview) { [self] in
            for (field, value) in changes {
                let before = field.read(settings)
                try field.write(settings, value)
                recorder.setting(field.name, before: before, after: field.read(settings))
            }
            workflow.rescheduleNotifications(context: context)
            var result: [String: JSONValue] = [:]
            for (field, _) in changes { result[field.name] = field.json(field.read(settings)) }
            return (["settings": .object(result)], nil)
        }
        change.recorder = recorder
        return change
    }
}
