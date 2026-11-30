// Prints the window number of the largest normal on-screen window owned
// by a process, for `screencapture -l`. Usage: swift window-id.swift <pid>
// [title] [--front] (or compile it once with swiftc); with a title, only
// windows whose title contains it count. With --front it picks the
// frontmost such window instead, which is a sheet when one is open.
// Exits 1 when there is no such window.
// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

var arguments = Array(CommandLine.arguments.dropFirst())
let wantsFront = arguments.last == "--front"
if wantsFront { arguments.removeLast() }
guard (1...2).contains(arguments.count), let pid = Int(arguments[0]) else {
    FileHandle.standardError.write(Data("usage: window-id <pid> [title] [--front]\n".utf8))
    exit(2)
}
let title = arguments.count == 2 ? arguments[1] : nil

let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
    as? [[String: Any]] ?? []

let candidates = windows.compactMap { info -> (id: Int, bounds: [String: Double])? in
    guard (info[kCGWindowOwnerPID as String] as? Int) == pid,
          (info[kCGWindowLayer as String] as? Int) == 0,
          let number = info[kCGWindowNumber as String] as? Int,
          title.map({ ((info[kCGWindowName as String] as? String) ?? "").contains($0) }) ?? true,
          let bounds = info[kCGWindowBounds as String] as? [String: Double] else { return nil }
    return (number, bounds)
}

func area(_ bounds: [String: Double]) -> Double { (bounds["Width"] ?? 0) * (bounds["Height"] ?? 0) }

// The list runs front to back.
let chosen = wantsFront ? candidates.first : candidates.max { area($0.bounds) < area($1.bounds) }
guard let chosen else { exit(1) }
print(chosen.id)
