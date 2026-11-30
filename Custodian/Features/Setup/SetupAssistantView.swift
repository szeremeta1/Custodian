//
//  SetupAssistantView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The first-run Setup Assistant: seven short steps, every one skippable,
//  every choice changeable later in Settings. Opens by itself for an
//  empty library that hasn't been set up, and from Help → Setup
//  Assistant… at any time. The step is remembered across quits.
//

import SwiftData
import SwiftUI

enum SetupStep: Int, CaseIterable, Identifiable {
    case welcome, aboutYou, storage, workspaces, bringIn, deadlines, done

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .welcome: "Welcome"
        case .aboutYou: "About You"
        case .storage: "Storage and Sync"
        case .workspaces: "Workspaces"
        case .bringIn: "Bring In What You Have"
        case .deadlines: "Deadlines and Reminders"
        case .done: "Done"
        }
    }
}

struct SetupAssistantView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var step: SetupStep = .welcome
    @State private var workspaces = WorkspaceSuggestions()

    var body: some View {
        VStack(spacing: 0) {
            if step != .welcome {
                SetupProgressBar(step: step)
                    .padding([.horizontal, .top], 20)
            }
            ScrollView {
                content
                    .frame(maxWidth: 560)
                    .padding(28)
                    .frame(maxWidth: .infinity)
            }
            Divider()
            footer.padding(12)
        }
        .frame(minWidth: 560, idealWidth: 680, minHeight: 460, idealHeight: 600)
        .onAppear {
            step = SetupStep(rawValue: environment.settings.setupStep) ?? .welcome
            workspaces.load(context: modelContext)
        }
        .onChange(of: step) { _, step in environment.settings.setupStep = step.rawValue }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .welcome: SetupWelcomeStep(start: { go(to: .aboutYou) }, explore: exploreSample)
        case .aboutYou: SetupAboutYouStep()
        case .storage: SetupStorageStep()
        case .workspaces: SetupWorkspacesStep(suggestions: $workspaces)
        case .bringIn: SetupBringInStep()
        case .deadlines: SetupDeadlinesStep()
        case .done: SetupDoneStep()
        }
    }

    @ViewBuilder
    private var footer: some View {
        HStack {
            if step != .done {
                Button("Skip Setup") { finish() }
                    .help("Close the assistant. Help → Setup Assistant… brings it back.")
            }
            Spacer()
            if step != .welcome && step != .done {
                Button("Back") { go(to: SetupStep(rawValue: step.rawValue - 1) ?? .welcome) }
            }
            if step == .done {
                Button("Open Custodian") { finish() }
                    .keyboardShortcut(.defaultAction)
            } else if step != .welcome {
                Button("Continue") { advance() }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func go(to next: SetupStep) {
        if reduceMotion { step = next } else { withAnimation(.easeInOut(duration: 0.2)) { step = next } }
    }

    private func advance() {
        if step == .workspaces { workspaces.apply(lawID: environment.settings.defaultLawID, context: modelContext) }
        go(to: SetupStep(rawValue: step.rawValue + 1) ?? .done)
    }

    private func exploreSample() {
        environment.importEngine.loadSampleLibrary(context: modelContext)
        appState.sidebarSelection = .allRequests
        finish()
    }

    private func finish() {
        environment.settings.setupCompleted = true
        environment.settings.setupStep = 0
        dismiss()
    }
}

private struct SetupProgressBar: View {
    let step: SetupStep

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Step \(step.rawValue) of \(SetupStep.allCases.count - 1): \(step.title)")
                .font(.caption)
                .foregroundStyle(.secondary)
            ProgressView(value: Double(step.rawValue), total: Double(SetupStep.allCases.count - 1))
                .accessibilityLabel("Setup progress")
                .accessibilityValue("Step \(step.rawValue) of \(SetupStep.allCases.count - 1)")
        }
    }
}

/// A step's heading: a large tinted symbol, a title, a line of context.
struct SetupHeading: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .font(.largeTitle)
                .imageScale(.large)
                .accessibilityHidden(true)
            Text(title)
                .font(.title.weight(.semibold))
                .multilineTextAlignment(.center)
            Text(detail)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 8)
    }
}

/// A line under a step saying where its choices live afterwards.
struct SetupSettingsNote: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "gearshape")
            .font(.callout)
            .foregroundStyle(.secondary)
    }
}
