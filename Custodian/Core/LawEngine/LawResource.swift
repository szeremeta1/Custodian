//
//  LawResource.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Official links a law provider points requesters to: the statute text,
//  statewide request portals, standard forms, guidance, and the body that
//  hears appeals. Custodian never fetches them; they open in the browser
//  only when the user clicks one.
//

import Foundation

nonisolated struct LawResource: Sendable, Hashable, Identifiable {
    nonisolated enum Kind: String, Sendable, Hashable, CaseIterable {
        case portal
        case statute
        case regulation
        case form
        case guidance
        case appealBody

        var displayName: String {
            switch self {
            case .portal: "Request Portal"
            case .statute: "Statute"
            case .regulation: "Regulations"
            case .form: "Form"
            case .guidance: "Guidance"
            case .appealBody: "Appeals"
            }
        }

        var systemImage: String {
            switch self {
            case .portal: "globe"
            case .statute: "text.book.closed"
            case .regulation: "list.bullet.rectangle"
            case .form: "doc.text"
            case .guidance: "questionmark.circle"
            case .appealBody: "building.columns"
            }
        }
    }

    /// Stable within its law, e.g. "ny-open-foil".
    var id: String
    var title: String
    var url: URL
    var kind: Kind
    var summary: String = ""

    init(id: String, title: String, url: URL, kind: Kind, summary: String = "") {
        self.id = id
        self.title = title
        self.url = url
        self.kind = kind
        self.summary = summary
    }

    /// From a literal address; nil only for a malformed literal, which the
    /// provider tests catch (every listed resource must survive this).
    init?(id: String, title: String, link: String, kind: Kind, summary: String = "") {
        guard let url = URL(string: link), url.scheme == "https" else { return nil }
        self.init(id: id, title: title, url: url, kind: kind, summary: summary)
    }
}
