//
//  RequestFilterBar.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The filter bar above the request list. The Filter menu sets the quick
//  filter and adds criteria (status, agency, law, tag, place, date filed,
//  fees, records received); each one in use shows as a chip that opens
//  its editor and can be removed. Save keeps the filter as a smart list
//  in the sidebar. The bar only edits `AppState.requestFilter`;
//  `RequestFilterService` decides what matches.
//

import SwiftData
import SwiftUI

struct RequestFilterBar: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState

    /// Every request, for the choices worth offering (the laws in use).
    let requests: [RecordsRequest]

    @Query(sort: \Agency.name) private var agencies: [Agency]
    @Query(sort: \Tag.name) private var tags: [Tag]
    /// One request with an assignee, if the library has any.
    @Query(RecordsRequest.assignedDescriptor) private var assigned: [RecordsRequest]

    /// The criterion whose editor is open. It shows as a chip while it is
    /// being edited, even before it has a value.
    @State private var editing: RequestFilterCriterion?
    @State private var isNamingList = false
    @State private var newListName = ""

    private var filter: RequestFilter { appState.requestFilter }

    /// The smart list the sidebar has selected, as saved.
    private var savedList: SmartList? {
        // Read so the bar follows saves, renames and deletions.
        _ = environment.settings.smartListsJSON
        return appState.selectedSmartListID.flatMap(environment.requestFilters.smartList(id:))
    }

    var body: some View {
        let savedList = savedList
        let hasUnsavedChanges = savedList.map { $0.filter.normalized != filter.normalized } ?? false

        HStack(spacing: 6) {
            filterMenu(savedList: savedList, hasUnsavedChanges: hasUnsavedChanges)

            // One line that scrolls sideways: a pinned bar must not grow
            // taller as the column narrows.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if filter.show != .all {
                        quickFilterChip
                    }
                    ForEach(shownCriteria) { criterion in
                        chip(for: criterion)
                    }
                }
                .padding(.vertical, 1)
            }

            if savedList == nil ? !filter.isEmpty : hasUnsavedChanges {
                Button("Save") {
                    save(over: savedList)
                }
                .controlSize(.small)
                .help(savedList.map { "Save these filters to “\($0.displayName)”" } ?? "Save these filters as a smart list in the sidebar")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
        .alert("New Smart List", isPresented: $isNamingList) {
            TextField("Name", text: $newListName)
            Button("Save Smart List") { createSmartList() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It appears in the sidebar and always shows the requests that match these filters.")
        }
    }

    // MARK: Menu

    private func filterMenu(savedList: SmartList?, hasUnsavedChanges: Bool) -> some View {
        @Bindable var appState = appState
        return Menu {
            Picker("Show", selection: $appState.requestFilter.show) {
                ForEach(RequestListFilter.allCases) { quick in
                    Label(quick.displayName, systemImage: quick.systemImage)
                        .tag(quick)
                }
            }
            .pickerStyle(.inline)

            Section("Add Filter") {
                ForEach(addableCriteria) { criterion in
                    Button {
                        add(criterion)
                    } label: {
                        Label(criterion.displayName, systemImage: criterion.systemImage)
                    }
                }
            }

            Section {
                if let savedList, hasUnsavedChanges {
                    Button("Save Changes") { save(over: savedList) }
                    Button("Revert to Saved") { appState.requestFilter = savedList.filter }
                }
                if !filter.isEmpty {
                    Button(savedList == nil ? "Save as Smart List…" : "Save as New Smart List…") {
                        nameNewList()
                    }
                    Button("Clear Filters") {
                        editing = nil
                        appState.requestFilter = RequestFilter()
                    }
                }
            }
        } label: {
            Label("Filter", systemImage: filter.isEmpty
                  ? "line.3.horizontal.decrease.circle"
                  : "line.3.horizontal.decrease.circle.fill")
                .labelStyle(.titleAndIcon)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Filter requests")
    }

    /// The criteria the menu can still add. "Assigned To" is offered only
    /// in a library that uses it.
    private var addableCriteria: [RequestFilterCriterion] {
        let usesAssignee = !assigned.isEmpty
        return RequestFilterCriterion.allCases.filter { criterion in
            if filter.isSet(criterion) { return false }
            if criterion == .assignedTo { return usesAssignee }
            return true
        }
    }

    private var shownCriteria: [RequestFilterCriterion] {
        RequestFilterCriterion.allCases.filter { filter.isSet($0) || editing == $0 }
    }

    private func add(_ criterion: RequestFilterCriterion) {
        switch criterion {
        case .hasFees:
            appState.requestFilter.hasFees = true
        case .recordsReceived:
            appState.requestFilter.hasRecordsReceived = true
        default:
            editing = criterion
        }
    }

    // MARK: Chips

    private var quickFilterChip: some View {
        FilterChip(
            title: filter.show.displayName,
            name: "Show",
            isEditable: false,
            isEditing: .constant(false),
            onRemove: { appState.requestFilter.show = .all }
        ) {
            EmptyView()
        }
    }

    private func chip(for criterion: RequestFilterCriterion) -> some View {
        FilterChip(
            title: summary(of: criterion),
            name: criterion.displayName,
            isEditable: !criterion.isToggle,
            isEditing: Binding(
                get: { editing == criterion },
                set: { editing = $0 ? criterion : nil }
            ),
            onRemove: {
                if editing == criterion { editing = nil }
                appState.requestFilter.clear(criterion)
            }
        ) {
            editor(for: criterion)
        }
    }

    /// What a chip says: the one value chosen, or how many.
    private func summary(of criterion: RequestFilterCriterion) -> String {
        func counted(_ values: [String], one: (String) -> String, many: String) -> String {
            switch values.count {
            case 0: criterion.displayName
            case 1: one(values[0])
            default: "\(values.count) \(many)"
            }
        }
        func text(_ label: String, _ value: String) -> String {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? criterion.displayName : "\(label): \(trimmed)"
        }

        switch criterion {
        case .status:
            return counted(filter.statusKeys, one: { environment.statusCatalog.name(for: $0) }, many: "Statuses")
        case .agency:
            return counted(filter.agencyKeys, one: { key in
                agencies.first { $0.assistantID == key }?.displayName ?? "Agency"
            }, many: "Agencies")
        case .law:
            return counted(filter.lawIDs, one: { id in
                environment.lawRegistry.law(id: id).map(ReportingService.lawName) ?? id
            }, many: "Laws")
        case .tag:
            return counted(filter.tags, one: { "Tag: \($0)" }, many: "Tags")
        case .county:
            return text("County", filter.county)
        case .municipality:
            return text("Municipality", filter.municipality)
        case .assignedTo:
            return text("Assigned", filter.assignedTo)
        case .dateFiled:
            return filter.dateFiled == .allTime ? criterion.displayName : "Filed: \(filter.dateFiled.displayName)"
        case .hasFees, .recordsReceived:
            return criterion.displayName
        }
    }

    // MARK: Editors

    @ViewBuilder
    private func editor(for criterion: RequestFilterCriterion) -> some View {
        @Bindable var appState = appState
        switch criterion {
        case .status:
            RequestFilterChoiceEditor(
                selection: $appState.requestFilter.statusKeys,
                choices: environment.statusCatalog.definitions.map { PickerChoice(value: $0.key, title: $0.name) },
                prompt: "Search statuses"
            )
        case .agency:
            RequestFilterChoiceEditor(
                selection: $appState.requestFilter.agencyKeys,
                choices: agencies.map { agency in
                    PickerChoice(
                        value: agency.assistantID,
                        title: agency.displayName,
                        subtitle: agency.locationSummary,
                        keywords: [agency.parentOrganization, agency.municipality, agency.county, agency.custodianName]
                    )
                },
                prompt: "Search agencies"
            )
        case .law:
            RequestFilterChoiceEditor(
                selection: $appState.requestFilter.lawIDs,
                choices: lawChoices,
                prompt: "State or statute"
            )
        case .tag:
            RequestFilterChoiceEditor(
                selection: $appState.requestFilter.tags,
                choices: tagNames.map { PickerChoice(value: $0, title: $0) },
                prompt: "Search tags"
            )
        case .county:
            RequestFilterTextEditor(
                title: "County", text: $appState.requestFilter.county,
                caption: "Shows requests whose county contains this text.",
                onSubmit: { editing = nil }
            )
        case .municipality:
            RequestFilterTextEditor(
                title: "Municipality", text: $appState.requestFilter.municipality,
                caption: "Shows requests whose municipality contains this text.",
                onSubmit: { editing = nil }
            )
        case .assignedTo:
            RequestFilterTextEditor(
                title: "Assigned To", text: $appState.requestFilter.assignedTo,
                caption: "Shows requests assigned to a name containing this text.",
                onSubmit: { editing = nil }
            )
        case .dateFiled:
            RequestFilterDateEditor(range: $appState.requestFilter.dateFiled)
        case .hasFees, .recordsReceived:
            EmptyView()
        }
    }

    /// Laws the library files under first, then every law, A to Z.
    private var lawChoices: [PickerChoice<String>] {
        let registry = environment.lawRegistry
        let inUse = ChoiceSuggestions.lawsInUse(by: requests).compactMap { registry.law(id: $0) }
        let inUseIDs = Set(inUse.map { $0.id })
        let rest = registry.alphabetical.filter { !inUseIDs.contains($0.id) }
        return (inUse + rest).map { PickerChoice<String>($0) }
    }

    /// Each tag name once, whatever its capitalization.
    private var tagNames: [String] {
        var seen: Set<String> = []
        return tags.map(\.name).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    // MARK: Saving

    private func save(over savedList: SmartList?) {
        if var list = savedList {
            list.filter = filter
            appState.requestFilter = environment.requestFilters.save(list).filter
        } else {
            nameNewList()
        }
    }

    private func nameNewList() {
        newListName = suggestedName
        isNamingList = true
    }

    private func createSmartList() {
        let list = environment.requestFilters.save(SmartList(name: newListName, filter: filter))
        // Selecting it loads its filter, so the list keeps showing what
        // it showed.
        appState.sidebarSelection = .smartList(list.id)
    }

    /// A starting name made of what the filter says: "Overdue, Essex".
    private var suggestedName: String {
        var parts: [String] = []
        if filter.show != .all { parts.append(filter.show.displayName) }
        parts += filter.activeCriteria.map(summary(of:))
        if !filter.searchText.isEmpty { parts.append("“\(filter.searchText)”") }
        return parts.prefix(3).joined(separator: ", ")
    }
}

// MARK: - Chip

/// One filter in use: its value (click to change it) and a button that
/// removes it.
private struct FilterChip<Editor: View>: View {
    let title: String
    /// What kind of filter this is, for VoiceOver and help.
    let name: String
    let isEditable: Bool
    @Binding var isEditing: Bool
    let onRemove: () -> Void
    @ViewBuilder let editor: () -> Editor

    var body: some View {
        HStack(spacing: 3) {
            Button {
                if isEditable { isEditing = true }
            } label: {
                Text(title)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 190)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isEditable ? "\(title). Click to change." : title)
            .accessibilityLabel("\(name) filter")
            .accessibilityValue(title)
            .accessibilityHint(isEditable ? "Opens the choices for this filter" : "")
            .popover(isPresented: $isEditing, arrowEdge: .bottom) {
                editor()
            }

            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Remove Filter")
            .accessibilityLabel("Remove \(name) filter")
        }
        .font(.callout)
        .padding(.leading, 9)
        .padding(.trailing, 5)
        .padding(.vertical, 3)
        .background(.quaternary, in: Capsule())
        // An edge that survives Increase Contrast.
        .overlay { Capsule().strokeBorder(.separator) }
    }
}

// MARK: - Editors

/// Ticks any number of choices from a searchable list; the selection is
/// kept in the order chosen.
private struct RequestFilterChoiceEditor: View {
    @Binding var selection: [String]
    let choices: [PickerChoice<String>]
    let prompt: String

    private func isSelected(_ value: String) -> Bool {
        selection.contains { $0.caseInsensitiveCompare(value) == .orderedSame }
    }

    var body: some View {
        SearchablePickerList(
            pinned: [],
            // What's ticked floats to the top so it can be reviewed and
            // unticked without searching for it again.
            suggested: choices.filter { isSelected($0.value) },
            suggestedTitle: "Selected",
            choices: choices,
            prompt: prompt,
            isSelected: isSelected,
            onChoose: { value in
                if isSelected(value) {
                    selection.removeAll { $0.caseInsensitiveCompare(value) == .orderedSame }
                } else {
                    selection.append(value)
                }
            },
            footer: selection.isEmpty ? nil : ("Clear Selection", { selection.removeAll() })
        )
    }
}

/// A word or two that part of a field must contain.
private struct RequestFilterTextEditor: View {
    let title: String
    @Binding var text: String
    let caption: String
    let onSubmit: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            TextField(title, text: $text, prompt: Text("Contains"))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .onSubmit(onSubmit)
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(width: 260)
        .onAppear { isFocused = true }
    }
}

