//
//  LockScreenView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Full-window gate shown while the app is locked. Content behind it is
//  fully obscured; unlocking goes through LocalAuthentication.
//

import SwiftUI

struct LockScreenView: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        ZStack {
            // Opaque, not a blur: nothing of the library shows through.
            Rectangle()
                .fill(.background)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Image(systemName: "lock.fill")
                    .font(.largeTitle)
                    .imageScale(.large)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)

                Text("Custodian Is Locked")
                    .font(.title2.weight(.semibold))

                Text("Your requests and documents are protected.")
                    .foregroundStyle(.secondary)

                Button {
                    Task { await environment.appLock.unlock() }
                } label: {
                    Label("Unlock with Touch ID", systemImage: "touchid")
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(environment.appLock.isAuthenticating)

                if let error = environment.appLock.lastError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            .padding()
        }
        .task {
            // Offer authentication at once when the user is looking at
            // Custodian (launch, Lock Now). When the app locked itself in
            // the background, wait for the button: a Touch ID prompt must
            // not appear over whatever else is on screen.
            if NSApplication.shared.isActive {
                await environment.appLock.unlock()
            }
        }
    }
}

// MARK: - The gate every window carries

/// Puts the lock screen over a window while the app is locked. The
/// window's own content stays alive underneath (so nothing typed is lost)
/// but is invisible, untouchable and hidden from VoiceOver, and the
/// window's toolbar goes away with it.
private struct AppLockGate: ViewModifier {
    @Environment(AppEnvironment.self) private var environment

    func body(content: Content) -> some View {
        let isLocked = environment.appLock.isLocked
        content
            .opacity(isLocked ? 0 : 1)
            .allowsHitTesting(!isLocked)
            .accessibilityHidden(isLocked)
            .toolbar(isLocked ? .hidden : .automatic, for: .windowToolbar)
            .overlay {
                if isLocked {
                    LockScreenView()
                }
            }
    }
}

extension View {
    /// Every window's root view carries this: a window without it would
    /// show the library while the app is locked.
    func appLockGate() -> some View {
        modifier(AppLockGate())
    }
}
