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
}
