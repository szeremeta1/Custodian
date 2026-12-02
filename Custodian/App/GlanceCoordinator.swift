//
//  GlanceCoordinator.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Puts the glance's count on the Dock icon, and keeps the glance right
//  as time passes: a request becomes overdue at midnight without anyone
//  touching the library, so the glance is rebuilt when the day changes,
//  the clock or time zone changes, and when Custodian comes back to the
//  front (after sleep, say).
//

import AppKit
import SwiftData

final class GlanceCoordinator {
    private let environment: AppEnvironment
    private var observers: [any NSObjectProtocol] = []

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    func start() {
        showBadge()
        let names: [Notification.Name] = [
            .NSCalendarDayChanged,
            .NSSystemClockDidChange,
            .NSSystemTimeZoneDidChange,
            NSApplication.didBecomeActiveNotification,
        ]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        }
    }

    private func refresh() {
        environment.glance.refresh(context: environment.modelContainer.mainContext)
    }

    /// Sets the Dock badge now, and again whenever the glance or the
    /// badge setting changes.
    private func showBadge() {
        withObservationTracking {
            let label = environment.glance.glance.badgeLabel(for: environment.settings.dockBadgeMode)
            NSApplication.shared.dockTile.badgeLabel = label
        } onChange: { [weak self] in
            Task { @MainActor in self?.showBadge() }
        }
    }
}
