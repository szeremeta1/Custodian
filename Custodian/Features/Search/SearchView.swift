//
//  SearchView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Search section: structured filters in the content column, results
//  in the detail canvas. Shares SearchService with the ⌘K palette, so OCR
//  text and correspondence are always included.
//

import SwiftData
import SwiftUI

/// Search state shared between the filter column and the results canvas.
@MainActor
@Observable
final class SearchModel {
    var query = ""
    var kinds: Set<SearchHitKind> = Set(SearchHitKind.allCases)
    var filters = SearchFilters()
    var results: [SearchHit] = []

    func perform(context: ModelContext) {
        results = SearchService.search(
            query: query,
            kinds: kinds,
            filters: filters,
            context: context
        )
    }

    func reset() {
        query = ""
        filters = SearchFilters()
        kinds = Set(SearchHitKind.allCases)
        results = []
    }
}

// MARK: - Filter column

struct SearchFiltersColumnView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var useSubmittedAfter = false
    @State private var useSubmittedBefore = false

    var body: some View {
        @Bindable var model = appState.search

        Form {
            Section("Include") {
                ForEach(SearchHitKind.allCases) { kind in
                    Toggle(kind.displayName, isOn: Binding(
                        get: { model.kinds.contains(kind) },
                        set: { include in
                            if include { model.kinds.insert(kind) } else { model.kinds.remove(kind) }
                            model.perform(context: modelContext)
                        }
                    ))
                }
            }

            Section("Request Filters") {
                Picker("Status", selection: Binding(
                    get: { model.filters.statusKey },
                    set: { model.filters.statusKey = $0; model.perform(context: modelContext) }
                )) {
                    Text("Any").tag(String?.none)
                    ForEach(environment.statusCatalog.definitions, id: \.key) { definition in
                        Text(definition.name).tag(String?.some(definition.key))
                    }
                }

                TextField("Municipality", text: Binding(
                    get: { model.filters.municipality },
                    set: { model.filters.municipality = $0; model.perform(context: modelContext) }
                ))
                TextField("County", text: Binding(
                    get: { model.filters.county },
                    set: { model.filters.county = $0; model.perform(context: modelContext) }
                ))
                WhenAssigneeInUse(orWhen: !model.filters.assignedTo.isEmpty) {
                    TextField("Assigned to", text: Binding(
                        get: { model.filters.assignedTo },
                        set: { model.filters.assignedTo = $0; model.perform(context: modelContext) }
                    ))
                }
                TextField("Tag", text: Binding(
                    get: { model.filters.tagName },
                    set: { model.filters.tagName = $0; model.perform(context: modelContext) }
                ))

                Toggle("Has fees", isOn: Binding(
                    get: { model.filters.hasFees },
                    set: { model.filters.hasFees = $0; model.perform(context: modelContext) }
                ))
                Toggle("Records received", isOn: Binding(
                    get: { model.filters.hasRecordsReceived },
                    set: { model.filters.hasRecordsReceived = $0; model.perform(context: modelContext) }
                ))
            }

            Section("Submitted") {
                Toggle("After", isOn: $useSubmittedAfter)
                    .onChange(of: useSubmittedAfter) {
                        model.filters.submittedAfter = useSubmittedAfter
                            ? Calendar.current.date(byAdding: .month, value: -3, to: .now)
                            : nil
                        model.perform(context: modelContext)
                    }
                if useSubmittedAfter {
                    DatePicker("From", selection: Binding(
                        get: { model.filters.submittedAfter ?? .now },
                        set: { model.filters.submittedAfter = $0; model.perform(context: modelContext) }
                    ), displayedComponents: .date)
                }

                Toggle("Before", isOn: $useSubmittedBefore)
                    .onChange(of: useSubmittedBefore) {
                        model.filters.submittedBefore = useSubmittedBefore ? .now : nil
                        model.perform(context: modelContext)
                    }
                if useSubmittedBefore {
                    DatePicker("To", selection: Binding(
                        get: { model.filters.submittedBefore ?? .now },
                        set: { model.filters.submittedBefore = $0; model.perform(context: modelContext) }
                    ), displayedComponents: .date)
                }
            }

            Button("Reset Filters") {
                appState.search.reset()
                useSubmittedAfter = false
                useSubmittedBefore = false
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Search")
    }
}

// MARK: - Results canvas

struct SearchResultsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        @Bindable var model = appState.search

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search requests, documents, emails, notes…", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .onChange(of: model.query) {
                        model.perform(context: modelContext)
                    }
                if !model.query.isEmpty {
                    Button {
                        model.query = ""
                        model.perform(context: modelContext)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear Search")
                    .accessibilityLabel("Clear Search")
                }
            }
            .padding(14)

            Divider()

            if model.results.isEmpty {
                ContentUnavailableView(
                    model.query.isEmpty ? "Search Everything" : "No Results",
                    systemImage: "magnifyingglass",
                    description: Text(
                        model.query.isEmpty
                        ? "Titles, request text, agencies, OCR'd documents, emails, and notes are all searchable."
                        : "Nothing matches “\(model.query)” with the current filters."
                    )
                )
                .frame(maxHeight: .infinity)
            } else {
                List {
                    ForEach(SearchHitKind.allCases) { kind in
                        let hits = model.results.filter { $0.kind == kind }
                        if !hits.isEmpty {
                            Section(kind.displayName) {
                                ForEach(hits) { hit in
                                    SearchHitRow(hit: hit)
                                }
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .navigationTitle("Search")
        .navigationSubtitle(model.results.isEmpty ? "" : "\(model.results.count) results")
    }
}

private struct SearchHitRow: View {
    @Environment(AppState.self) private var appState
    let hit: SearchHit

    var body: some View {
        Button {
            open()
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: hit.kind.systemImage)
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(hit.title)
                        .font(.callout.weight(.medium))
                    if !hit.subtitle.isEmpty {
                        Text(hit.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let snippet = hit.snippet {
                        Text(snippet)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(2)
                    }
                }
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func open() {
        if let request = hit.request {
            appState.open(request)
        } else if let agency = hit.agency {
            appState.open(agency)
        } else if let contact = hit.contact {
            appState.open(contact)
        } else if let template = hit.template {
            appState.sidebarSelection = .templates
            appState.selectedTemplate = template
        }
    }
}
