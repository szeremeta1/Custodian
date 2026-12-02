//
//  CustodianApp.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  App entry point: builds the composition root once and injects it,
//  alongside window navigation state, into the scene tree.
//

import AppIntents
import AppKit
import SwiftData
import SwiftUI

@main
struct CustodianApp: App {
    @State private var environment: AppEnvironment
    @State private var appState = AppState()
    /// Covers open sheets while the app is locked; nil under tests.
    @State private var lockCurtain: LockCurtain?
    /// Files dropped on the Dock icon or opened with Custodian.
    @NSApplicationDelegateAdaptor private var appDelegate: CustodianAppDelegate
    /// Answers notification clicks and their Snooze actions. Nil in the
    /// test host and the demo library, which schedule nothing.
    private let notificationResponder: NotificationResponder?
    /// Keeps the Dock badge and the menu bar glance current. Nil in the
    /// test host, which never badges the Dock of the Mac it runs on.
    private let glanceCoordinator: GlanceCoordinator?

    init() {
        #if DEBUG
        // `-demoData`: an in-memory library of invented records for
        // screenshots and UI work; the real library is never opened.
        if DemoLibrary.isRequested {
            let environment = DemoLibrary.makeEnvironment()
            let appState = AppState()
            _environment = State(initialValue: environment)
            _appState = State(initialValue: appState)
            DemoLibrary.applyLaunchNavigation(to: appState, environment: environment)
            environment.assistants.approver = AssistantApprovalPresenter()
            notificationResponder = nil
            glanceCoordinator = nil
            let curtain = LockCurtain(environment: environment)
            curtain.start()
            _lockCurtain = State(initialValue: curtain)
            return
        }
        #endif
        // Under XCTest the app is only a host for the test bundle: it must
        // never open (or migrate) a real library, nor write real defaults.
        if AppEnvironment.isHostingTests {
            // A test host never comes to the front or shows its window
            // over whatever the person running the tests is doing.
            NSApplication.shared.setActivationPolicy(.prohibited)
        }
        let environment = AppEnvironment.isHostingTests ? AppEnvironment.testHost() : AppEnvironment.live()
        let appState = AppState()
        if AppEnvironment.isHostingTests {
            notificationResponder = nil
            glanceCoordinator = nil
        } else {
            // Asks the user about each change in "approve changes" mode.
            environment.assistants.approver = AssistantApprovalPresenter()
            let responder = NotificationResponder(environment: environment, appState: appState)
            responder.install()
            notificationResponder = responder
            let coordinator = GlanceCoordinator(environment: environment)
            coordinator.start()
            glanceCoordinator = coordinator
            // Lock on sleep, screen lock and idle; cover sheets while locked.
            environment.appLock.startMonitoring()
            let curtain = LockCurtain(environment: environment)
            curtain.start()
            _lockCurtain = State(initialValue: curtain)
        }
        _environment = State(initialValue: environment)
        _appState = State(initialValue: appState)
        // The Shortcuts action imports through the same environment.
        AppDependencyManager.shared.add(dependency: environment)
    }

    private var menuBarItemIsInserted: Binding<Bool> {
        Binding(
            get: { MenuBarGlance.isAvailable && environment.settings.showMenuBarItem },
            set: { environment.settings.showMenuBarItem = $0 }
        )
    }

    var body: some Scene {
        // One main window, like Music and Photos: AppState holds a single
        // window's navigation, so a second window or tab would mirror the
        // first and present its sheets twice.
        Window("Custodian", id: MainWindow.sceneID) {
            RootView()
                .environment(environment)
                .environment(appState)
                .onAppear { appDelegate.deliverOpenedFiles(to: appState) }
                .onChange(of: environment.settings.appearance, initial: true) { _, appearance in
                    appearance.apply(to: NSApplication.shared)
                }
                .frame(minWidth: 1080, minHeight: 660)
        }
        .modelContainer(environment.modelContainer)
        .defaultSize(width: 1280, height: 800)
        .commands {
            // Standard View menu items: Show/Hide Sidebar (⌃⌘S), toolbar
            // customization, and Show/Hide Inspector (⌃⌘I).
            SidebarCommands()
            ToolbarCommands()
            InspectorCommands()
            AppCommands(appState: appState, appLock: environment.appLock, updates: environment.updates)
        }

        // File → Import History: every import, with Revert.
        Window("Import History", id: ImportHistoryView.windowID) {
            ImportHistoryView()
                .appLockGate()
                .environment(environment)
        }
        .modelContainer(environment.modelContainer)
        .defaultSize(width: 640, height: 480)

        // Window → Assistant Activity: what AI assistants did, with Undo.
        Window("Assistant Activity", id: AssistantActivityView.windowID) {
            AssistantActivityView()
                .environment(environment)
        }
        .modelContainer(environment.modelContainer)
        .defaultSize(width: 820, height: 560)

        // What's overdue and due this week, from the menu bar. Dragging
        // the item out of the menu bar turns the setting off.
        MenuBarExtra(isInserted: menuBarItemIsInserted) {
            MenuBarGlanceMenu()
                .environment(environment)
                .environment(appState)
        } label: {
            MenuBarGlanceLabel()
                .environment(environment)
        }
        .modelContainer(environment.modelContainer)

        Settings {
            SettingsView()
                .environment(environment)
                .environment(appState)
                // Applies here too, so a change made with the main window
                // closed takes effect at once.
                .onChange(of: environment.settings.appearance) { _, appearance in
                    appearance.apply(to: NSApplication.shared)
                }
        }
        .modelContainer(environment.modelContainer)
    }
}
