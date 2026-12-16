//
//  AppSettings.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Observable, UserDefaults-backed preferences. Every setting has a safe
//  default so the app is fully usable on first launch.
//

import Foundation
import SwiftUI

nonisolated enum AppearanceOption: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

nonisolated enum PreferredEmailClient: String, CaseIterable, Identifiable, Sendable {
    case systemDefault = "system-default"
    case appleMail = "apple-mail"
    case outlook

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .systemDefault: "System Default"
        case .appleMail: "Apple Mail"
        case .outlook: "Microsoft Outlook"
        }
    }

    var bundleIdentifier: String? {
        switch self {
        case .systemDefault: nil
        case .appleMail: "com.apple.mail"
        case .outlook: "com.microsoft.Outlook"
        }
    }
}

@MainActor
@Observable
final class AppSettings {
    @ObservationIgnored private let store: UserDefaults

    // MARK: Requester identity (used by the request generator)
    var requesterName: String { didSet { store.set(requesterName, forKey: "requesterName") } }
    var requesterAddress: String { didSet { store.set(requesterAddress, forKey: "requesterAddress") } }
    var requesterEmail: String { didSet { store.set(requesterEmail, forKey: "requesterEmail") } }
    var requesterPhone: String { didSet { store.set(requesterPhone, forKey: "requesterPhone") } }
    /// Other addresses the user sends from (a work or school account, an
    /// assistant's mailbox). Mail from them counts as sent, like mail from
    /// `requesterEmail`. Always whole, lower-case addresses.
    var otherOwnAddresses: [String] { didSet { store.set(otherOwnAddresses, forKey: "otherOwnAddresses") } }

    // MARK: Appearance
    var appearanceRaw: String { didSet { store.set(appearanceRaw, forKey: "appearance") } }

    // MARK: Attachments & storage
    var attachmentStorageModeRaw: String { didSet { store.set(attachmentStorageModeRaw, forKey: "attachmentStorageMode") } }
    var lastBackupDate: Date? { didSet { store.set(lastBackupDate, forKey: "lastBackupDate") } }

    // MARK: Notifications
    var notificationsEnabled: Bool { didSet { store.set(notificationsEnabled, forKey: "notificationsEnabled") } }
    var notifyDueSoon: Bool { didSet { store.set(notifyDueSoon, forKey: "notifyDueSoon") } }
    var dueSoonLeadDays: Int { didSet { store.set(dueSoonLeadDays, forKey: "dueSoonLeadDays") } }
    var notifyDueToday: Bool { didSet { store.set(notifyDueToday, forKey: "notifyDueToday") } }
    var notifyOverdue: Bool { didSet { store.set(notifyOverdue, forKey: "notifyOverdue") } }
    /// Remind on the morning a request's follow-up date arrives.
    var notifyFollowUp: Bool { didSet { store.set(notifyFollowUp, forKey: "notifyFollowUp") } }

    // MARK: Dock and menu bar
    /// What the Dock icon's badge counts (a `DockBadgeMode`).
    var dockBadgeModeRaw: String { didSet { store.set(dockBadgeModeRaw, forKey: "dockBadgeMode") } }
    /// Whether Custodian keeps an item in the menu bar while it runs.
    var showMenuBarItem: Bool { didSet { store.set(showMenuBarItem, forKey: "showMenuBarItem") } }

    // MARK: Security
    var appLockEnabled: Bool { didSet { store.set(appLockEnabled, forKey: "appLockEnabled") } }
    /// Lock when the Mac or its display sleeps, the screen locks, or
    /// another user switches in.
    var autoLockOnSleep: Bool { didSet { store.set(autoLockOnSleep, forKey: "autoLockOnSleep") } }
    /// Lock after the Mac has been unused this many minutes; 0 is never.
    var autoLockIdleMinutes: Int { didSet { store.set(autoLockIdleMinutes, forKey: "autoLockIdleMinutes") } }
    /// Ask for a passphrase and encrypt each backup with it.
    var encryptBackups: Bool { didSet { store.set(encryptBackups, forKey: "encryptBackups") } }

    // MARK: Email
    var preferredEmailClientRaw: String { didSet { store.set(preferredEmailClientRaw, forKey: "preferredEmailClient") } }

    // MARK: Generation defaults
    var feeContactThreshold: String { didSet { store.set(feeContactThreshold, forKey: "feeContactThreshold") } }

    // MARK: Request list
    var requestSortKeyRaw: String { didSet { store.set(requestSortKeyRaw, forKey: "requestSortKey") } }
    var requestSortAscending: Bool { didSet { store.set(requestSortAscending, forKey: "requestSortAscending") } }
    /// The user's smart lists (saved request filters), as JSON (see
    /// `RequestFilterService`).
    var smartListsJSON: String { didSet { store.set(smartListsJSON, forKey: "smartLists") } }

    // MARK: Printing
    /// Settings → Printing, as JSON (see `PrintProfile`).
    var printProfileJSON: String { didSet { store.set(printProfileJSON, forKey: "printProfile") } }

