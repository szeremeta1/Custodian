//
//  LettersDetailView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The detail canvas of Letters. One template is selected in the list;
//  the toolbar's Letter / Template control chooses between the letter it
//  writes and its wording.
//

import SwiftData
import SwiftUI

struct LettersDetailView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState

        Group {
            if let template = appState.selectedTemplate {
                switch appState.letterPane {
                case .letter:
                    LetterComposerView(template: template)
                case .template:
                    TemplateEditorView(template: template)
                }
            } else {
                ContentUnavailableView(
                    "No Template Selected",
                    systemImage: SidebarItem.letters.systemImage,
                    description: Text("Select a template to write a letter from it.")
                )
                .navigationTitle("Letters")
            }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Show", selection: $appState.letterPane) {
                    ForEach(LetterPane.allCases) { pane in
                        Text(pane.displayName).tag(pane)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .disabled(appState.selectedTemplate == nil)
                .help("Show the finished letter, or edit the template's wording")
                .accessibilityLabel("Letter or template")
            }
        }
    }
}
