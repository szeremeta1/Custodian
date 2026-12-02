//
//  SecurityService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  App lock backed by LocalAuthentication: Touch ID with automatic
//  fallback to the account password. Data-at-rest protection comes from
//  the app sandbox plus FileVault; the lock gate keeps the UI (and
//  everything visible through it) behind the device owner's identity.
//  The app locks at launch, on demand, and by itself when the Mac sleeps,
//  the screen locks or the Mac sits unused (Settings → Privacy & Security).
//

import AppKit
import CoreGraphics
import Foundation
import LocalAuthentication
import OSLog

/// When the lock engages on its own. Pure, so the rules are unit-tested
/// without a clock or a sleeping Mac.
nonisolated enum AppLockPolicy {
    /// The idle times Settings offers, in minutes. 0 means never.
    static let idleChoices = [1, 5, 15, 30, 60, 0]
    static let defaultIdleMinutes = 15

    /// Whether the Mac has sat unused long enough to lock.
    static func shouldLockForIdle(idleSeconds: TimeInterval, idleMinutes: Int) -> Bool {
        guard idleMinutes > 0 else { return false }
        return idleSeconds >= TimeInterval(idleMinutes * 60)
    }
}

@MainActor
@Observable
final class AppLockService {
    private let settings: AppSettings
    private let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "AppLock")

    /// When true, `LockScreenView` covers every window.
    private(set) var isLocked = false
    private(set) var isAuthenticating = false
    private(set) var lastError: String?

    @ObservationIgnored private var observers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []
    @ObservationIgnored private var idleTimer: Timer?

    init(settings: AppSettings) {
        self.settings = settings
        isLocked = settings.appLockEnabled
    }

    /// Whether this Mac can evaluate the device-owner policy at all.
    static func biometryAvailable() -> Bool {
        var error: NSError?
        let context = LAContext()
        return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    func lock() {
        guard settings.appLockEnabled, !isLocked else { return }
        isLocked = true
        lastError = nil
    }

    func unlock() async {
        guard isLocked, !isAuthenticating else { return }
        isAuthenticating = true
        lastError = nil
        defer { isAuthenticating = false }

        do {
            if try await evaluate(reason: "unlock Custodian") {
                isLocked = false
            }
        } catch {
            logger.info("Unlock attempt failed: \(error.localizedDescription)")
            lastError = error.localizedDescription
        }
    }

    /// Asks for Touch ID or the account password before a change that
    /// weakens the lock (turning it off). False when the user cancels or
    /// fails; the caller leaves the setting as it was.
    func confirmIdentity(reason: String) async -> Bool {
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        defer { isAuthenticating = false }
        do {
            return try await evaluate(reason: reason)
        } catch {
            logger.info("Identity check failed: \(error.localizedDescription)")
            return false
        }
    }

    private func evaluate(reason: String) async throws -> Bool {
        let context = LAContext()
        context.localizedReason = reason
        return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
    }

    // MARK: Automatic locking

    /// Starts watching for the moments the app should lock itself: the Mac
    /// or its display going to sleep, the screen locking, another user
    /// switching in, and the Mac sitting unused. Called once by the app;
    /// never under tests.
    func startMonitoring() {
        guard observers.isEmpty else { return }
        let workspace = NSWorkspace.shared.notificationCenter
        let systemEvents: [(NotificationCenter, Notification.Name)] = [
            (workspace, NSWorkspace.willSleepNotification),
            (workspace, NSWorkspace.screensDidSleepNotification),
            (workspace, NSWorkspace.sessionDidResignActiveNotification),
            (DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsLocked")),
        ]
        for (center, name) in systemEvents {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.systemWentAway() }
            }
            observers.append((center, token))
        }
        let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.idleTimeChanged(to: Self.systemIdleSeconds()) }
        }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        idleTimer = timer
    }

    /// The Mac slept, its screen locked or the user switched away.
    func systemWentAway() {
        guard settings.autoLockOnSleep else { return }
        lock()
    }

    /// The Mac has been unused for `idleSeconds`.
    func idleTimeChanged(to idleSeconds: TimeInterval) {
        guard AppLockPolicy.shouldLockForIdle(idleSeconds: idleSeconds, idleMinutes: settings.autoLockIdleMinutes) else { return }
        lock()
    }

    /// Seconds since the last key press, click, scroll or pointer move
    /// anywhere on the Mac (not only in Custodian).
    static func systemIdleSeconds() -> TimeInterval {
        let inputs: [CGEventType] = [.keyDown, .flagsChanged, .mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel]
        return inputs
            .map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }
            .min() ?? 0
    }
}
