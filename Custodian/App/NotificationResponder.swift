//
//  NotificationResponder.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What happens when a Custodian notification is clicked: the request it
//  is about opens in the main window, and a Snooze action on a follow-up
//  reminder snoozes that follow-up without opening anything. Also lets
//  reminders appear while Custodian is the app in front.
//

import AppKit
import SwiftData
import UserNotifications

final class NotificationResponder: NSObject, UNUserNotificationCenterDelegate {
    private let environment: AppEnvironment
    private let appState: AppState

    init(environment: AppEnvironment, appState: AppState) {
        self.environment = environment
        self.appState = appState
        super.init()
    }

    /// Must run before the app finishes launching, so a click that
    /// launched Custodian is delivered. The center holds this weakly.
    func install() {
        UNUserNotificationCenter.current().delegate = self
    }

    /// Carries out one response: a Snooze action, or a click on the
    /// notification itself (`snooze` nil, `opens` true).
    func respond(requestUID: UUID?, snooze: FollowUpSnooze?, opens: Bool) {
        let context = environment.modelContainer.mainContext
        let request = requestUID.flatMap { context.request(withUID: $0) }
        if let snooze {
            if let request {
                environment.workflow.snoozeFollowUp(request, for: snooze, context: context)
            }
            return
        }
        guard opens else { return }
        if let request {
            appState.open(request)
        }
        MainWindow.bringForward()
    }

    // MARK: UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        // Only values cross to the main actor; the response stays here.
        let action = response.actionIdentifier
        let userInfo = response.notification.request.content.userInfo
        let requestUID = (userInfo[NotificationPlan.requestUIDKey] as? String).flatMap(UUID.init(uuidString:))
        let snooze = NotificationPlan.snooze(forActionIdentifier: action)
        let opens = action == UNNotificationDefaultActionIdentifier
        Task { @MainActor in
            self.respond(requestUID: requestUID, snooze: snooze, opens: opens)
        }
        completionHandler()
    }
}

/// The one main window, reached from outside any view (a notification
/// click has no `openWindow`).
enum MainWindow {
    static let sceneID = "main"

    /// Brings Custodian and its main window to the front.
    static func bringForward() {
        NSApplication.shared.activate()
        let window = NSApplication.shared.windows.first { $0.identifier?.rawValue.hasPrefix(sceneID) == true }
        window?.makeKeyAndOrderFront(nil)
    }
}
