//
//  UpdateService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Software updates through Sparkle: an EdDSA-signed appcast attached to the
//  latest GitHub release (Docs/RELEASING.md). This is the one network access
//  Custodian makes, and it carries nothing about the library or the Mac.
//  The user chooses automatic or manual checks in Settings → General.
//

import Foundation
import Observation
import Sparkle

// MARK: - Availability

/// Whether this copy of the app may check for updates. Pure, so the rules
/// are unit-testable without starting Sparkle.
enum UpdateAvailability: Equatable, Sendable {
    case available
    /// The process only hosts a test bundle.
    case hostingTests
    /// A development or CI build: a release isn't its to install.
    case developmentBuild
    /// The bundle lacks a feed URL or a real EdDSA public key.
    case notConfigured

    /// The bundle identifier releases ship with. A build with any other
    /// identifier (the CI test host, say) never updates itself.
    static let releaseBundleIdentifier = "aszeremeta.CustodianApp"

    static func evaluate(
        bundleIdentifier: String?,
        isHostingTests: Bool,
        isDebugBuild: Bool,
        feedURL: String?,
        publicKey: String?
    ) -> UpdateAvailability {
        if isHostingTests { return .hostingTests }
        if isDebugBuild || bundleIdentifier != releaseBundleIdentifier { return .developmentBuild }
        guard let feedURL, let url = URL(string: feedURL), url.scheme == "https" else { return .notConfigured }
        // An EdDSA public key is 32 bytes, base64-encoded.
        guard let publicKey, Data(base64Encoded: publicKey)?.count == 32 else { return .notConfigured }
        return .available
    }

    /// Evaluates the running app.
    static func current(bundle: Bundle = .main, isHostingTests: Bool) -> UpdateAvailability {
        #if DEBUG
        let isDebugBuild = true
        #else
        let isDebugBuild = false
        #endif
        return evaluate(
            bundleIdentifier: bundle.bundleIdentifier,
            isHostingTests: isHostingTests,
            isDebugBuild: isDebugBuild,
            feedURL: bundle.object(forInfoDictionaryKey: "SUFeedURL") as? String,
            publicKey: bundle.object(forInfoDictionaryKey: "SUPublicEDKey") as? String
        )
    }

    /// Shown in Settings when updates are off for this copy.
    var explanation: String? {
        switch self {
        case .available: nil
        case .hostingTests, .developmentBuild: "Development builds don't update themselves."
        case .notConfigured: "This build isn't set up for updates."
        }
    }
}

// MARK: - Service

@MainActor
@Observable
final class UpdateService: NSObject {
    let availability: UpdateAvailability
    var isAvailable: Bool { availability == .available }

    /// False while a check or an update is already in progress.
    private(set) var canCheckForUpdates = false
    private(set) var lastCheck: Date?

    /// Check the feed once a day. Off means updates only come from
    /// Custodian → Check for Updates….
    var automaticallyChecks = false {
        didSet { controller?.updater.automaticallyChecksForUpdates = automaticallyChecks }
    }

    /// Download and install a found update without asking first.
    var automaticallyDownloads = false {
        didSet { controller?.updater.automaticallyDownloadsUpdates = automaticallyDownloads }
    }

    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []

    init(availability: UpdateAvailability) {
        self.availability = availability
        super.init()
        guard availability == .available else { return }

        let controller = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: self,
            userDriverDelegate: nil
        )
        self.controller = controller
        automaticallyChecks = controller.updater.automaticallyChecksForUpdates
        automaticallyDownloads = controller.updater.automaticallyDownloadsUpdates
        lastCheck = controller.updater.lastUpdateCheckDate
        observations.append(controller.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.refresh() }
        })
    }

    /// An updater that never starts, for the test host and previews.
    static func disabled() -> UpdateService {
        UpdateService(availability: .developmentBuild)
    }

    /// Custodian → Check for Updates…: Sparkle's own window reports the result.
    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    private func refresh() {
        canCheckForUpdates = controller?.updater.canCheckForUpdates ?? false
        lastCheck = controller?.updater.lastUpdateCheckDate
    }
}

// MARK: - SPUUpdaterDelegate

extension UpdateService: SPUUpdaterDelegate {
    nonisolated func updater(
        _ updater: SPUUpdater,
        didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
        error: (any Error)?
    ) {
        Task { @MainActor [weak self] in self?.refresh() }
    }
}
