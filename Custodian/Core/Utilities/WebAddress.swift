//
//  WebAddress.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Turns a web address the user typed into a URL the system can open.
//  People type "efoia.fbi.gov" as often as "https://efoia.fbi.gov".
//

import Foundation

nonisolated enum WebAddress {
    /// An http(s) URL for `text`, or nil when it's blank or not a usable
    /// web address. Surrounding whitespace is ignored and a missing
    /// scheme becomes https.
    static func url(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
        let lowered = trimmed.lowercased()
        let withScheme = lowered.hasPrefix("http://") || lowered.hasPrefix("https://")
            ? trimmed
            : "https://\(trimmed)"
        guard let url = URL(string: withScheme),
              let host = url.host(), !host.isEmpty else { return nil }
        return url
    }
}
