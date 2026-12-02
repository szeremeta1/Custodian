//
//  CommandPaletteView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Spotlight-style overlay (⌘K): type to search everything, move through
//  the hits with ↑ and ↓, and press Return to open the highlighted one.
//  Results come from SearchService, so document text, emails and notes
//  are included, a few of each kind.
//

import SwiftData
import SwiftUI

struct CommandPaletteView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var query = ""
    @State private var hits: [SearchHit] = []
    /// The highlighted hit; Return opens it.
    @State private var highlightedIndex = 0
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            // Dimmed backdrop; click anywhere to dismiss.
            Color.black.opacity(0.2)
                .ignoresSafeArea()
                .onTapGesture { dismiss() }
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search requests, agencies, documents…", text: $query)
                        .textFieldStyle(.plain)
                        .font(.title3)
                        .focused($isFieldFocused)
                        .onSubmit(openHighlightedHit)
                        .onKeyPress(.downArrow) { moveHighlight(by: 1) }
                        .onKeyPress(.upArrow) { moveHighlight(by: -1) }
                }
                .padding(14)

                if !hits.isEmpty {
                    Divider()
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(Array(visibleHits.enumerated()), id: \.element.id) { index, hit in
                                    hitRow(hit, isHighlighted: index == highlightedIndex)
                                        .id(hit.id)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                        .frame(maxHeight: 320)
                        .onChange(of: highlightedIndex) { _, index in
                            // Keep the highlighted row on screen as ↑/↓ move.
                            if visibleHits.indices.contains(index) {
                                proxy.scrollTo(visibleHits[index].id)
                            }
                        }
                    }
                }
            }
            .frame(width: 560)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                // A visible edge under Increase Contrast / Reduce Transparency.
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.separator)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Search Everything")
            .accessibilityAddTraits(.isModal)
            .shadow(color: .black.opacity(0.25), radius: 24, y: 8)
            .padding(.top, 120)
        }
        .transition(.opacity)
        .onAppear { isFieldFocused = true }
        .onChange(of: query) {
            hits = SearchService.search(
                query: query,
                kinds: Set(SearchHitKind.allCases),
                context: modelContext,
                limitPerKind: Self.hitsPerKind
            )
            highlightedIndex = 0
        }
        .onExitCommand { dismiss() }
    }

    /// The most hits of one kind (requests, documents, emails, …) the
    /// palette lists; the list scrolls.
    private static let hitsPerKind = 6

    private var visibleHits: [SearchHit] { hits }

    private func hitRow(_ hit: SearchHit, isHighlighted: Bool) -> some View {
        Button {
            open(hit)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: hit.kind.systemImage)
                    .frame(width: 18)
                    .foregroundStyle(isHighlighted ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                VStack(alignment: .leading, spacing: 1) {
                    Text(hit.title)
                        .lineLimit(1)
                    if !hit.subtitle.isEmpty {
                        Text(hit.subtitle)
                            .font(.caption)
                            .foregroundStyle(isHighlighted ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                            .lineLimit(1)
                    }
                }
                Spacer()
                Text(hit.kind.displayName)
                    .font(.caption2)
                    .foregroundStyle(isHighlighted ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.tertiary))
            }
            .foregroundStyle(isHighlighted ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background {
                if isHighlighted {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(.tint)
                }
            }
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(hit.kind.displayName): \(hit.title)")
        .accessibilityHint(hit.subtitle)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }

    private func moveHighlight(by offset: Int) -> KeyPress.Result {
        guard let next = PaletteHighlight.moved(highlightedIndex, by: offset, count: visibleHits.count) else {
            return .ignored
        }
        highlightedIndex = next
        return .handled
    }

    private func openHighlightedHit() {
        let visible = visibleHits
        if visible.indices.contains(highlightedIndex) {
            open(visible[highlightedIndex])
        } else {
            dismiss()
        }
    }

    private func open(_ hit: SearchHit) {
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
        dismiss()
    }

    private func dismiss() {
        appState.isCommandPalettePresented = false
    }
}

/// Keyboard movement through the palette's hits: ↑ and ↓ stop at the
/// ends, the way Spotlight's list does.
nonisolated enum PaletteHighlight {
    /// The index after moving `offset` rows, or nil when there is nothing
    /// to move through.
    static func moved(_ index: Int, by offset: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        return min(max(index + offset, 0), count - 1)
    }
}
