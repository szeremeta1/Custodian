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

    // MARK: Security
    var appLockEnabled: Bool { didSet { store.set(appLockEnabled, forKey: "appLockEnabled") } }

    // MARK: Email
    var preferredEmailClientRaw: String { didSet { store.set(preferredEmailClientRaw, forKey: "preferredEmailClient") } }

    // MARK: Generation defaults
    var feeContactThreshold: String { didSet { store.set(feeContactThreshold, forKey: "feeContactThreshold") } }

    // MARK: Request list
    var requestSortKeyRaw: String { didSet { store.set(requestSortKeyRaw, forKey: "requestSortKey") } }
    var requestSortAscending: Bool { didSet { store.set(requestSortAscending, forKey: "requestSortAscending") } }

    // MARK: Records register (security-scoped bookmarks to user-chosen files)
    var registerFileBookmark: Data? { didSet { store.set(registerFileBookmark, forKey: "registerFileBookmark") } }
    var hubFolderBookmark: Data? { didSet { store.set(hubFolderBookmark, forKey: "hubFolderBookmark") } }
    var registerAutoSync: Bool { didSet { store.set(registerAutoSync, forKey: "registerAutoSync") } }
    var lastRegisterSyncDate: Date? { didSet { store.set(lastRegisterSyncDate, forKey: "lastRegisterSyncDate") } }
    var lastRegisterSyncSummary: String { didSet { store.set(lastRegisterSyncSummary, forKey: "lastRegisterSyncSummary") } }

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

    // MARK: Corrections files
    /// SHA-256 of every corrections file already applied (launch-time
    /// auto-apply runs a given file once).
    var appliedCorrectionsSHAs: [String] { didSet { store.set(appliedCorrectionsSHAs, forKey: "appliedCorrectionsSHAs") } }

    /// Builds up to 1.3 opened a CloudKit-mirrored store when this key was
    /// true, and CloudKit's account-change reset deletes every row. iCloud
    /// sync is gone; the key is written false (not removed) so an older
    /// build launched on this Mac by mistake opens the library locally.
    static let retiredICloudSyncKey = "iCloudSyncEnabled"

    func retireICloudSync() {
        store.set(false, forKey: Self.retiredICloudSyncKey)
    }

    /// Pass a scratch `UserDefaults` suite in tests to avoid touching the
    /// user's real preferences.
    init(store: UserDefaults = .standard) {
        self.store = store
        requesterName = store.string(forKey: "requesterName") ?? ""
        requesterAddress = store.string(forKey: "requesterAddress") ?? ""
        requesterEmail = store.string(forKey: "requesterEmail") ?? ""
        requesterPhone = store.string(forKey: "requesterPhone") ?? ""
        appearanceRaw = store.string(forKey: "appearance") ?? AppearanceOption.system.rawValue
        attachmentStorageModeRaw = store.string(forKey: "attachmentStorageMode") ?? AttachmentStorageMode.copied.rawValue
        lastBackupDate = store.object(forKey: "lastBackupDate") as? Date
        notificationsEnabled = store.object(forKey: "notificationsEnabled") as? Bool ?? true
        notifyDueSoon = store.object(forKey: "notifyDueSoon") as? Bool ?? true
        dueSoonLeadDays = store.object(forKey: "dueSoonLeadDays") as? Int ?? 2
        notifyDueToday = store.object(forKey: "notifyDueToday") as? Bool ?? true
        notifyOverdue = store.object(forKey: "notifyOverdue") as? Bool ?? true
        appLockEnabled = store.bool(forKey: "appLockEnabled")
        preferredEmailClientRaw = store.string(forKey: "preferredEmailClient") ?? PreferredEmailClient.systemDefault.rawValue
        feeContactThreshold = store.string(forKey: "feeContactThreshold") ?? "25.00"
        requestSortKeyRaw = store.string(forKey: "requestSortKey") ?? RequestSorter.default.key.rawValue
        requestSortAscending = store.object(forKey: "requestSortAscending") as? Bool ?? RequestSorter.default.ascending
        registerFileBookmark = store.data(forKey: "registerFileBookmark")
        hubFolderBookmark = store.data(forKey: "hubFolderBookmark")
        registerAutoSync = store.object(forKey: "registerAutoSync") as? Bool ?? true
        lastRegisterSyncDate = store.object(forKey: "lastRegisterSyncDate") as? Date
        lastRegisterSyncSummary = store.string(forKey: "lastRegisterSyncSummary") ?? ""
        setupCompleted = store.bool(forKey: "setupCompleted")
        setupStep = store.integer(forKey: "setupStep")
        defaultLawID = store.string(forKey: "defaultLawID") ?? NewJerseyOPRA.lawID
        sampleDataBatchID = store.string(forKey: "sampleDataBatchID") ?? ""
        importMappingPresetsData = store.data(forKey: "importMappingPresets")
        assistantAccessEnabled = store.bool(forKey: "assistantAccessEnabled")
        assistantAccessModeRaw = store.string(forKey: "assistantAccessMode") ?? AssistantAccessMode.readOnly.rawValue
        assistantLimitsWorkspaces = store.bool(forKey: "assistantLimitsWorkspaces")
        assistantWorkspaceIDs = store.stringArray(forKey: "assistantWorkspaceIDs") ?? []
        assistantAllowsNoWorkspace = store.object(forKey: "assistantAllowsNoWorkspace") as? Bool ?? true
        appliedCorrectionsSHAs = store.stringArray(forKey: "appliedCorrectionsSHAs") ?? []
    }

    // MARK: Typed accessors

    var appearance: AppearanceOption {
        get { AppearanceOption(rawValue: appearanceRaw) ?? .system }
        set { appearanceRaw = newValue.rawValue }
    }

    var attachmentStorageMode: AttachmentStorageMode {
        get { AttachmentStorageMode(rawValue: attachmentStorageModeRaw) ?? .copied }
        set { attachmentStorageModeRaw = newValue.rawValue }
    }

    /// The hidden author-only switch (see `VesperPlumbing`). Read straight
    /// from the defaults each time; nothing in the UI sets it.
    var vesperPlumbing: Bool { VesperPlumbing.isEnabled(store) }

    /// The request list's sort order, remembered between launches. The
    /// R-number key only exists with the plumbing switch on; without it a
    /// remembered R-number sort falls back to the default order.
    var requestSorter: RequestSorter {
        get {
            var key = RequestSortKey(rawValue: requestSortKeyRaw) ?? RequestSorter.default.key
            if key == .registerNumber, !vesperPlumbing { key = RequestSorter.default.key }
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

    var preferredEmailClient: PreferredEmailClient {
        get { PreferredEmailClient(rawValue: preferredEmailClientRaw) ?? .systemDefault }
        set { preferredEmailClientRaw = newValue.rawValue }
    }
}
