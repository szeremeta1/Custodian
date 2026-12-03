//
//  LetterTemplateChoice.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Which template Letters lands on when it opens or its subject changes.
//

import Foundation

enum LetterTemplateChoice {
    /// The template to select for a letter about a request governed by
    /// `subjectLawID` (nil when the letter has no request).
    ///
    /// A selection that already fits the subject's law is kept: the
    /// appeal hand-off pre-selects the complaint template, for example.
    /// One carried over from another subject (a template for a different
    /// law) gives way to the request letter for the subject's law, so
    /// "Generate Letter" on a FOIA request lands on the FOIA letter and
    /// one on a Pennsylvania request lands on the any-law letter (see
    /// `RequestGeneratorService.preferredTemplate`). A letter written for
    /// any law fits every subject. With nothing selected, the first
    /// request letter is.
    static func template(
        current: RequestTemplate?,
        subjectLawID: String?,
        among templates: [RequestTemplate]
    ) -> RequestTemplate? {
        if let current, subjectLawID == nil || current.lawID == subjectLawID || current.appliesToAnyLaw {
            return current
        }
        return subjectLawID.flatMap { RequestGeneratorService.preferredTemplate(kind: .requestLetter, lawID: $0, from: templates) }
            ?? current
            ?? templates.first { $0.kind == .requestLetter }
    }
}
