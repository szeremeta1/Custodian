// Prints the window number of the largest normal on-screen window owned
// by a process, for `screencapture -l`. Usage: swift window-id.swift <pid>
// (or compile it once with swiftc). Exits 1 when the process has no window.
// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

guard CommandLine.arguments.count == 2, let pid = Int(CommandLine.arguments[1]) else {
    FileHandle.standardError.write(Data("usage: window-id <pid>\n".utf8))
    exit(2)
}

let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
    as? [[String: Any]] ?? []

let candidates = windows.compactMap { info -> (id: Int, area: Double)? in
    guard (info[kCGWindowOwnerPID as String] as? Int) == pid,
          (info[kCGWindowLayer as String] as? Int) == 0,
          let number = info[kCGWindowNumber as String] as? Int,
          let bounds = info[kCGWindowBounds as String] as? [String: Double] else { return nil }
    return (number, (bounds["Width"] ?? 0) * (bounds["Height"] ?? 0))
}

guard let largest = candidates.max(by: { $0.area < $1.area }) else { exit(1) }
print(largest.id)
