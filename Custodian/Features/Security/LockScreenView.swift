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
            Rectangle()
                .fill(.regularMaterial)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 42, weight: .light))
                    .foregroundStyle(.secondary)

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
                .disabled(environment.appLock.isAuthenticating)

                if let error = environment.appLock.lastError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .task {
            // Offer authentication immediately on appearance.
            await environment.appLock.unlock()
        }
    }
}