    // MARK: Reports
    /// The user's saved reports, as JSON (see `ReportingService`).
    var savedReportsJSON: String { didSet { store.set(savedReportsJSON, forKey: "savedReports") } }

    // MARK: AI assistants (off until the user turns them on)
    var assistantAccessEnabled: Bool { didSet { store.set(assistantAccessEnabled, forKey: "assistantAccessEnabled") } }
    var assistantAccessModeRaw: String { didSet { store.set(assistantAccessModeRaw, forKey: "assistantAccessMode") } }
    /// Whether assistants are limited to `assistantWorkspaceIDs`.
    var assistantLimitsWorkspaces: Bool { didSet { store.set(assistantLimitsWorkspaces, forKey: "assistantLimitsWorkspaces") } }
    var assistantWorkspaceIDs: [String] { didSet { store.set(assistantWorkspaceIDs, forKey: "assistantWorkspaceIDs") } }
    var assistantAllowsNoWorkspace: Bool { didSet { store.set(assistantAllowsNoWorkspace, forKey: "assistantAllowsNoWorkspace") } }

    // MARK: First run and import
    /// The Setup Assistant was finished or skipped; it no longer opens by itself.
    var setupCompleted: Bool { didSet { store.set(setupCompleted, forKey: "setupCompleted") } }
    /// The Setup Assistant step to come back to after a quit.
    var setupStep: Int { didSet { store.set(setupStep, forKey: "setupStep") } }
    /// The law new workspaces and imported requests use when nothing says otherwise.
    var defaultLawID: String { didSet { store.set(defaultLawID, forKey: "defaultLawID") } }
    /// The import batch holding the sample library, while it's loaded.
    var sampleDataBatchID: String { didSet { store.set(sampleDataBatchID, forKey: "sampleDataBatchID") } }
    /// Column mappings remembered per spreadsheet layout (JSON of
    /// `ImportMappingPresets`).
    var importMappingPresetsData: Data? { didSet { store.set(importMappingPresetsData, forKey: "importMappingPresets") } }

    /// Builds up to 1.3 opened a CloudKit-mirrored store when this key was
    /// true, and CloudKit's account-change reset deletes every row. iCloud
    /// sync is gone; the key is written false (not removed) so an older
    /// build launched on this Mac by mistake opens the library locally.
    static let retiredICloudSyncKey = "iCloudSyncEnabled"

    func retireICloudSync() {
        store.set(false, forKey: Self.retiredICloudSyncKey)
    }

    /// How far ahead a "due soon" reminder can be set, in business days.
    /// The one range the Settings window, the Setup Assistant and
    /// assistants all use.
    static let dueSoonLeadDayRange = 1...14

    // MARK: Own addresses

    /// Every address mail can be sent from and still be the user's own:
    /// the requester email, then the other addresses.
    var ownAddresses: [String] {
        var all: [String] = []
        for address in [requesterEmail] + otherOwnAddresses {
            if let clean = MailDirection.normalized(address), !all.contains(clean) { all.append(clean) }
        }
        return all
    }

    /// Whether mail from `sender` (a From header) is the user's own.
    func direction(ofSender sender: String) -> EmailDirection {
        MailDirection.of(sender: sender, own: ownAddresses)
    }

    /// Adds one address to the list; false when it isn't an address, is
    /// the requester email, or is there already.
    @discardableResult
    func addOtherOwnAddress(_ text: String) -> Bool {
        guard let address = MailDirection.normalized(text),
              address != MailDirection.normalized(requesterEmail),
              !otherOwnAddresses.contains(address) else { return false }
        otherOwnAddresses.append(address)
        return true
    }

    /// Addresses in `text`, separated by commas, semicolons or new
    /// lines: lower case, in order, without repeats or anything that
    /// isn't an address.
    nonisolated static func ownAddressList(from text: String) -> [String] {
        var list: [String] = []
        for piece in text.split(whereSeparator: { ",;\n".contains($0) }) {
            if let address = MailDirection.normalized(String(piece)), !list.contains(address) { list.append(address) }
        }
        return list
    }

