//
//  DayClock.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Deadline views compute "today" when they draw, but SwiftUI only
//  redraws when data changes. Left open overnight, a dashboard would keep
//  saying "Due today" about yesterday. This keeps a `now` that moves at
//  midnight, on clock or time-zone changes, and when the app comes back
//  to the front (after sleep, say).
//

import AppKit
import Combine
import SwiftUI

private struct DayClockModifier: ViewModifier {
    @Binding var now: Date

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                now = .now
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemClockDidChange).receive(on: RunLoop.main)) { _ in
                now = .now
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: RunLoop.main)) { _ in
                now = .now
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                now = .now
            }
    }
}

extension View {
    /// Keeps `now` current across midnight, clock changes and wake.
    func tracksCurrentDay(_ now: Binding<Date>) -> some View {
        modifier(DayClockModifier(now: now))
    }
}
