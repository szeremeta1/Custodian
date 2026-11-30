//
//  VesperPlumbing.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A hidden switch for the author's own copy. The records-register sync,
//  the Hub folder and corrections files were built to feed one person's
//  library from his own tooling; they mean nothing to anyone else, so they
//  are off, and invisible, unless this UserDefaults flag is set:
//
//      defaults write aszeremeta.CustodianApp VesperPlumbing -bool YES
//
//  There is deliberately no setting for it anywhere in the app.
//

import Foundation

nonisolated enum VesperPlumbing {
    static let defaultsKey = "VesperPlumbing"

    /// True only when the flag has been written to the given defaults.
    static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: defaultsKey)
    }
}
