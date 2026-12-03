//
//  AppealViews.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The appeals surface: a card on the request canvas showing the current
//  appeal's venue, dates, and filing countdown; sheets for starting,
//  filing, and deciding an appeal; and the filing-deadline badge shared
//  by list rows and Up Next.
//

import SwiftData
import SwiftUI

// MARK: - Filing deadline badge

/// Calendar-day countdown to an appeal's filing deadline. Appeal windows
/// are limitations periods, so this deliberately counts calendar days —
/// unlike the business-day response badge.
struct AppealFilingBadge: View {
    let appeal: Appeal

    var body: some View {
        if let days = appeal.calendarDaysUntilFilingDeadline() {
            Label(text(for: days), systemImage: days <= 0 ? "exclamationmark.circle.fill" : "hammer")
                .font(.caption.weight(.medium))
                .badgeCapsule(color(for: days))
                .help("Deadline to file with \(appeal.displayVenueName)")
        }
    }

    private func text(for days: Int) -> String {
        switch days {
        case ..<0: "Filing window closed"
        case 0: "File appeal today"
        case 1: "1 day to file"
        default: "\(days) days to file"
        }
    }

    private func color(for days: Int) -> Color {
        switch days {
        case ..<1: .red
        case ...7: .orange
        default: .secondary
        }
    }
}

// MARK: - Appeal card

/// The current appeal, shown on the request canvas beneath the header.
struct AppealCardView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest
    @Bindable var appeal: Appeal

    @Query private var templates: [RequestTemplate]

    @State private var isFiledSheetPresented = false
    @State private var isDecisionSheetPresented = false
    @State private var isPacketSheetPresented = false
    @State private var isConfirmingDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                DetailSectionHeader(title: "Appeal", systemImage: "arrow.uturn.up")
                statusChip
                if appeal.status == .preparing {
                    AppealFilingBadge(appeal: appeal)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                LabeledContent("Venue") {
                    Text(appeal.displayVenueName)
                }
                LabeledContent("Denial appealed") {
                    Text(appeal.deniedOn.custodianDateText)
                }
                if appeal.status == .preparing {
                    LabeledContent("File by") {
                        Text(appeal.filingDeadline?.custodianDateText ?? "No fixed deadline")
                            .foregroundStyle(appeal.filingDeadline == nil ? .secondary : .primary)
                    }
                }
                if let filed = appeal.filedOn {
                    LabeledContent("Filed") {
                        Text(filed.custodianDateText)
                    }
                }
                if !appeal.docketNumber.isEmpty {
                    LabeledContent("Docket #") {
                        Text(appeal.docketNumber)
                            .textSelection(.enabled)
                    }
                }
                if let decided = appeal.decidedOn {
                    LabeledContent("Decided") {
                        Text(decided.custodianDateText)
                    }
                }
                if let outcome = appeal.outcome {
                    LabeledContent("Outcome") {
                        Label(outcome.displayName, systemImage: "circle.fill")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(Color(hex: outcome.colorHex))
                    }
                }
                if !appeal.decisionSummary.isEmpty {
                    Text(appeal.decisionSummary)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if !appeal.notes.isEmpty {
                    Text(appeal.notes)
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                        .textSelection(.enabled)
                }
            }
            .font(.callout)

            // Next actions, in lifecycle order.
            HStack(spacing: 10) {
                if appeal.status == .preparing {
                    // Each venue drafts from its own seeded template; venues
                    // without one (Superior Court, OGIS, district court)
                    // must not get a mislabeled GRC draft.
                    if venueTemplate != nil {
                        Button {
                            openGenerator()
                        } label: {
                            Label(
                                isGRCAppeal ? "Draft Complaint" : "Draft Appeal",
                                systemImage: "doc.text"
                            )
                        }
                    }
                    Button {
                        isFiledSheetPresented = true
                    } label: {
                        Label("Mark Filed…", systemImage: "paperplane")
                    }
                    .buttonStyle(.borderedProminent)
                }
                if appeal.status == .filed {
                    Button {
                        isDecisionSheetPresented = true
                    } label: {
                        Label("Record Decision…", systemImage: "checkmark.seal")
                    }
                    .buttonStyle(.borderedProminent)
                }
                if appeal.status.isActive {
                    Button {
                        isPacketSheetPresented = true
                    } label: {
                        Label("Export Packet…", systemImage: "doc.on.doc")
                    }
                    .help("One PDF of the request, the chronology and the exhibits, to file with \(appeal.displayVenueName)")
                }
            }
            .controlSize(.regular)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contextMenu {
            if appeal.status.isActive {
                Button("Withdraw Appeal") {
                    environment.workflow.withdrawAppeal(appeal, context: modelContext)
                }
            }
            Button("Delete Appeal…", role: .destructive) {
                isConfirmingDelete = true
            }
        }
        .confirmationDialog("Delete this appeal?", isPresented: $isConfirmingDelete) {
            Button("Delete Appeal", role: .destructive) {
                environment.workflow.deleteAppeal(appeal, context: modelContext)
            }
        } message: {
            Text("The appeal record and its filing deadline are removed. Timeline events are kept.")
        }
        .sheet(isPresented: $isFiledSheetPresented) {
            MarkAppealFiledSheet(appeal: appeal)
        }
        .sheet(isPresented: $isDecisionSheetPresented) {
            AppealDecisionSheet(appeal: appeal)
        }
        .sheet(isPresented: $isPacketSheetPresented) {
            AppealPacketSheet(request: request, venueID: appeal.venueID)
        }
    }

    private var statusChip: some View {
        Label(appeal.status.displayName, systemImage: appeal.status.systemImage)
            .font(.caption.weight(.medium))
            .badgeCapsule(Color(hex: appeal.status.colorHex))
    }

    /// Whether this appeal is before the NJ Government Records Council —
    /// drives the button label ("Complaint" is GRC terminology).
    private var isGRCAppeal: Bool {
        appeal.venueID == "nj-grc"
    }

    /// The seeded template written for this appeal's venue, if any.
    private var venueTemplate: RequestTemplate? {
        let identifier: String? = switch appeal.venueID {
        case "nj-grc": "nj-grc-complaint"
        case "foia-agency-appeal": "us-foia-admin-appeal"
        default: nil
        }
        guard let identifier else { return nil }
        return templates.first { $0.builtInIdentifier == identifier }
    }

    private func openGenerator() {
        appState.selectedRequestForGeneration = request
        appState.selectedTemplate = venueTemplate
        appState.sidebarSelection = .generator
    }
}

