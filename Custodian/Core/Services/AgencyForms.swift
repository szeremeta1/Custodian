//
//  AgencyForms.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Blank forms belong to an agency and are kept on its page. Forms added
//  before that (when Forms was a section of its own) may name only a
//  municipality; this gives each of those its agency where there is
//  exactly one it can be, and leaves the rest for the user to place.
//

import Foundation
import SwiftData

enum AgencyForms {
    /// The agency a form with no agency clearly belongs to: the only one
    /// in its municipality (and county, when both name one). Nil when no
    /// agency fits or more than one does.
    static func home(for form: FormTemplate, among agencies: [Agency]) -> Agency? {
        let municipality = key(form.municipality)
        guard form.agency == nil, !municipality.isEmpty else { return nil }
        let county = key(form.county)
        let matches = agencies.filter { agency in
            guard key(agency.municipality) == municipality else { return false }
            let agencyCounty = key(agency.county)
            return county.isEmpty || agencyCounty.isEmpty || county == agencyCounty
        }
        return matches.count == 1 ? matches.first : nil
    }

    /// Places every form that has no agency but one clear home. Returns
    /// how many were placed. Saves nothing itself.
    @discardableResult
    static func placeUnassignedForms(in context: ModelContext) -> Int {
        let forms = ((try? context.fetch(FetchDescriptor<FormTemplate>())) ?? []).filter { $0.agency == nil }
        guard !forms.isEmpty else { return 0 }
        let agencies = (try? context.fetch(FetchDescriptor<Agency>())) ?? []
        var placed = 0
        for form in forms {
            if let agency = home(for: form, among: agencies) {
                form.agency = agency
                placed += 1
            }
        }
        return placed
    }

    /// Removes a form and returns the path of its stored file, for the
    /// caller to delete or set aside.
    static func remove(_ form: FormTemplate, context: ModelContext) -> String {
        let path = form.relativePath
        context.delete(form)
        try? context.save()
        return path
    }

    private static func key(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
