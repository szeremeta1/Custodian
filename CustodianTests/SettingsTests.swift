//
//  SettingsTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Settings window's panes (order, search, older identifiers) and the
//  promises around settings: every preference is either carried in a
//  backup or deliberately left out, and one limit applies everywhere.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Settings")
@MainActor
struct SettingsTests {
    private func scratchSettings() throws -> AppSettings {
        AppSettings(store: try #require(UserDefaults(suiteName: "SettingsTests-\(UUID().uuidString)")))
    }

    // MARK: Panes

    @Test("Every pane is in the sidebar exactly once")
    func everyPaneListedOnce() {
        let listed = SettingsPane.groups.flatMap { $0 }
        #expect(listed.count == SettingsPane.allCases.count)
        #expect(Set(listed) == Set(SettingsPane.allCases))
        #expect(Set(SettingsPane.allCases.map(\.title)).count == SettingsPane.allCases.count)
    }

    @Test("Identifiers from the tabbed Settings window still open the right pane")
    func olderIdentifiers() {
        #expect(SettingsPane(identifier: "deadlines") == .notifications)
        #expect(SettingsPane(identifier: "email") == .general)
        #expect(SettingsPane(identifier: "statuses") == .requests)
        #expect(SettingsPane(identifier: "storage") == .storage)
        #expect(SettingsPane(identifier: "assistants") == .assistants)
        #expect(SettingsPane(identifier: "security") == .security)
        #expect(SettingsPane(identifier: "nonsense") == nil)
    }

    @Test("Search finds a pane by what's in it", arguments: [
        ("touch id", SettingsPane.security),
        ("restore", .backup),
        ("Back Up", .backup),
        ("dark", .general),
        ("updates", .general),
        ("usual law", .requests),
        ("status", .requests),
        ("phone", .requester),
        ("fees", .requester),
        ("overdue", .notifications),
        ("color", .requests),
        ("foia.gov", .agencies),
        ("attachments", .storage),
        ("claude", .assistants),
        ("privacy", .security),
    ])
    func searchFindsPane(query: String, pane: SettingsPane) {
        #expect(SettingsPane.groups(matching: query).flatMap { $0 }.contains(pane))
    }

    @Test("An empty search shows every pane, and one that matches nothing shows none")
    func searchEdges() {
        #expect(SettingsPane.groups(matching: "") == SettingsPane.groups)
        #expect(SettingsPane.groups(matching: "   ") == SettingsPane.groups)
        #expect(SettingsPane.groups(matching: "zzzz").isEmpty)
        // Every word has to match, in any order.
        #expect(SettingsPane.groups(matching: "law usual").flatMap { $0 } == [.requests])
        #expect(SettingsPane.groups(matching: "usual zzzz").isEmpty)
    }

    // MARK: Backups

    /// Preferences that describe this Mac or this installation and are
    /// left out of backups on purpose, with why.
    static let notBackedUp: [String: String] = [
        "lastBackupDate": "Says when this Mac last backed up, not something to restore.",
        "assistantAccessEnabled": "Restoring a backup must never let assistants in.",
        "assistantAccessModeRaw": "Restoring a backup must never widen assistant access.",
        "assistantLimitsWorkspaces": "Restoring a backup must never widen assistant access.",
        "assistantWorkspaceIDs": "Restoring a backup must never widen assistant access.",
        "assistantAllowsNoWorkspace": "Restoring a backup must never widen assistant access.",
        "setupCompleted": "First-run progress on this Mac.",
        "setupStep": "First-run progress on this Mac.",
    ]

    /// The stored properties of an `@Observable` class, by name.
    private func storedPropertyNames(of settings: AppSettings) -> [String] {
        Mirror(reflecting: settings).children.compactMap(\.label)
            .filter { $0.hasPrefix("_") && !$0.hasPrefix("_$") }
            .map { String($0.dropFirst()) }
    }

    /// `appearanceRaw` is `appearance` in a backup, and so on.
    private func snapshotName(for property: String) -> String {
        for suffix in ["Raw", "JSON", "Data"] where property.hasSuffix(suffix) {
            return String(property.dropLast(suffix.count))
        }
        return property
    }

    @Test("Every setting is carried in a backup, or is left out on purpose")
    func everySettingBackedUpOrExcluded() throws {
        let settings = try scratchSettings()
        let properties = storedPropertyNames(of: settings)
        // If reflection stops seeing the properties, this test proves nothing.
        #expect(properties.count >= 28)
        #expect(properties.contains("requesterName"))

        let carried = Set(Mirror(reflecting: SettingsSnapshot.capture(from: settings)).children.compactMap(\.label))
        let unaccounted = properties.filter { !carried.contains(snapshotName(for: $0)) && Self.notBackedUp[$0] == nil }
        #expect(unaccounted.isEmpty, "Add these to SettingsSnapshot (capture and apply), or to notBackedUp with a reason: \(unaccounted)")

        let both = properties.filter { carried.contains(snapshotName(for: $0)) && Self.notBackedUp[$0] != nil }
        #expect(both.isEmpty, "Carried in backups but listed as left out: \(both)")
    }

    @Test("The usual law, remembered import columns and the sample-library marker round-trip through a backup")
    func newerPreferencesRoundTrip() throws {
        let source = try scratchSettings()
        source.defaultLawID = FederalFOIA.lawID
        source.importMappingPresetsData = Data("{\"presets\":[]}".utf8)
        source.sampleDataBatchID = "6F1E0C0A-0000-4000-8000-000000000001"

        let encoded = try JSONEncoder().encode(SettingsSnapshot.capture(from: source))
        let snapshot = try JSONDecoder().decode(SettingsSnapshot.self, from: encoded)
        let target = try scratchSettings()
        snapshot.apply(to: target)

        #expect(target.defaultLawID == FederalFOIA.lawID)
        #expect(target.importMappingPresetsData == source.importMappingPresetsData)
        #expect(target.sampleDataBatchID == source.sampleDataBatchID)
    }

    @Test("Printing settings, logo included, round-trip through a backup, and an older backup leaves them alone")
    func printingRoundTrip() throws {
        let source = try scratchSettings()
        var profile = source.printProfile
        profile.logoData = Data([137, 80, 78, 71])
        profile.confidentiality = .privileged
        profile.batesEnabled = true
        profile.batesPrefix = "ZZ-"
        source.printProfile = profile

        let encoded = try JSONEncoder().encode(SettingsSnapshot.capture(from: source))
        let target = try scratchSettings()
        try JSONDecoder().decode(SettingsSnapshot.self, from: encoded).apply(to: target)
        #expect(target.printProfile == source.printProfile)

        let older = try JSONDecoder().decode(SettingsSnapshot.self, from: Data(#"{"requesterName":"Pat Example"}"#.utf8))
        older.apply(to: target)
        #expect(target.printProfile.batesPrefix == "ZZ-")
    }

    @Test("A backup from before these were carried keeps the usual law and import columns, and forgets the sample library it replaces")
    func olderBackupLeavesNewerPreferences() throws {
        let target = try scratchSettings()
        target.defaultLawID = FederalFOIA.lawID
        target.importMappingPresetsData = Data("kept".utf8)
        target.sampleDataBatchID = "6F1E0C0A-0000-4000-8000-000000000001"

        let snapshot = try JSONDecoder().decode(SettingsSnapshot.self, from: Data(#"{"requesterName":"Pat Example"}"#.utf8))
        snapshot.apply(to: target)

        #expect(target.requesterName == "Pat Example")
        #expect(target.defaultLawID == FederalFOIA.lawID)
        #expect(target.importMappingPresetsData == Data("kept".utf8))
        // The restored library has no sample batch by that id.
        #expect(target.sampleDataBatchID.isEmpty)
    }

    // MARK: Limits

    @Test("Assistants can set the same reminder lead time the Settings window can")
    func leadDaysRangeIsShared() throws {
        let field = try #require(AssistantSettingField.field(named: "due_soon_lead_days"))
        let range = AppSettings.dueSoonLeadDayRange
        #expect(range == 1...14)
        #expect(throws: Never.self) { try field.validate(String(range.upperBound)) }
        #expect(throws: Never.self) { try field.validate(String(range.lowerBound)) }
        #expect(throws: (any Error).self) { try field.validate(String(range.upperBound + 1)) }
        #expect(throws: (any Error).self) { try field.validate(String(range.lowerBound - 1)) }
    }

    // MARK: Backup freshness

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? .distantPast
    }

    @Test("No backup yet is said plainly")
    func neverBackedUp() {
        let freshness = BackupFreshness(lastBackup: nil, now: date(2026, 12, 2), calendar: calendar)
        #expect(freshness == .never)
        #expect(freshness.warning == "You haven’t backed up yet.")
    }

    @Test("A recent backup needs no warning, and days are calendar days, not 24-hour spans")
    func recentBackup() {
        // 11 PM yesterday to 1 AM today is one calendar day, two hours apart.
        let freshness = BackupFreshness(lastBackup: date(2026, 12, 1, hour: 23), now: date(2026, 12, 2, hour: 1), calendar: calendar)
        #expect(freshness == .recent(days: 1))
        #expect(freshness.warning == nil)
        #expect(BackupFreshness(lastBackup: date(2026, 11, 3), now: date(2026, 12, 2), calendar: calendar) == .recent(days: 29))
    }

    @Test("A backup thirty days old or older gets a warning with the day count")
    func staleBackup() {
        let freshness = BackupFreshness(lastBackup: date(2026, 11, 2, hour: 23), now: date(2026, 12, 2, hour: 1), calendar: calendar)
        #expect(freshness == .stale(days: 30))
        #expect(freshness.warning == "Your last backup was 30 days ago.")
    }

    @Test("A backup stamped in the future (clock changed) counts as today")
    func futureBackup() {
        #expect(BackupFreshness(lastBackup: date(2026, 12, 5), now: date(2026, 12, 2), calendar: calendar) == .recent(days: 0))
    }
}
