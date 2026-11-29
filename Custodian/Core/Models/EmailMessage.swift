//
//  EmailMessage.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A piece of correspondence associated with a request. Messages arrive by
//  dragging .eml files out of Apple Mail or Outlook onto a request; headers
//  are parsed by `EMLParser` and the original file is preserved in the
//  attachment store.
//

import Foundation
import SwiftData

@Model
final class EmailMessage {
    var subject: String = ""
    var sender: String = ""
    /// Comma-separated recipient list.
    var recipients: String = ""
    var sentAt: Date?
    var bodyPreview: String = ""
    var directionRaw: String = EmailDirection.incoming.rawValue
    /// Location of the preserved .eml inside the attachment store, if any.
    var storedFileRelativePath: String = ""
    var addedAt: Date = Date.now

    var request: RecordsRequest?

    init(subject: String = "", sender: String = "", recipients: String = "") {
        self.subject = subject
        self.sender = sender
        self.recipients = recipients
    }
}

extension EmailMessage {
    var direction: EmailDirection {
        get { EmailDirection(rawValue: directionRaw) ?? .incoming }
        set { directionRaw = newValue.rawValue }
    }

    var displaySubject: String {
        subject.isEmpty ? "(No Subject)" : subject
    }

    var searchableText: String {
        "\(subject) \(sender) \(recipients) \(bodyPreview)"
    }
}
