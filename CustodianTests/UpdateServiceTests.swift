//
//  UpdateServiceTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Software updates: only a configured release build checks the feed, and
//  the Info.plist keeps the Sparkle settings that make an update safe to
//  install (signed feed, signed archive, no system profiling, sandbox XPC
//  services).
//

import Foundation
import Testing
@testable import Custodian

@MainActor
@Suite("Software updates")
struct UpdateServiceTests {
    /// A well-formed EdDSA public key: 32 bytes, base64.
    private let key = Data(repeating: 7, count: 32).base64EncodedString()
    private let feed = "https://github.com/szeremeta1/Custodian/releases/latest/download/appcast.xml"

    private func evaluate(
        bundleIdentifier: String? = UpdateAvailability.releaseBundleIdentifier,
        isHostingTests: Bool = false,
        isDebugBuild: Bool = false,
        feedURL: String? = nil,
        publicKey: String? = nil
    ) -> UpdateAvailability {
        UpdateAvailability.evaluate(
            bundleIdentifier: bundleIdentifier,
            isHostingTests: isHostingTests,
            isDebugBuild: isDebugBuild,
            feedURL: feedURL ?? feed,
            publicKey: publicKey ?? key
        )
    }

    @Test("A configured release build checks for updates")
    func releaseBuildIsAvailable() {
        #expect(evaluate() == .available)
    }

    @Test("Test hosts, debug builds and other bundle identifiers never update")
    func nonReleaseBuildsStayOff() {
        #expect(evaluate(isHostingTests: true) == .hostingTests)
        #expect(evaluate(isDebugBuild: true) == .developmentBuild)
        #expect(evaluate(bundleIdentifier: "org.example.custodian-ci") == .developmentBuild)
        #expect(evaluate(bundleIdentifier: nil) == .developmentBuild)
    }

    @Test("A missing or placeholder key, or a non-HTTPS feed, turns updates off")
    func misconfigurationStaysOff() {
        #expect(evaluate(publicKey: "SPARKLE_PUBLIC_KEY_PLACEHOLDER") == .notConfigured)
        #expect(evaluate(publicKey: "") == .notConfigured)
        #expect(evaluate(feedURL: "http://example.com/appcast.xml") == .notConfigured)
        #expect(evaluate(feedURL: "") == .notConfigured)
    }

    @Test("The test host's updater is inert")
    func testHostIsInert() {
        let service = UpdateService.disabled()
        #expect(!service.isAvailable)
        #expect(!service.canCheckForUpdates)
        #expect(UpdateAvailability.current(isHostingTests: true) == .hostingTests)
    }

    @Test("The app's Info.plist keeps Sparkle's safety settings")
    func infoPlistSafetySettings() throws {
        let info = try #require(Bundle(for: UpdateService.self).infoDictionary)
        #expect(info["SUFeedURL"] as? String == feed)
        #expect(info["SURequireSignedFeed"] as? Bool == true)
        #expect(info["SUVerifyUpdateBeforeExtraction"] as? Bool == true)
        #expect(info["SUEnableSystemProfiling"] as? Bool == false)
        #expect(info["SUEnableInstallerLauncherService"] as? Bool == true)
        #expect(info["SUEnableDownloaderService"] as? Bool == true)
        // The key itself is set once from the release Mac's keychain
        // (Docs/RELEASING.md); Scripts/release.sh refuses a build whose
        // key doesn't match it.
        #expect(info["SUPublicEDKey"] is String)
    }
}
