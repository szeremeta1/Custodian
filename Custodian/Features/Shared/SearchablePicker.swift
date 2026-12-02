//
//  SearchablePicker.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The picker for lists that grow with the library. A pop-up menu of 200
//  agencies or 300 requests covers the screen; this opens a small popover
//  instead: a search field, the choices you're most likely after, then
//  everything, filtered as you type. ↑ ↓ move, Return chooses, Esc closes.
//
//  Use `SearchablePicker` for one value and `SearchableMultiPicker` for a
//  set. `LibraryPickers.swift` has ready-made agency, request and law
//  pickers built on these.
//

import SwiftUI

// MARK: - Choice

/// One row a searchable picker offers.
nonisolated struct PickerChoice<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    /// Secondary line: where the agency is, which agency a request went to.
    var subtitle = ""
    /// Extra text that typing can match but the row doesn't show.
    var keywords: [String] = []

    var id: Value { value }
}

// MARK: - Rows

/// What the popover lists for the text typed so far. Pure, so the layout
/// of the list (pinned rows, the suggested section, ranking) is tested
/// without a window.
nonisolated struct PickerRows<Value: Hashable> {
    nonisolated enum Section: String {
        case pinned, suggested, all
    }

    nonisolated struct Row: Identifiable {
        let section: Section
        let offset: Int
        let value: Value
        let title: String
        let subtitle: String

        var id: String { "\(section.rawValue)-\(offset)" }
    }

    let pinned: [Row]
    let suggested: [Row]
    let all: [Row]

    /// Every row in the order shown; ↑ and ↓ walk this.
    var ordered: [Row] { pinned + suggested + all }

    /// - Parameters:
    ///   - pinned: fixed choices such as "None"; always listed first, and
    ///     filtered by the search like any other.
    ///   - suggested: shortcuts shown above the full list until the user
    ///     types; they repeat rows of `choices`.
    init(pinned: [PickerChoice<Value>], suggested: [PickerChoice<Value>], choices: [PickerChoice<Value>], query: String) {
        let isSearching = !ChoiceSearch.tokens(query).isEmpty
        self.pinned = Self.rows(.pinned, from: pinned, query: query)
        self.suggested = isSearching ? [] : Self.rows(.suggested, from: suggested, query: "")
        self.all = Self.rows(.all, from: choices, query: query)
    }

    /// The row to highlight when the popover opens: the current value, as
    /// high in the list as it appears.
    func initialRow(selected: (Value) -> Bool) -> Row? {
        ordered.first { selected($0.value) } ?? ordered.first
    }

    private static func rows(_ section: Section, from choices: [PickerChoice<Value>], query: String) -> [Row] {
        ChoiceSearch.ranked(choices, query: query, title: \.title) { [$0.subtitle] + $0.keywords }
            .enumerated()
            .map { Row(section: section, offset: $0.offset, value: $0.element.value, title: $0.element.title, subtitle: $0.element.subtitle) }
    }
}

// MARK: - Single selection

enum SearchablePickerStyle {
    /// Borderless value with chevrons, like a pop-up in a grouped form.
    case form
    /// A bordered pop-up button for toolbars and filter bars.
    case bordered
}

struct SearchablePicker<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    /// Fixed choices listed first, such as "None".
    var pinned: [PickerChoice<Value>] = []
    /// Shortcuts shown above the full list until the user types.
    var suggested: [PickerChoice<Value>] = []
    var suggestedTitle = "Recent"
    let choices: [PickerChoice<Value>]
    var prompt = "Search"
    var style = SearchablePickerStyle.form

    @State private var isPresented = false

    private var currentTitle: String {
        (pinned + choices).first { $0.value == selection }?.title ?? ""
    }

    var body: some View {
        LabeledContent(title) {
            SearchablePickerButton(title: title, value: currentTitle, style: style, isPresented: $isPresented) {
                SearchablePickerList(
                    pinned: pinned,
                    suggested: suggested,
                    suggestedTitle: suggestedTitle,
                    choices: choices,
                    prompt: prompt,
                    isSelected: { $0 == selection },
                    onChoose: { value in
                        selection = value
                        isPresented = false
                    }
                )
            }
        }
    }
}

// MARK: - Multiple selection

/// Chooses any number of values; an empty set reads as `emptyTitle`
/// ("All Agencies"). The popover stays open while rows are ticked.
struct SearchableMultiPicker<Value: Hashable>: View {
    let title: String
    @Binding var selection: Set<Value>
    var emptyTitle = "Any"
    let choices: [PickerChoice<Value>]
    var prompt = "Search"
    var style = SearchablePickerStyle.form

    @State private var isPresented = false

    private var summary: String {
        let chosen = choices.filter { selection.contains($0.value) }
        switch chosen.count {
        case 0: return emptyTitle
        case 1: return chosen[0].title
        default: return "\(chosen.count) Selected"
        }
    }

    var body: some View {
        LabeledContent(title) {
            SearchablePickerButton(title: title, value: summary, style: style, isPresented: $isPresented) {
                SearchablePickerList(
                    pinned: [],
                    // What's ticked floats to the top so it can be reviewed
                    // and unticked without searching for it again.
                    suggested: choices.filter { selection.contains($0.value) },
                    suggestedTitle: "Selected",
                    choices: choices,
                    prompt: prompt,
                    isSelected: selection.contains,
                    onChoose: { value in
                        if selection.contains(value) {
                            selection.remove(value)
                        } else {
                            selection.insert(value)
                        }
                    },
                    footer: selection.isEmpty ? nil : ("Clear Selection", { selection.removeAll() })
                )
            }
        }
    }
}

