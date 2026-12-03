//
//  Contact.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A person relevant to records work: a custodian, clerk, attorney,
//  or other point of contact. Optionally linked to an agency and/or
//  a workspace.
//

import Foundation
import SwiftData

@Model
final class Contact {
    var name: String = ""
    var role: String = ""
    var organization: String = ""
    var email: String = ""
    var phone: String = ""
    var notes: String = ""

    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    var agency: Agency?
    var workspace: Workspace?

    init(
        name: String = "",
        role: String = "",
        organization: String = "",
        email: String = "",
        phone: String = ""
    ) {
        self.name = name
        self.role = role
        self.organization = organization
        self.email = email
        self.phone = phone
    }
}

extension Contact {
    var displayName: String {
        name.isEmpty ? "Unnamed Contact" : name
    }

    var subtitle: String {
        [role, organization].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Role and how to reach them, for a row on an agency's page (which
    /// already says the organization).
    var reachSummary: String {
        [role, email, phone].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The order an agency's page lists its contacts: by name, as the
    /// Contacts app does, unnamed ones last.
    static func directoryOrder(_ contacts: [Contact]) -> [Contact] {
        contacts.sorted { lhs, rhs in
            if lhs.name.isEmpty != rhs.name.isEmpty { return rhs.name.isEmpty }
            let order = lhs.name.localizedStandardCompare(rhs.name)
            return order != .orderedSame ? order == .orderedAscending : lhs.createdAt < rhs.createdAt
        }
    }
}
