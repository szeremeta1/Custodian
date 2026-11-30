//
//  Tag.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Free-form labels applied to requests. Uniqueness by name is enforced
//  in code (see `TagService.findOrCreate`) rather than with #Unique so the
//  schema stays CloudKit-compatible.
//

import Foundation
import SwiftData

@Model
final class Tag {
    var name: String = ""
    var colorHex: String = "#8E8E93"
    var createdAt: Date = Date.now
    /// The import that created this tag (V6); nil otherwise.
    var importBatchID: UUID?

    @Relationship(deleteRule: .nullify, inverse: \RecordsRequest.tags)
    var requests: [RecordsRequest]?

    init(name: String = "", colorHex: String = "#8E8E93") {
        self.name = name
        self.colorHex = colorHex
    }
}

extension Tag {
    var displayName: String {
        name.isEmpty ? "Untitled Tag" : name
    }
}