// MARK: - Button

/// The control in the form: shows the current value and opens the list.
private struct SearchablePickerButton<Content: View>: View {
    let title: String
    let value: String
    let style: SearchablePickerStyle
    @Binding var isPresented: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        switch style {
        case .form:
            button.buttonStyle(.plain)
        case .bordered:
            button.buttonStyle(.bordered)
        }
    }

    private static var maxValueWidth: CGFloat { 240 }

    /// The up-down chevrons of a pop-up button; in a form they sit in the
    /// same small badge the system's pop-ups use.
    @ViewBuilder
    private var chevrons: some View {
        let image = Image(systemName: "chevron.up.chevron.down")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        switch style {
        case .form:
            image
                .frame(width: 18, height: 18)
                .background(.quaternary, in: Circle())
        case .bordered:
            image
        }
    }

    private var button: some View {
        Button {
            isPresented = true
        } label: {
            HStack(spacing: 6) {
                // Primary, like a pop-up button's value: a form would
                // otherwise dim it as secondary detail text.
                Text(value)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                chevrons
            }
            // In a form, a long agency or request title truncates in place
            // instead of pushing the row onto two lines.
            .frame(maxWidth: style == .form ? Self.maxValueWidth : nil, alignment: .trailing)
            .contentShape(Rectangle())
        }
        // The full value when the row is too narrow to show it.
        .help(value)
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .accessibilityHint("Opens a list you can search")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            content()
        }
    }
}

// MARK: - List

struct SearchablePickerList<Value: Hashable>: View {
    let pinned: [PickerChoice<Value>]
    let suggested: [PickerChoice<Value>]
    let suggestedTitle: String
    let choices: [PickerChoice<Value>]
    let prompt: String
    let isSelected: (Value) -> Bool
    let onChoose: (Value) -> Void
    var footer: (title: String, action: () -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var highlightedID: String?
    /// Set by the keyboard and by typing, never by the pointer: hovering
    /// a row highlights it without scrolling the list under the cursor.
    @State private var scrollTarget: String?
    @FocusState private var isFieldFocused: Bool

    private var rows: PickerRows<Value> {
        PickerRows(pinned: pinned, suggested: suggested, choices: choices, query: query)
    }

    var body: some View {
        let rows = rows

        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField(prompt, text: $query)
                    .textFieldStyle(.plain)
                    .focused($isFieldFocused)
                    .onSubmit { chooseHighlighted(in: rows) }
                    .onKeyPress(.downArrow) { moveHighlight(by: 1, in: rows) }
                    .onKeyPress(.upArrow) { moveHighlight(by: -1, in: rows) }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            Divider()

            if rows.ordered.isEmpty {
                Text("No Matches")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
            } else {
                list(rows)
            }

            if let footer {
                Divider()
                Button(footer.title, action: footer.action)
                    .buttonStyle(.link)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
            }
        }
        .frame(width: 340)
        .onAppear { isFieldFocused = true }
        .onChange(of: query) {
            highlightedID = self.rows.ordered.first?.id
            scrollTarget = highlightedID
        }
        .onExitCommand { dismiss() }
    }

    private func list(_ rows: PickerRows<Value>) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                // Not lazy: a few hundred light rows, and the list has to
                // open scrolled to the current value with every row drawn.
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(rows.pinned) { row($0) }
                    if !rows.suggested.isEmpty {
                        header(suggestedTitle)
                        ForEach(rows.suggested) { row($0) }
                        header("All")
                    } else if !rows.pinned.isEmpty, !rows.all.isEmpty {
                        Divider().padding(.vertical, 3).padding(.horizontal, 10)
                    }
                    ForEach(rows.all) { row($0) }
                }
                .padding(.vertical, 5)
            }
            .frame(maxHeight: 300)
            .onAppear {
                // Open on the current value, not the top of a long list.
                highlightedID = rows.initialRow(selected: isSelected)?.id
                if let highlightedID { proxy.scrollTo(highlightedID, anchor: .center) }
            }
            .onChange(of: scrollTarget) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ row: PickerRows<Value>.Row) -> some View {
        let isHighlighted = row.id == highlightedID
        let isChosen = isSelected(row.value)
        return Button {
            onChoose(row.value)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .imageScale(.small)
                    .fontWeight(.semibold)
                    .opacity(isChosen ? 1 : 0)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.title)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if !row.subtitle.isEmpty {
                        Text(row.subtitle)
                            .font(.caption)
                            .foregroundStyle(isHighlighted ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(isHighlighted ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background {
                if isHighlighted {
                    RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.tint)
                }
            }
            .padding(.horizontal, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(row.id)
        .onHover { isInside in
            if isInside { highlightedID = row.id }
        }
        .help(row.subtitle.isEmpty ? row.title : "\(row.title), \(row.subtitle)")
        .accessibilityLabel(row.title)
        .accessibilityValue(row.subtitle)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func moveHighlight(by offset: Int, in rows: PickerRows<Value>) -> KeyPress.Result {
        let ordered = rows.ordered
        let current = ordered.firstIndex { $0.id == highlightedID } ?? (offset > 0 ? -1 : ordered.count)
        guard let next = PaletteHighlight.moved(current, by: offset, count: ordered.count) else { return .ignored }
        highlightedID = ordered[next].id
        scrollTarget = highlightedID
        return .handled
    }

    private func chooseHighlighted(in rows: PickerRows<Value>) {
        guard let row = rows.ordered.first(where: { $0.id == highlightedID }) else { return }
        onChoose(row.value)
    }
}
