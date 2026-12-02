//
//  LibraryPickers.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Ready-made searchable pickers for the three lists that outgrow a
//  pop-up menu: agencies, requests and laws. Each opens on what the
//  library used most recently and filters as you type.
//

import SwiftData
import SwiftUI

// MARK: - Choices

@MainActor
extension PickerChoice where Value == Agency? {
    init(_ agency: Agency) {
        self.init(
            value: agency,
            title: agency.displayName,
            subtitle: agency.locationSummary,
            keywords: [agency.parentOrganization, agency.municipality, agency.county, agency.custodianName]
        )
    }
}

@MainActor
extension PickerChoice where Value == RecordsRequest? {
    init(_ request: RecordsRequest) {
        self.init(
            value: request,
            title: request.displayTitle,
            subtitle: RequestChoiceText.subtitle(for: request),
            keywords: [request.confirmationNumber, request.municipality, request.topic, request.recipient]
        )
    }
}

/// The second line of a request in a picker: its reference number, then
/// who it went to.
enum RequestChoiceText {
    static func subtitle(for request: RecordsRequest) -> String {
        let agency = request.agency?.displayName ?? request.municipality
        return [request.registerID, agency].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

@MainActor
extension PickerChoice where Value == String {
    init(_ law: any PublicRecordsLaw) {
        self.init(
            value: law.id,
            title: law.displayName,
            subtitle: law.citation,
            keywords: [law.jurisdiction.name, law.jurisdiction.code, law.terminology.statuteShortName]
        )
    }
}

// MARK: - Agency

/// Chooses an agency from the directory, or none.
struct AgencyPicker: View {
    let title: String
    @Binding var selection: Agency?
    /// What choosing no agency is called here: "None", "Any Agency".
    var noneTitle = "None"
    var style = SearchablePickerStyle.form

    @Query(sort: \Agency.name) private var agencies: [Agency]
    @Query private var requests: [RecordsRequest]

    var body: some View {
        SearchablePicker(
            title: title,
            selection: $selection,
            pinned: [PickerChoice(value: nil, title: noneTitle)],
            suggested: ChoiceSuggestions.recentAgencies(in: requests).map { PickerChoice<Agency?>($0) },
            choices: agencies.map { PickerChoice<Agency?>($0) },
            prompt: "Search agencies",
            style: style
        )
    }
}

// MARK: - Request

/// Chooses a request, or none. Archived requests are left out unless one
/// is the current value.
struct RequestPicker: View {
    let title: String
    @Binding var selection: RecordsRequest?
    var noneTitle = "None"
    var style = SearchablePickerStyle.form

    @Query(sort: \RecordsRequest.updatedAt, order: .reverse) private var requests: [RecordsRequest]

    var body: some View {
        SearchablePicker(
            title: title,
            selection: $selection,
            pinned: [PickerChoice(value: nil, title: noneTitle)],
            suggested: ChoiceSuggestions.recentRequests(in: requests).map { PickerChoice<RecordsRequest?>($0) },
            choices: requests.filter { !$0.isArchived || $0 == selection }.map { PickerChoice<RecordsRequest?>($0) },
            prompt: "Title, agency or number",
            style: style
        )
    }
}

// MARK: - Law

/// Chooses a public-records law by id. The list is alphabetical, with the
/// laws the library already files under on top.
struct LawPicker: View {
    @Environment(AppEnvironment.self) private var environment

    let title: String
    @Binding var selection: String
    /// A first choice that stores an empty id, such as "Workspace
    /// Default"; nil when a law is required.
    var inheritTitle: String?
    var style = SearchablePickerStyle.form

    @Query private var requests: [RecordsRequest]

    var body: some View {
        let registry = environment.lawRegistry
        SearchablePicker(
            title: title,
            selection: $selection,
            pinned: inheritTitle.map { [PickerChoice(value: "", title: $0)] } ?? [],
            suggested: ChoiceSuggestions.lawsInUse(by: requests).compactMap { registry.law(id: $0) }.map { PickerChoice<String>($0) },
            suggestedTitle: "In Your Library",
            choices: registry.alphabetical.map { PickerChoice<String>($0) },
            prompt: "State or statute",
            style: style
        )
    }
}
