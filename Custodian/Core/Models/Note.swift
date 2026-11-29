//
//  Note.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A free-form note attached to a request or a workspace.
//

import Foundation
import SwiftData

@Model
final class Note {
    var text: String = ""
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    var request: RecordsRequest?
    var workspace: Workspace?

    init(text: String = "") {
        self.text = text
    }
}

extension Note {
    /// First line, used as a list row title.
    var headline: String {
        let line = text.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? ""
        return line.isEmpty ? "Empty Note" : line
    }
}
