//
//  SecurityScopedAccess.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Keeps sandbox access to linked (referenced) files balanced. Every
//  start of security-scoped access must be matched by a stop, or macOS
//  keeps the grant alive and the app slowly runs out of them. Showing an
//  attachment resolves its file again and again, so access is opened at
//  most once per file here and closed when the attachment goes away.
//

import Foundation
import Synchronization

nonisolated final class SecurityScopedAccess: Sendable {
    private let open = Mutex<[String: URL]>([:])
    private let start: @Sendable (URL) -> Bool
    private let stop: @Sendable (URL) -> Void

    init(
        start: @escaping @Sendable (URL) -> Bool = { $0.startAccessingSecurityScopedResource() },
        stop: @escaping @Sendable (URL) -> Void = { $0.stopAccessingSecurityScopedResource() }
    ) {
        self.start = start
        self.stop = stop
    }

    private static func key(for url: URL) -> String {
        url.standardizedFileURL.path
    }

    /// Starts access to `url` unless it is already open.
    func begin(_ url: URL) {
        let key = Self.key(for: url)
        open.withLock { open in
            guard open[key] == nil, start(url) else { return }
            open[key] = url
        }
    }

    /// Stops access to `url` if it is open; does nothing otherwise.
    func end(_ url: URL) {
        let key = Self.key(for: url)
        let opened = open.withLock { $0.removeValue(forKey: key) }
        if let opened { stop(opened) }
    }

    /// How many files currently have access open.
    var openCount: Int {
        open.withLock { $0.count }
    }
}
