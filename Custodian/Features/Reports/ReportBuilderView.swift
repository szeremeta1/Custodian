//
//  ReportBuilderView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The report builder, in the Reports inspector: what kind of report,
//  which columns or figures, how it's grouped and sorted, which requests
//  it covers, and how it's charted. Every change re-runs the report
//  live; nothing is saved until the user saves it.
//

import SwiftUI

/// The choices the builder's pickers offer, from the requests on hand.
struct ReportOptions {
    struct Choice: Identifiable, Hashable {
        var id: String
        var name: String
    }

    var workspaces: [Choice]
    var laws: [Choice]
    var agencies: [Choice]
    var statuses: [Choice]
    var tags: [Choice]

    init(facts: [ReportFact], workspaces: [Workspace], statusCatalog: StatusCatalog) {
        self.workspaces = workspaces.map { Choice(id: $0.assistantID, name: $0.displayName) }
            + [Choice(id: ReportFilter.noWorkspace, name: "No Workspace")]
        func unique(_ pairs: [(String, String)]) -> [Choice] {
            var seen: [String: String] = [:]
            for (id, name) in pairs where seen[id] == nil { seen[id] = name }
            return seen.map { Choice(id: $0.key, name: $0.value) }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        laws = unique(facts.map { ($0.lawID, $0.lawName) })
        agencies = unique(facts.map { ($0.agencyKey, $0.agencyName) })
        statuses = statusCatalog.definitions.map { Choice(id: $0.key, name: $0.name) }
        tags = unique(facts.flatMap(\.tags).map { ($0, $0) })
    }
}

struct ReportBuilderView: View {
    @Binding var definition: ReportDefinition
    let options: ReportOptions

    private static let limits = [5, 10, 15, 20, 25, 50, 100]

    var body: some View {
        Form {
            reportSection
            switch definition.layout {
            case .requests: columnsSection
            case .grouped:
                groupingSection
                chartSection
            case .events: chronologySection
            }
            sortSection
            filterSection
            flagsSection
        }
        .formStyle(.grouped)
        .navigationTitle("Edit Report")
    }

    // MARK: Report

    private var reportSection: some View {
        Section("Report") {
            TextField("Name", text: $definition.name)
            TextField("Description", text: $definition.summary, axis: .vertical)
                .lineLimit(1...3)
            Picker("Kind", selection: $definition.layout) {
                ForEach(ReportLayout.allCases) { layout in
                    Label(layout.displayName, systemImage: layout.systemImage).tag(layout)
                }
            }
            .onChange(of: definition.layout) { _, layout in
                prepare(for: layout)
            }
        }
    }

    /// Gives a report switched to a new kind sensible starting columns.
    private func prepare(for layout: ReportLayout) {
        definition.sortColumn = nil
        switch layout {
        case .requests:
            if definition.fields.isEmpty { definition.fields = ReportDefinition.blank().fields }
        case .grouped:
            if definition.groupBy == nil { definition.groupBy = .agency }
            if definition.measures.isEmpty { definition.measures = ReportDefinition.blank().measures }
            if definition.chart == .none { definition.chart = .bars }
        case .events:
            if definition.eventCategories.isEmpty { definition.eventCategories = ReportEventCategory.allCases }
            if definition.eventFields.isEmpty { definition.eventFields = ReportDefinition.blank().eventFields }
        }
    }

    // MARK: Columns

