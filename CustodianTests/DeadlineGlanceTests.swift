//
//  DeadlineGlanceTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Dock badge and the menu bar item show a copy of the deadline
//  agenda. Their numbers must be the dashboard's numbers, and they must
//  move when the library does.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

private func makeTestEnvironment() -> AppEnvironment {
    let suite = "CustodianTests-\(UUID().uuidString)"
    let store = UserDefaults(suiteName: suite) ?? .standard
    let settings = AppSettings(store: store)
    settings.notificationsEnabled = false
    return AppEnvironment(
        settings: settings,
        modelContainer: PersistenceController.makeInMemoryContainer(),
        attachmentStore: .makeEphemeral(),
        defaults: store
    )
}

private func day(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
    try #require(Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 10)))
}

@Suite("Dock badge and menu bar glance")
@MainActor
struct DeadlineGlanceTests {
    /// Sunday, November 29, 2026.
    private func today() throws -> Date { try day(2026, 11, 29) }

    private func submittedRequest(
        _ title: String,
        on date: Date,
        lawID: String = NewJerseyOPRA.lawID,
        in environment: AppEnvironment
    ) -> RecordsRequest {
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: title, in: nil, agency: nil, context: context)
        request.lawID = lawID
        environment.workflow.markSubmitted(request, on: date, method: .email, context: context)
        return request
    }

    /// Three overdue, one due this week, one further out, one answered,
    /// one draft and one overdue but archived.
    private func library(in environment: AppEnvironment) throws -> [RecordsRequest] {
        let context = environment.modelContainer.mainContext
        let finished = submittedRequest("Answered", on: try day(2026, 1, 5), in: environment)
        environment.workflow.recordResponse(finished, outcome: .complete, summary: "", on: try day(2026, 1, 9), context: context)
        let archived = submittedRequest("Late but archived", on: try day(2026, 9, 1), in: environment)
        environment.workflow.archive([archived], context: context)
        return [
            submittedRequest("OPRA, months late", on: try day(2026, 7, 3), in: environment),
            submittedRequest("OPRA, weeks late", on: try day(2026, 10, 1), in: environment),
            submittedRequest("FOIA, years late", on: try day(2024, 6, 3), lawID: FederalFOIA.lawID, in: environment),
            submittedRequest("OPRA, due Dec 4", on: try day(2026, 11, 24), in: environment),
            submittedRequest("FOIA, not yet due", on: try day(2026, 11, 20), lawID: FederalFOIA.lawID, in: environment),
            finished,
            archived,
            environment.workflow.createRequest(title: "Draft", in: nil, agency: nil, context: context),
        ]
    }

    // MARK: One set of numbers

    @Test("The glance's counts are the dashboard's, the agenda's and the list filters'")
    func countsAgreeEverywhere() throws {
        let environment = makeTestEnvironment()
        let now = try today()
        let all = try library(in: environment)

        let agenda = environment.agenda.agenda(for: all, asOf: now)
        let metrics = DashboardMetrics(requests: all, statusCatalog: environment.statusCatalog, agenda: agenda, now: now)
        environment.glance.refresh(context: environment.modelContainer.mainContext, asOf: now)
        let glance = environment.glance.glance

        #expect(glance.overdue.count == 3)
        #expect(glance.overdue.map(\.id) == metrics.overdue.map(\.uid))
        #expect(glance.dueThisWeek.map(\.id) == metrics.dueThisWeek.map(\.uid))
        #expect(glance.dueThisWeek.map(\.title) == ["OPRA, due Dec 4"])
        #expect(glance.followUpsDue.map(\.id) == agenda.followUpsDue.map(\.id))
        #expect(Set(glance.followUpsDue.map(\.id)) == Set(all.filter { environment.agenda.isFollowUpDue($0, asOf: now) }.map(\.uid)))
        #expect(!glance.overdue.contains { $0.title == "Late but archived" })
    }

    @Test("An overdue item's lateness is the number on its badge")
    func latenessMatchesBadge() throws {
        let environment = makeTestEnvironment()
        let now = try today()
        let request = submittedRequest("OPRA, weeks late", on: try day(2026, 10, 1), in: environment)

        let glance = DeadlineGlance(agenda: environment.agenda.agenda(for: [request], asOf: now))
        let item = try #require(glance.overdue.first)
        guard case .overdue(let badgeDays) = environment.agenda.assessment(for: request, asOf: now).phase else {
            Issue.record("Expected the request to be overdue")
            return
        }
        #expect(item.businessDaysLate == badgeDays)
        #expect(item.lateText == "\(badgeDays) business days late")
        #expect(item.date == request.effectiveDueDate)
    }

    // MARK: The Dock badge

    @Test("The Dock badge counts what its setting says, and disappears at zero")
    func badgeLabel() {
        func items(_ count: Int) -> [GlanceItem] {
            (0..<count).map { GlanceItem(id: UUID(), title: "Request \($0)", agencyName: "", date: .now) }
        }
        let glance = DeadlineGlance(overdue: items(12), dueThisWeek: items(4), followUpsDue: items(3))

        #expect(glance.badgeLabel(for: .overdue) == "12")
        #expect(glance.badgeLabel(for: .followUps) == "3")
        #expect(glance.badgeLabel(for: .off) == nil)
        #expect(DeadlineGlance.empty.badgeLabel(for: .overdue) == nil)
        #expect(DeadlineGlance.empty.badgeLabel(for: .followUps) == nil)
    }

    @Test("Snoozing a follow-up lowers the follow-up badge and leaves the overdue badge alone")
    func snoozeMovesTheFollowUpBadge() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try today()
        let all = try library(in: environment)
        let late = try #require(all.first { $0.title == "OPRA, weeks late" })
        environment.glance.refresh(context: context, asOf: now)
        let before = environment.glance.glance

        environment.workflow.snoozeFollowUp(late, for: .oneWeek, asOf: now, context: context)
        environment.glance.refresh(context: context, asOf: now)
        let after = environment.glance.glance

        #expect(after.count(for: .followUps) == before.count(for: .followUps) - 1)
        #expect(after.count(for: .overdue) == before.count(for: .overdue))
        #expect(!after.followUpsDue.contains { $0.id == late.uid })
    }

    @Test("A change to the library reaches the glance without anyone asking")
    func workflowRefreshesTheGlance() async throws {
        let environment = makeTestEnvironment()
        #expect(environment.glance.glance.isEmpty)

        // Filed long ago: overdue the moment it is marked submitted.
        _ = submittedRequest("OPRA, long overdue", on: try day(2024, 6, 3), in: environment)
        for _ in 0..<50 where environment.glance.glance.isEmpty {
            await Task.yield()
        }

        #expect(environment.glance.glance.overdue.map(\.title) == ["OPRA, long overdue"])
    }

    @Test("A refresh still waiting when its library goes away finishes safely")
    func pendingRefreshOutlivesTheLibrary() async throws {
        let glance: DeadlineGlanceService
        do {
            let environment = makeTestEnvironment()
            glance = environment.glance
            _ = submittedRequest("OPRA, long overdue", on: try day(2024, 6, 3), in: environment)
        }
        for _ in 0..<50 where glance.glance.isEmpty {
            await Task.yield()
        }

        #expect(glance.glance.overdue.map(\.title) == ["OPRA, long overdue"])
    }

    // MARK: Text

    @Test("The summary says what is there, and says so when nothing is")
    func summary() {
        func items(_ count: Int) -> [GlanceItem] {
            (0..<count).map { GlanceItem(id: UUID(), title: "Request \($0)", agencyName: "", date: .now) }
        }
        #expect(DeadlineGlance.empty.summary == "Nothing overdue or due this week")
        #expect(DeadlineGlance(overdue: items(3), dueThisWeek: items(4), followUpsDue: items(1)).summary
            == "3 overdue · 4 due this week · 1 follow-up due")
        #expect(DeadlineGlance(followUpsDue: items(2)).summary == "2 follow-ups due")
    }

    @Test("A long title is cut for the menu, a short one is left alone")
    func menuTitle() {
        let short = GlanceItem(id: UUID(), title: "Body camera footage", agencyName: "", date: .now)
        let long = GlanceItem(id: UUID(), title: String(repeating: "Payroll records ", count: 10), agencyName: "", date: .now)
        let blank = GlanceItem(id: UUID(), title: "  ", agencyName: "", date: .now)

        #expect(short.menuTitle == "Body camera footage")
        #expect(long.menuTitle.count <= 60)
        #expect(long.menuTitle.hasSuffix("…"))
        #expect(blank.menuTitle == "Untitled Request")
    }

    @Test("Lateness reads in business days, and only when late")
    func lateText() {
        func item(_ days: Int?) -> GlanceItem {
            GlanceItem(id: UUID(), title: "Request", agencyName: "", date: .now, businessDaysLate: days)
        }
        #expect(item(1).lateText == "1 business day late")
        #expect(item(14).lateText == "14 business days late")
        #expect(item(0).lateText == nil)
        #expect(item(nil).lateText == nil)
    }

    // MARK: Settings

    private func scratchSettings() throws -> AppSettings {
        AppSettings(store: try #require(UserDefaults(suiteName: "GlanceTests-\(UUID().uuidString)")))
    }

    @Test("Out of the box: follow-up reminders on, the badge counts overdue, the menu bar item shows")
    func defaults() throws {
        let settings = try scratchSettings()
        #expect(settings.notifyFollowUp)
        #expect(settings.dockBadgeMode == .overdue)
        #expect(settings.showMenuBarItem)
    }

    @Test("A badge setting this build doesn't know counts overdue")
    func unknownBadgeMode() throws {
        let settings = try scratchSettings()
        settings.dockBadgeModeRaw = "something-newer"
        #expect(settings.dockBadgeMode == .overdue)
    }

    @Test("The new settings are remembered between launches")
    func settingsPersist() throws {
        let store = try #require(UserDefaults(suiteName: "GlanceTests-\(UUID().uuidString)"))
        let settings = AppSettings(store: store)
        settings.notifyFollowUp = false
        settings.dockBadgeMode = .followUps
        settings.showMenuBarItem = false

        let reopened = AppSettings(store: store)
        #expect(!reopened.notifyFollowUp)
        #expect(reopened.dockBadgeMode == .followUps)
        #expect(!reopened.showMenuBarItem)
    }

    @Test("The new settings round-trip through a backup")
    func settingsRoundTripThroughBackup() throws {
        let source = try scratchSettings()
        source.notifyFollowUp = false
        source.dockBadgeMode = .followUps
        source.showMenuBarItem = false

        let encoded = try JSONEncoder().encode(SettingsSnapshot.capture(from: source))
        let snapshot = try JSONDecoder().decode(SettingsSnapshot.self, from: encoded)
        let target = try scratchSettings()
        snapshot.apply(to: target)

        #expect(!target.notifyFollowUp)
        #expect(target.dockBadgeMode == .followUps)
        #expect(!target.showMenuBarItem)
    }

    @Test("A backup from before these settings existed leaves them as they are")
    func olderBackupLeavesNewSettings() throws {
        let target = try scratchSettings()
        target.notifyFollowUp = false
        target.dockBadgeMode = .off
        target.showMenuBarItem = false

        let snapshot = try JSONDecoder().decode(SettingsSnapshot.self, from: Data(#"{"requesterName":"Pat Example"}"#.utf8))
        snapshot.apply(to: target)

        #expect(!target.notifyFollowUp)
        #expect(target.dockBadgeMode == .off)
        #expect(!target.showMenuBarItem)
    }

    @Test("Settings search finds the new controls")
    func settingsSearch() {
        #expect(SettingsPane.groups(matching: "dock badge").flatMap { $0 } == [.notifications])
        #expect(SettingsPane.groups(matching: "snooze").flatMap { $0 } == [.notifications])
        #expect(SettingsPane.groups(matching: "follow-up").flatMap { $0 } == [.notifications])
        #expect(SettingsPane.groups(matching: "menu bar").flatMap { $0 } == [.general])
    }

    @Test("Assistants can read and change the same three settings")
    func assistantSettings() throws {
        let settings = try scratchSettings()
        let fields = Dictionary(uniqueKeysWithValues: AssistantSettingField.all.map { ($0.name, $0) })

        let followUp = try #require(fields["notify_follow_up"])
        followUp.assign(settings, "false")
        #expect(!settings.notifyFollowUp)

        let badge = try #require(fields["dock_badge"])
        badge.assign(settings, DockBadgeMode.followUps.rawValue)
        #expect(settings.dockBadgeMode == .followUps)
        #expect(badge.read(settings) == "follow-ups")

        let menuBar = try #require(fields["menu_bar_item"])
        menuBar.assign(settings, "false")
        #expect(!settings.showMenuBarItem)
    }
}
