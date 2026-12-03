//
//  FormTemplate.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A blank form: typically an agency's official request PDF. The file
//  itself lives in the attachment store; this model carries its name and
//  the agency it belongs to. Forms are kept on the agency's page; one
//  with no agency waits in Agencies to be given one.
//

import Foundation
import SwiftData

@Model
final class FormTemplate {
    var name: String = ""
    var summary: String = ""
    /// Identifier of the law this form belongs to (see `LawRegistry`).
    var lawID: String = NewJerseyOPRA.lawID
    var municipality: String = ""
    var county: String = ""

    var fileName: String = ""
    /// Path inside `AttachmentStore.baseURL`.
    var relativePath: String = ""
    var contentTypeIdentifier: String = ""
    var byteCount: Int64 = 0

    var addedAt: Date = Date.now
    var updatedAt: Date = Date.now

    var agency: Agency?

    init(name: String = "", summary: String = "") {
        self.name = name
        self.summary = summary
    }
}

extension FormTemplate {
    var displayName: String {
        name.isEmpty ? (fileName.isEmpty ? "Untitled Form" : fileName) : name
    }

    var category: AttachmentCategory {
        AttachmentCategory(contentTypeIdentifier: contentTypeIdentifier, fileName: fileName)
    }

    /// "opra-form.pdf · 212 KB", with the municipality and county a form
    /// from before forms lived on agencies may still carry.
    var fileSummary: String {
        let size = ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)
        return ([fileName, size] + [municipality, county]).filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