    private var columnsSection: some View {
        Section {
            ReportOrderedList(items: $definition.fields, name: \.displayName)
            Menu("Add Column") {
                ForEach(ReportField.allCases.filter { !definition.fields.contains($0) }) { field in
                    Button(field.displayName) { definition.fields.append(field) }
                }
            }
        } header: {
            Text("Columns")
        } footer: {
            Text("Drag to reorder. Each row is one request.")
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Grouping

    private var groupingSection: some View {
        Section {
            Picker("Group By", selection: Binding(
                get: { definition.groupBy ?? .agency },
                set: { definition.groupBy = $0 }
            )) {
                ForEach(ReportDimension.allCases) { dimension in
                    Text(dimension.displayName).tag(dimension)
                }
            }
            ReportOrderedList(items: $definition.measures, name: \.displayName, help: \.explanation)
            Menu("Add Figure") {
                ForEach(ReportMeasure.allCases.filter { !definition.measures.contains($0) }) { measure in
                    Button(measure.displayName) { definition.measures.append(measure) }
                        .help(measure.explanation)
                }
            }
        } header: {
            Text("Grouping and Figures")
        } footer: {
            if definition.groupBy?.isMultiValued == true {
                Text("A request can fall in more than one group here, so the groups can add up to more than the total.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var chartSection: some View {
        Section("Chart") {
            Picker("Style", selection: $definition.chart) {
                ForEach(ReportChartStyle.allCases) { style in
                    Label(style.displayName, systemImage: style.systemImage).tag(style)
                }
            }
            if definition.chart != .none, definition.measures.count > 1 {
                Picker("Figure", selection: Binding(
                    get: { definition.effectiveChartMeasure ?? .requests },
                    set: { definition.chartMeasure = $0 }
                )) {
                    ForEach(definition.measures) { measure in
                        Text(measure.displayName).tag(measure)
                    }
                }
            }
        }
    }

    // MARK: Chronology

    private var chronologySection: some View {
        Section {
            ForEach(ReportEventCategory.allCases) { category in
                Toggle(category.displayName, isOn: Binding(
                    get: { definition.eventCategories.contains(category) },
                    set: { isOn in
                        definition.eventCategories.removeAll { $0 == category }
                        if isOn { definition.eventCategories.append(category) }
                    }
                ))
            }
            ReportOrderedList(items: $definition.eventFields, name: \.displayName)
            Menu("Add Column") {
                ForEach(ReportEventField.allCases.filter { !definition.eventFields.contains($0) }) { field in
                    Button(field.displayName) { definition.eventFields.append(field) }
                }
            }
        } header: {
            Text("Entries and Columns")
        } footer: {
            Text("One row per dated entry on each request's timeline, oldest first.")
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Sort and limit

    private var sortChoices: [ReportOptions.Choice] {
        switch definition.layout {
        case .requests:
            definition.fields.map { .init(id: $0.rawValue, name: $0.displayName) }
        case .grouped:
            [.init(id: "group", name: definition.groupBy?.displayName ?? "Group")]
                + definition.measures.map { .init(id: $0.rawValue, name: $0.displayName) }
        case .events:
            definition.eventFields.map { .init(id: $0.rawValue, name: $0.displayName) }
        }
    }

    private var sortSection: some View {
        Section("Order") {
            Picker("Sort By", selection: Binding(
                get: { definition.sortColumn ?? "" },
                set: { definition.sortColumn = $0.isEmpty ? nil : $0 }
            )) {
                Text("Natural Order").tag("")
                Divider()
                ForEach(sortChoices) { choice in
                    Text(choice.name).tag(choice.id)
                }
            }
            if definition.sortColumn != nil {
                Picker("Direction", selection: $definition.sortAscending) {
                    Text("Ascending").tag(true)
                    Text("Descending").tag(false)
                }
                .pickerStyle(.segmented)
            }
            Picker("Show", selection: $definition.limit) {
                Text("All Rows").tag(Int?.none)
                Divider()
                ForEach(Self.limits, id: \.self) { limit in
                    Text("Top \(limit)").tag(Int?.some(limit))
                }
            }
        }
    }

    // MARK: Filters

    private var rangeKey: Binding<String> {
        Binding(
            get: { definition.filter.dateRange.key },
            set: { key in
                if let preset = ReportDateRange.preset(key: key) {
                    definition.filter.dateRange = preset
                } else {
                    let end = Calendar.current.startOfDay(for: .now)
                    let start = Calendar.current.date(byAdding: .month, value: -3, to: end) ?? end
                    definition.filter.dateRange = .custom(start: start, end: end)
                }
            }
        )
    }

    private func customDate(start: Bool) -> Binding<Date> {
        Binding(
            get: {
                if case .custom(let from, let to) = definition.filter.dateRange { return start ? from : to }
                return .now
            },
            set: { date in
                guard case .custom(let from, let to) = definition.filter.dateRange else { return }
                definition.filter.dateRange = start ? .custom(start: date, end: max(date, to)) : .custom(start: min(from, date), end: date)
            }
        )
    }

    private var filterSection: some View {
        Section {
            Picker("Requests", selection: $definition.filter.state) {
                ForEach(ReportStateFilter.allCases) { state in
                    Text(state.displayName).tag(state)
                }
            }
            Picker("Period", selection: rangeKey) {
                ForEach(ReportDateRange.presets, id: \.key) { preset in
                    Text(preset.displayName).tag(preset.key)
                }
                Divider()
                Text("Custom Dates").tag("custom")
            }
            if definition.filter.dateRange != .allTime {
                Picker("By Date", selection: $definition.filter.dateField) {
                    ForEach(ReportDateField.allCases) { field in
                        Text(field.displayName).tag(field)
                    }
                }
            }
            if case .custom = definition.filter.dateRange {
                DatePicker("From", selection: customDate(start: true), displayedComponents: .date)
                DatePicker("Through", selection: customDate(start: false), displayedComponents: .date)
            }
            ReportChoiceMenu(title: "Workspaces", choices: options.workspaces, selection: $definition.filter.workspaceIDs)
            ReportChoiceMenu(title: "Laws", choices: options.laws, selection: $definition.filter.lawIDs)
            ReportChoiceMenu(title: "Agencies", choices: options.agencies, selection: $definition.filter.agencyKeys)
            ReportChoiceMenu(title: "Statuses", choices: options.statuses, selection: $definition.filter.statusKeys)
            ReportChoiceMenu(
                title: "Outcomes",
                choices: ReportOutcome.allCases.map { .init(id: $0.rawValue, name: $0.displayName) },
                selection: Binding(
                    get: { definition.filter.outcomes.map(\.rawValue) },
                    set: { definition.filter.outcomes = $0.compactMap(ReportOutcome.init(rawValue:)) }
                )
            )
            if !options.tags.isEmpty {
                ReportChoiceMenu(title: "Tags", choices: options.tags, selection: $definition.filter.tags)
            }
            TextField("Text Contains", text: $definition.filter.text, prompt: Text("Title, agency, reference…"))
        } header: {
            Text("Which Requests")
        }
    }

    private var flagsSection: some View {
        Section {
            Toggle("Only overdue requests", isOn: $definition.filter.onlyOverdue)
            Toggle("Only missed deadlines", isOn: $definition.filter.onlyMissedDeadlines)
            Toggle("Only follow-ups due", isOn: $definition.filter.onlyFollowUpDue)
            Toggle("Only requests with fees", isOn: $definition.filter.onlyWithFees)
            Toggle("Only appealed requests", isOn: $definition.filter.onlyAppealed)
            Toggle("Include archived requests", isOn: $definition.filter.includeArchived)
            Button("Reset Filters") {
                definition.filter = ReportFilter()
            }
            .disabled(definition.filter == ReportFilter())
        } footer: {
            Text("Overdue and missed deadlines are counted by the same deadline rules as the Dashboard.")
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Pieces

/// A reorderable list of columns or figures with a remove button each.
private struct ReportOrderedList<Item: Identifiable & Hashable>: View {
    @Binding var items: [Item]
    let name: (Item) -> String
    var help: ((Item) -> String)?

    init(items: Binding<[Item]>, name: @escaping (Item) -> String, help: ((Item) -> String)? = nil) {
        _items = items
        self.name = name
        self.help = help
    }

    var body: some View {
        if items.isEmpty {
            Text("None yet")
                .foregroundStyle(.secondary)
        }
        ForEach(items) { item in
            HStack {
                Image(systemName: "line.3.horizontal")
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
                Text(name(item))
                Spacer()
                Button("Remove", systemImage: "minus.circle.fill") {
                    items.removeAll { $0 == item }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("Remove \(name(item))")
            }
            .help(help?(item) ?? "")
        }
        .onMove { from, to in
            items.move(fromOffsets: from, toOffset: to)
        }
    }
}

/// Pick any number of choices from a searchable list; none picked means
/// all. Agencies and tags grow with the library, so this is never a menu
/// with one item per choice.
private struct ReportChoiceMenu: View {
    let title: String
    let choices: [ReportOptions.Choice]
    @Binding var selection: [String]

    var body: some View {
        SearchableMultiPicker(
            title: title,
            selection: Binding(
                get: { Set(selection) },
                // Kept in the list's own order, so a saved report doesn't
                // change just because rows were ticked in another order. A
                // saved choice the library no longer has stays until the
                // selection is cleared.
                set: { chosen in
                    let known = choices.map(\.id)
                    selection = known.filter(chosen.contains) + selection.filter { chosen.contains($0) && !known.contains($0) }
                }
            ),
            emptyTitle: "Any",
            choices: choices.map { PickerChoice(value: $0.id, title: $0.name) },
            prompt: "Search \(title.lowercased())"
        )
        .disabled(choices.isEmpty)
    }
}
