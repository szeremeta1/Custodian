//
//  PlumbingFlagTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The register sync and corrections files are the author's own plumbing:
//  off by default, with nothing for anyone else to see, and available only
//  behind the hidden `VesperPlumbing` UserDefaults flag.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@MainActor
private func makeEnvironment(flag: Bool) -> (AppEnvironment, UserDefaults) {
    let store = UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)")!
    if flag { store.set(true, forKey: VesperPlumbing.defaultsKey) }
    let settings = AppSettings(store: store)
    settings.notificationsEnabled = false
    let environment = AppEnvironment(
        settings: settings,
        modelContainer: PersistenceController.makeInMemoryContainer(),
        attachmentStore: .makeEphemeral(),
        defaults: store
    )
    return (environment, store)
}

private let correctionsJSON = """
{"version": 1, "workflow": "custodian-corrections",
 "requests": [{"ref": {"registerID": "R-001"}, "ops": [{"op": "setField", "field": "notes", "value": "x"}]}]}
"""

@Suite("Hidden VesperPlumbing flag")
@MainActor
struct PlumbingFlagTests {
    @Test("The flag is off unless explicitly written")
    func offByDefault() {
        let store = UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)")!
        #expect(!VesperPlumbing.isEnabled(store))
        store.set(true, forKey: "VesperPlumbing")
        #expect(VesperPlumbing.isEnabled(store))
        store.set(false, forKey: "VesperPlumbing")
        #expect(!VesperPlumbing.isEnabled(store))
        #expect(VesperPlumbing.defaultsKey == "VesperPlumbing")
    }

    @Test("Settings reports the flag from its own defaults")
    func settingsReadsFlag() {
        #expect(!makeEnvironment(flag: false).0.settings.vesperPlumbing)
        #expect(makeEnvironment(flag: true).0.settings.vesperPlumbing)
    }

    @Test("Flag off: the launch hook neither syncs the register nor applies a corrections file")
    func launchHookInertWhenOff() throws {
        let (environment, _) = makeEnvironment(flag: false)
        let directory = FileManager.default.temporaryDirectory.appending(path: "plumbing-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "apply-corrections.json")
        try Data(correctionsJSON.utf8).write(to: file)

        #expect(environment.runLaunchPlumbingIfEnabled(in: directory) == nil)
        // Untouched: not renamed, no report written, nothing recorded.
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["apply-corrections.json"])
        #expect(environment.settings.appliedCorrectionsSHAs.isEmpty)
        #expect(environment.settings.lastRegisterSyncDate == nil)
    }

    @Test("Flag on: the launch hook picks up the corrections file as before")
    func launchHookRunsWhenOn() throws {
        let (environment, _) = makeEnvironment(flag: true)
        let directory = FileManager.default.temporaryDirectory.appending(path: "plumbing-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data(correctionsJSON.utf8).write(to: directory.appending(path: "apply-corrections.json"))

        // The file names a request that isn't there, so it is refused, but
        // it was read and reported: the hook ran.
        let report = try #require(environment.runLaunchPlumbingIfEnabled(in: directory))
        #expect(!report.wasApplied)
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(names.contains { $0.hasPrefix("apply-corrections-report-") })
    }

    @Test("Flag off: a remembered R-number sort falls back to the default; flag on keeps it")
    func registerSortHiddenWhenOff() {
        let off = makeEnvironment(flag: false).0.settings
        off.requestSorter = RequestSorter(key: .registerNumber, ascending: false)
        #expect(off.requestSorter.key == RequestSorter.default.key)

        let on = makeEnvironment(flag: true).0.settings
        on.requestSorter = RequestSorter(key: .registerNumber, ascending: false)
        #expect(on.requestSorter.key == .registerNumber)
    }
}
