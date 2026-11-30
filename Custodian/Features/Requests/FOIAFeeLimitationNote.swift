//
//  FOIAFeeLimitationNote.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A one-line warning, shown where fees are recorded, when a late FOIA
//  agency may no longer charge them (5 U.S.C. § 552(a)(4)(A)(viii)). The
//  judgment comes from the deadline engine; this view only shows it.
//

import SwiftUI

struct FOIAFeeLimitationNote: View {
    @Environment(AppEnvironment.self) private var environment

    let request: RecordsRequest

    var body: some View {
        if let message = environment.deadlineEngine.foiaFeeLimitation(for: request).message {
            Label {
                Text(message)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.shield")
                    .symbolRenderingMode(.hierarchical)
            }
            .font(.caption)
            .foregroundStyle(.orange)
            .accessibilityElement(children: .combine)
        }
    }
}