    /// Pass a scratch `UserDefaults` suite in tests to avoid touching the
    /// user's real preferences.
    init(store: UserDefaults = .standard) {
        self.store = store
        requesterName = store.string(forKey: "requesterName") ?? ""
        requesterAddress = store.string(forKey: "requesterAddress") ?? ""
        requesterEmail = store.string(forKey: "requesterEmail") ?? ""
        requesterPhone = store.string(forKey: "requesterPhone") ?? ""
        otherOwnAddresses = Self.ownAddressList(from: (store.stringArray(forKey: "otherOwnAddresses") ?? []).joined(separator: "\n"))
        appearanceRaw = store.string(forKey: "appearance") ?? AppearanceOption.system.rawValue
        attachmentStorageModeRaw = store.string(forKey: "attachmentStorageMode") ?? AttachmentStorageMode.copied.rawValue
        lastBackupDate = store.object(forKey: "lastBackupDate") as? Date
        notificationsEnabled = store.object(forKey: "notificationsEnabled") as? Bool ?? true
        notifyDueSoon = store.object(forKey: "notifyDueSoon") as? Bool ?? true
        dueSoonLeadDays = store.object(forKey: "dueSoonLeadDays") as? Int ?? 2
        notifyDueToday = store.object(forKey: "notifyDueToday") as? Bool ?? true
        notifyOverdue = store.object(forKey: "notifyOverdue") as? Bool ?? true
        notifyFollowUp = store.object(forKey: "notifyFollowUp") as? Bool ?? true
        dockBadgeModeRaw = store.string(forKey: "dockBadgeMode") ?? DockBadgeMode.overdue.rawValue
        showMenuBarItem = store.object(forKey: "showMenuBarItem") as? Bool ?? true
        appLockEnabled = store.bool(forKey: "appLockEnabled")
        autoLockOnSleep = store.object(forKey: "autoLockOnSleep") as? Bool ?? true
        autoLockIdleMinutes = store.object(forKey: "autoLockIdleMinutes") as? Int ?? AppLockPolicy.defaultIdleMinutes
        encryptBackups = store.bool(forKey: "encryptBackups")
        preferredEmailClientRaw = store.string(forKey: "preferredEmailClient") ?? PreferredEmailClient.systemDefault.rawValue
        feeContactThreshold = store.string(forKey: "feeContactThreshold") ?? "25.00"
        requestSortKeyRaw = store.string(forKey: "requestSortKey") ?? RequestSorter.default.key.rawValue
        requestSortAscending = store.object(forKey: "requestSortAscending") as? Bool ?? RequestSorter.default.ascending
        setupCompleted = store.bool(forKey: "setupCompleted")
        setupStep = store.integer(forKey: "setupStep")
        defaultLawID = store.string(forKey: "defaultLawID") ?? NewJerseyOPRA.lawID
        sampleDataBatchID = store.string(forKey: "sampleDataBatchID") ?? ""
        importMappingPresetsData = store.data(forKey: "importMappingPresets")
        savedReportsJSON = store.string(forKey: "savedReports") ?? ""
        printProfileJSON = store.string(forKey: "printProfile") ?? ""
        smartListsJSON = store.string(forKey: "smartLists") ?? ""
        assistantAccessEnabled = store.bool(forKey: "assistantAccessEnabled")
        assistantAccessModeRaw = store.string(forKey: "assistantAccessMode") ?? AssistantAccessMode.readOnly.rawValue
        assistantLimitsWorkspaces = store.bool(forKey: "assistantLimitsWorkspaces")
        assistantWorkspaceIDs = store.stringArray(forKey: "assistantWorkspaceIDs") ?? []
        assistantAllowsNoWorkspace = store.object(forKey: "assistantAllowsNoWorkspace") as? Bool ?? true
    }

    // MARK: Typed accessors

    var appearance: AppearanceOption {
        get { AppearanceOption(rawValue: appearanceRaw) ?? .system }
        set { appearanceRaw = newValue.rawValue }
    }

    var dockBadgeMode: DockBadgeMode {
        get { DockBadgeMode(rawValue: dockBadgeModeRaw) ?? .overdue }
        set { dockBadgeModeRaw = newValue.rawValue }
    }

    var attachmentStorageMode: AttachmentStorageMode {
        get { AttachmentStorageMode(rawValue: attachmentStorageModeRaw) ?? .copied }
        set { attachmentStorageModeRaw = newValue.rawValue }
    }

    /// The request list's sort order, remembered between launches. An
    /// older build's key is mapped to today's; one this build doesn't
    /// know falls back to the default order.
    var requestSorter: RequestSorter {
        get {
            let key = RequestSortKey.stored(requestSortKeyRaw) ?? RequestSorter.default.key
            return RequestSorter(key: key, ascending: requestSortAscending)
        }
        set {
            requestSortKeyRaw = newValue.key.rawValue
            requestSortAscending = newValue.ascending
        }
    }

    var assistantAccessMode: AssistantAccessMode {
        get { AssistantAccessMode(rawValue: assistantAccessModeRaw) ?? .readOnly }
        set { assistantAccessModeRaw = newValue.rawValue }
    }

    /// The assistant access rule as it stands now.
    var assistantAccessPolicy: AssistantAccessPolicy {
        AssistantAccessPolicy(
            isEnabled: assistantAccessEnabled,
            mode: assistantAccessMode,
            allowedWorkspaceIDs: assistantLimitsWorkspaces ? Set(assistantWorkspaceIDs) : nil,
            allowsRequestsWithoutWorkspace: assistantAllowsNoWorkspace
        )
    }

    /// What Settings → Printing holds; the defaults until the user changes something.
    var printProfile: PrintProfile {
        get { PrintProfile.decoded(from: printProfileJSON) }
        set { printProfileJSON = newValue.clamped.encoded() }
    }

    /// The Requester settings as the sender block a printout can use.
    var printRequesterIdentity: PrintIdentity {
        PrintIdentity(name: requesterName, address: requesterAddress, phone: requesterPhone, email: requesterEmail)
    }

    var preferredEmailClient: PreferredEmailClient {
        get { PreferredEmailClient(rawValue: preferredEmailClientRaw) ?? .systemDefault }
        set { preferredEmailClientRaw = newValue.rawValue }
    }
}