/// When the request was filed: a running range ("Last 30 Days" moves with
/// today) or two fixed days.
private struct RequestFilterDateEditor: View {
    @Binding var range: ReportDateRange

    private static let customKey = "custom"

    /// The presets worth offering in a filter; "All Time" is the filter
    /// removed.
    private var presets: [ReportDateRange] {
        ReportDateRange.presets.filter { $0 != .allTime }
    }

    private var keyBinding: Binding<String> {
        Binding(
            get: { range.key },
            set: { key in
                if key == Self.customKey {
                    let now = Date.now
                    range = .custom(start: Calendar.current.date(byAdding: .month, value: -3, to: now) ?? now, end: now)
                } else if let preset = ReportDateRange.preset(key: key) {
                    range = preset
                }
            }
        )
    }

    private var customDays: (start: Date, end: Date)? {
        if case .custom(let start, let end) = range { return (start, end) }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Date Filed")
                .font(.headline)
            Picker("Date Filed", selection: keyBinding) {
                ForEach(presets, id: \.key) { preset in
                    Text(preset.displayName).tag(preset.key)
                }
                Text("Between Two Days").tag(Self.customKey)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()

            if let days = customDays {
                DatePicker("From", selection: Binding(
                    get: { days.start },
                    set: { range = .custom(start: $0, end: days.end) }
                ), displayedComponents: .date)
                DatePicker("To", selection: Binding(
                    get: { days.end },
                    set: { range = .custom(start: days.start, end: $0) }
                ), displayedComponents: .date)
            }
        }
        .padding(14)
        .frame(width: 260, alignment: .leading)
    }
}
