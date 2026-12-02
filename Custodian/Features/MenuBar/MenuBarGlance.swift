//
//  MenuBarGlance.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Custodian's menu bar item: what is overdue, what is due this week and
//  which follow-ups are due, without opening the main window. It reads
//  the glance (a copy of the deadline agenda), so its counts are the
//  dashboard's. A standard menu, like the ones next to it.
//

import SwiftData
import SwiftUI

/// The item itself: the Custodian mark, with the Dock badge's count
/// beside it when there is one.
struct MenuBarGlanceLabel: View {
    @Environment(AppEnvironment.self) private var environment

    private var count: Int {
        environment.glance.glance.count(for: environment.settings.dockBadgeMode)
    }

    var body: some View {
        if count > 0 {
            Label("\(count)", systemImage: MenuBarGlance.systemImage)
                .labelStyle(.titleAndIcon)
                .monospacedDigit()
                .accessibilityLabel("Custodian, \(count) \(environment.settings.dockBadgeMode == .followUps ? "follow-ups due" : "overdue")")
        } else {
            Image(systemName: MenuBarGlance.systemImage)
                .accessibilityLabel("Custodian")
        }
    }
}

enum MenuBarGlance {
    /// The records hall from the app icon.
    static let systemImage = "building.columns.fill"

    /// Requests listed per section before "Show All".
    static let rowLimit = 6

    /// The test host and the demo library never put an item in the menu
    /// bar of the Mac they run on.
    static var isAvailable: Bool {
        #if DEBUG
        if DemoLibrary.isRequested { return false }
        #endif
        return !AppEnvironment.isHostingTests
    }
}

struct MenuBarGlanceMenu: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        // Titles are the library: none of them shows through the lock.
        if environment.appLock.isLocked {
            Text("Custodian is locked")
        } else {
            let glance = environment.glance.glance
            Text(glance.summary)
            requestSection("Overdue", glance.overdue, showAll: .overdue) { item in
                [item.agencyName, item.lateText ?? ""]
            }
            requestSection("Due This Week", glance.dueThisWeek, showAll: .dueSoon) { item in
                [item.agencyName, dueText(item.date)]
            }
            followUpSection(glance.followUpsDue)
        }
        Divider()
        Button("Open Custodian") { showMainWindow() }
        SettingsLink {
            Text("Settings…")
        }
    }

    // MARK: Sections

    @ViewBuilder
    private func requestSection(
        _ title: String,
        _ items: [GlanceItem],
        showAll filter: RequestListFilter,
        detail: @escaping (GlanceItem) -> [String]
    ) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items.prefix(MenuBarGlance.rowLimit)) { item in
                    Button {
                        open(item)
                    } label: {
                        Text(item.menuTitle)
                        Text(subtitle(detail(item)))
                    }
                }
                showAllButton(count: items.count, filter: filter)
            }
        }
    }

    /// Follow-ups carry Snooze, so each is a submenu.
    @ViewBuilder
    private func followUpSection(_ items: [GlanceItem]) -> some View {
        if !items.isEmpty {
            Section("Follow-Ups Due") {
                ForEach(items.prefix(MenuBarGlance.rowLimit)) { item in
                    Menu {
                        Button("Open Request") { open(item) }
                        Section("Snooze Follow-Up") {
                            ForEach(FollowUpSnooze.allCases) { snooze in
                                Button(snooze.displayName) { self.snooze(item, for: snooze) }
                            }
                        }
                    } label: {
                        Text(item.menuTitle)
                        Text(subtitle([item.agencyName, item.lateText ?? "Follow up today"]))
                    }
                }
                showAllButton(count: items.count, filter: .followUpDue)
            }
        }
    }

    /// "Show All 14…" once a section is cut short.
    @ViewBuilder
    private func showAllButton(count: Int, filter: RequestListFilter) -> some View {
        if count > MenuBarGlance.rowLimit {
            let title = "Show All \(count)…"
            Button(title) { showList(filter) }
        }
    }

    // MARK: Text

    private func subtitle(_ parts: [String]) -> String {
        parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func dueText(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "Due today" }
        if Calendar.current.isDateInTomorrow(date) { return "Due tomorrow" }
        return "Due \(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))"
    }

    // MARK: Actions

    private func open(_ item: GlanceItem) {
        if let request = modelContext.request(withUID: item.id) {
            appState.open(request)
        }
        showMainWindow()
    }

    private func showList(_ filter: RequestListFilter) {
        appState.sidebarSelection = .allRequests
        appState.requestFilter = RequestFilter(show: filter)
        showMainWindow()
    }

    private func snooze(_ item: GlanceItem, for snooze: FollowUpSnooze) {
        guard let request = modelContext.request(withUID: item.id) else { return }
        environment.workflow.snoozeFollowUp(request, for: snooze, context: modelContext)
    }

    private func showMainWindow() {
        openWindow(id: MainWindow.sceneID)
        NSApplication.shared.activate()
    }
}