// MARK: - Start appeal

struct StartAppealSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest

    @State private var selectedVenueID = ""
    @State private var deniedOn = Date.now
    @State private var notes = ""

    private var venues: [AppealVenue] {
        environment.lawRegistry.law(id: request.lawID)?.appealOptions ?? []
    }

    private var selectedVenue: AppealVenue? {
        venues.first { $0.id == selectedVenueID } ?? venues.first
    }

    private var computedDeadline: Date? {
        guard let venue = selectedVenue else { return nil }
        return environment.deadlineEngine.appealFilingDeadline(
            deniedOn: deniedOn,
            window: venue.filingWindow,
            lawID: request.lawID
        )
    }

    var body: some View {
        SheetScaffold(
            title: "Start Appeal",
            confirmTitle: "Start Appeal",
            confirmDisabled: selectedVenue == nil
        ) {
            Picker("Venue", selection: $selectedVenueID) {
                ForEach(venues) { venue in
                    Text(venue.name).tag(venue.id)
                }
            }
            .pickerStyle(.inline)

            if let venue = selectedVenue {
                Text(venue.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !venue.practiceNote.isEmpty {
                    Label(venue.practiceNote, systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            DatePicker("Date of denial", selection: $deniedOn, displayedComponents: .date)

            LabeledContent("Filing deadline") {
                Text(computedDeadline?.custodianDateText ?? "No fixed deadline")
                    .fontWeight(computedDeadline == nil ? .regular : .medium)
                    .foregroundStyle(computedDeadline == nil ? .secondary : .primary)
            }

            TextField("Notes (optional)", text: $notes, axis: .vertical)
                .lineLimit(2...4)
        } onConfirm: {
            guard let venue = selectedVenue else { return }
            environment.workflow.startAppeal(
                for: request,
                venue: venue,
                deniedOn: deniedOn,
                notes: notes,
                context: modelContext
            )
        }
        .onAppear {
            selectedVenueID = venues.first?.id ?? ""
            // Default the denial date to when the request was resolved.
            if let resolved = request.completedAt {
                deniedOn = resolved
            }
        }
    }
}

// MARK: - Mark filed

struct MarkAppealFiledSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let appeal: Appeal

    @State private var filedOn = Date.now
    @State private var docketNumber = ""

    var body: some View {
        SheetScaffold(title: "Mark Appeal Filed", confirmTitle: "Mark Filed") {
            LabeledContent("Venue") {
                Text(appeal.displayVenueName)
            }
            DatePicker(
                "Date filed",
                selection: $filedOn,
                in: Calendar.current.startOfDay(for: appeal.deniedOn)...,
                displayedComponents: .date
            )
            TextField("Docket / case number (optional)", text: $docketNumber)
        } onConfirm: {
            environment.workflow.markAppealFiled(
                appeal,
                on: filedOn,
                docketNumber: docketNumber,
                context: modelContext
            )
        }
    }
}

// MARK: - Record decision

struct AppealDecisionSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let appeal: Appeal

    @State private var outcome: AppealOutcome = .accessGranted
    @State private var decidedOn = Date.now
    @State private var summary = ""
    @State private var newStatusKey: String?

    var body: some View {
        SheetScaffold(title: "Record Appeal Decision", confirmTitle: "Record") {
            Picker("Outcome", selection: $outcome) {
                ForEach(AppealOutcome.allCases) { outcome in
                    Text(outcome.displayName).tag(outcome)
                }
            }
            .pickerStyle(.inline)

            DatePicker(
                "Decision date",
                selection: $decidedOn,
                in: Calendar.current.startOfDay(for: appeal.filedOn ?? appeal.deniedOn)...,
                displayedComponents: .date
            )

            TextField("Summary (optional)", text: $summary, axis: .vertical)
                .lineLimit(2...5)

            Picker("Set request status to", selection: $newStatusKey) {
                Text("Leave Unchanged").tag(String?.none)
                ForEach(environment.statusCatalog.definitions, id: \.key) { definition in
                    Text(definition.name).tag(String?.some(definition.key))
                }
            }
        } onConfirm: {
            environment.workflow.recordAppealDecision(
                appeal,
                outcome: outcome,
                on: decidedOn,
                summary: summary,
                newRequestStatusKey: newStatusKey,
                context: modelContext
            )
        }
        .onChange(of: outcome, initial: true) {
            newStatusKey = outcome.suggestedRequestStatus.rawValue
        }
    }
}
