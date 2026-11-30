//
//  ClockPause.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A stretch of time when a request's statutory clock was stopped: an
//  OPRA custodian waiting on a certification the requester must supply
//  (Moore v. Old Bridge), or a FOIA agency tolling once for information
//  or to clarify fees. While a pause is open no deadline runs; when it
//  ends, the business days it covered push the due dates out (V7).
//

import Foundation
import SwiftData

@Model
final class ClockPause {
    var uid: UUID = UUID()
    /// The day the clock stopped.
    var startedOn: Date = Date.now
    /// The day it started again; nil while it's still stopped.
    var endedOn: Date?
    /// Why it stopped, in the user's words.
    var reason: String = ""
    /// The business days the due dates moved when the clock restarted.
    var businessDaysAdded: Int = 0
    var createdAt: Date = Date.now

    var request: RecordsRequest?

    init(startedOn: Date = .now, reason: String = "") {
        self.startedOn = startedOn
        self.reason = reason
    }
}

extension ClockPause {
    var isOpen: Bool { endedOn == nil }
}
