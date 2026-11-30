//
//  SecurityService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  App lock backed by LocalAuthentication: Touch ID with automatic
//  fallback to the account password. Data-at-rest protection comes from
//  the app sandbox plus FileVault; the lock gate keeps the UI (and
//  everything visible through it) behind the device owner's identity.
//

import Foundation
import LocalAuthentication
import OSLog

@MainActor
@Observable
final class AppLockService {
    private let settings: AppSettings
    private let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "AppLock")

    /// When true, `LockScreenView` covers the entire window.
    private(set) var isLocked = false
    private(set) var isAuthenticating = false
    private(set) var lastError: String?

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
        guard settings.appLockEnabled else { return }
        isLocked = true
    }

    func unlock() async {
        guard isLocked, !isAuthenticating else { return }
        isAuthenticating = true
        lastError = nil
        defer { isAuthenticating = false }

        let context = LAContext()
        context.localizedReason = "unlock Custodian"
        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "unlock Custodian"
            )
            if success {
                isLocked = false
            }
        } catch {
            logger.info("Unlock attempt failed: \(error.localizedDescription)")
            lastError = error.localizedDescription
        }
    }
}
