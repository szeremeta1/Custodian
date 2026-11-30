//
//  Workspace.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A workspace is the top-level organizational unit: a case, matter, or
//  ongoing effort that groups requests, documents, contacts, and notes.
//

import Foundation
import SwiftData

@Model
final class Workspace {
    var name: String = ""
    var summary: String = ""
    var iconSystemName: String = "folder"
    var colorHex: String = "#0A84FF"
    var sortOrder: Int = 0
    var isArchived: Bool = false

    /// Identifier of the public-records law this workspace defaults to
    /// (see `LawRegistry`). Individual requests may override it.
    var defaultLawID: String = NewJerseyOPRA.lawID

    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
    /// The import that created this workspace (V6); nil otherwise.
    var importBatchID: UUID?

    // Optional to-many for CloudKit compatibility; use `requestList` etc.
    @Relationship(deleteRule: .cascade, inverse: \RecordsRequest.workspace)
    var requests: [RecordsRequest]?

    @Relationship(deleteRule: .cascade, inverse: \Note.workspace)
    var notes: [Note]?

    @Relationship(deleteRule: .nullify, inverse: \Contact.workspace)
    var contacts: [Contact]?

    init(
        name: String = "",
        summary: String = "",
        iconSystemName: String = "folder",
        colorHex: String = "#0A84FF",
        sortOrder: Int = 0
    ) {
        self.name = name
        self.summary = summary
        self.iconSystemName = iconSystemName
        self.colorHex = colorHex
        self.sortOrder = sortOrder
    }
}

extension Workspace {
    var displayName: String {
        name.isEmpty ? "Untitled Workspace" : name
    }

    var requestList: [RecordsRequest] { requests ?? [] }
}
