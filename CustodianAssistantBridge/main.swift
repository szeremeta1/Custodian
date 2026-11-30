//
//  main.swift
//  custodian-mcp
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The command-line helper AI assistants launch to reach Custodian:
//
//      /Applications/Custodian.app/Contents/MacOS/custodian-mcp
//
//  It speaks MCP over stdio (one JSON-RPC message per line) with the
//  assistant and passes each message, unchanged, to the running app over
//  the App Group port (see AssistantWire). The app does all the work and
//  all the checking. The helper only:
//
//  - opens Custodian in the background if it isn't running;
//  - uploads a file named by its path (attach_file, file_correspondence,
//    bulk_attach, the imports) to the app in chunks and passes its
//    upload_id instead, because the sandboxed app can't open a path the
//    user never chose (the helper runs with the assistant's own access);
//  - answers on its own, explaining why, when Custodian can't be reached
//    or assistant access is off, so the assistant can tell the user.
//
//  It never opens the library itself, so there is only ever one writer.
//

import AppKit
import Foundation
import Synchronization

let usage = """
custodian-mcp: lets AI assistants use Custodian (Model Context Protocol, stdio).

Assistants start it themselves; add it to yours as a local (stdio) server:
  claude mcp add custodian -- \(CommandLine.arguments.first ?? "custodian-mcp")

Turn access on first in Custodian → Settings → Assistants.
"""

if CommandLine.arguments.contains("--help") || CommandLine.arguments.contains("-h") {
    print(usage)
    exit(0)
}

let bridge = Bridge()
let inFlight = DispatchGroup()
while let line = readLine(strippingNewline: true) {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty else { continue }
    let data = Data(trimmed.utf8)
    // initialize first, on its own; the rest can overlap (a change waiting
    // for the user's approval mustn't hold up reads).
    if Bridge.isInitialize(data) {
        inFlight.wait()
        bridge.handle(data)
        continue
    }
    inFlight.enter()
    DispatchQueue.global(qos: .userInitiated).async {
        bridge.handle(data)
        inFlight.leave()
    }
}
// The assistant closed stdin: finish what's in flight, then quit.
inFlight.wait()
bridge.flush()
