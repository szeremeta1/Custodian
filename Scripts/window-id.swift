// Prints the window number of the largest normal on-screen window owned
// by a process, for `screencapture -l`. Usage: swift window-id.swift <pid>
// [title] (or compile it once with swiftc); with a title, only windows
// whose title contains it count. Exits 1 when there is no such window.
// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

guard (2...3).contains(CommandLine.arguments.count), let pid = Int(CommandLine.arguments[1]) else {
    FileHandle.standardError.write(Data("usage: window-id <pid> [title]\n".utf8))
    exit(2)
}
let title = CommandLine.arguments.count == 3 ? CommandLine.arguments[2] : nil

let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
    as? [[String: Any]] ?? []

let candidates = windows.compactMap { info -> (id: Int, area: Double)? in
    guard (info[kCGWindowOwnerPID as String] as? Int) == pid,
          // 0 is the normal level; -1 is where -demoBackground keeps windows.
          [0, -1].contains(info[kCGWindowLayer as String] as? Int),
          let number = info[kCGWindowNumber as String] as? Int,
          title.map({ ((info[kCGWindowName as String] as? String) ?? "").contains($0) }) ?? true,
          let bounds = info[kCGWindowBounds as String] as? [String: Double] else { return nil }
    return (number, (bounds["Width"] ?? 0) * (bounds["Height"] ?? 0))
}

guard let largest = candidates.max(by: { $0.area < $1.area }) else { exit(1) }
print(largest.id)
