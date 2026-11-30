//
//  RequestTrackingSection.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The end-to-end tracking card on a request: who it went to and how,
//  when, under what receipt, when the statute (or the agency) says it's
//  due, what has come back, when to follow up, and where its files live
//  in the Hub. Register-sourced fields appear once the records register
//  has been synced; everything else works for hand-entered requests too.
//

import SwiftData
import SwiftUI

struct RequestTrackingSection: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest
    @State private var isPickingFollowUp = false
    @State private var followUpDraft = Date.now
    @State private var missingHubPath: String?

    /// Register and Hub fields are the author's own; hidden unless the
    /// `VesperPlumbing` flag is set.
    private var plumbing: Bool { environment.settings.vesperPlumbing }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                DetailSectionHeader(title: "Tracking", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                if plumbing, !request.registerID.isEmpty {
                    RegisterIDChip(registerID: request.registerID)
                        .help("Row \(request.registerID) of the records register")
                }
            }

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 8) {
                row("Agency", request.agency?.displayName ?? request.municipality)
                row("Channel", channelText)
                row("Filed", request.submittedAt?.custodianDateText ?? "Not yet submitted")
                row("Receipt / case no.", request.confirmationNumber.isEmpty ? "None on file" : request.confirmationNumber)
                row("Statutory due", statutoryText)
                if let stated = request.agencyStatedDueAt {
                    row("Agency says due", stated.custodianDateText)
                }
                GridRow {
                    label("Status")
                    VStack(alignment: .leading, spacing: 3) {
                        StatusBadgeView(statusKey: request.statusKey)
                        if plumbing, !request.registerStatusNote.isEmpty {
                            Text(request.registerStatusNote)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                row("Last reply", request.lastReplyAt?.custodianDateText ?? "None recorded")
                GridRow {
                    label("Follow up")
                    followUpControl
                }
                if plumbing, !relatedIDs.isEmpty {
                    GridRow {
                        label("Builds on")
                        HStack(spacing: 6) {
                            ForEach(relatedIDs, id: \.self) { id in
                                Button {
                                    openRegisterRow(id)
                                } label: {
                                    RegisterIDChip(registerID: id)
                                }
                                .buttonStyle(.plain)
                                .help("Open \(id)")
                            }
                        }
                    }
                }
                if plumbing, !request.fileReferenceList.isEmpty {
                    GridRow {
                        label("Files & mail")
                        hubFiles
                    }
                }
                if plumbing, !classification.isEmpty {
                    row("Register", classification)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .alert("File not found", isPresented: Binding(
            get: { missingHubPath != nil },
            set: { if !$0 { missingHubPath = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("“\(missingHubPath ?? "")” isn't in the Hub folder chosen in Settings → Register.")
        }
    }

    // MARK: Rows

    private func label(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
            .gridColumnAlignment(.trailing)
    }

    private func row(_ title: String, _ value: String) -> some View {
        GridRow {
            label(title)
            Text(value.isEmpty ? "—" : value)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var channelText: String {
        var parts = [request.submissionMethod.displayName]
        let detail = request.channelDetail.trimmingCharacters(in: .whitespaces)
        if !detail.isEmpty, detail.caseInsensitiveCompare(request.submissionMethod.rawValue) != .orderedSame {
            parts[0] += " (\(detail))"
        }
        if !request.recipient.isEmpty { parts.append(request.recipient) }
        return parts.joined(separator: " · ")
    }

    private var law: (any PublicRecordsLaw)? {
        environment.lawRegistry.law(id: request.lawID)
    }

    private var statutoryText: String {
        guard let law else { return "No US statutory clock" }
        let window = "\(law.terminology.statuteShortName), \(law.responsePeriod.displayText)"
        guard let due = request.statutoryDueAt else { return window }
        return "\(due.custodianDateText) (\(window))"
    }

    private var classification: String {
        // Type and kind are register vocabulary ("archive-enquiry"); the
        // topic is a proper name ("KXYZ") and is shown as written.
        let words = [request.requestTypeRaw, request.requestKindRaw]
            .filter { !$0.isEmpty }
            .map { $0.replacingOccurrences(of: "-", with: " ").capitalized(with: .current) }
        return (words + [request.topic].filter { !$0.isEmpty }).joined(separator: " · ")
    }

    private var relatedIDs: [String] {
        request.relatedRegisterIDList
    }

    // MARK: Follow-up

    private var followUpDate: Date? {
        environment.deadlineEngine.followUpDate(for: request, statusCatalog: environment.statusCatalog)
    }

    @ViewBuilder
    private var followUpControl: some View {
        HStack(spacing: 8) {
            if let date = followUpDate {
                FollowUpBadge(
                    date: date,
                    businessDays: environment.deadlineEngine.businessDaysUntilFollowUp(date, lawID: request.lawID)
                )
                Text(date.custodianDateText)
                if request.followUpOverrideAt != nil {
                    Text("(set by hand)")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            } else {
                Text(environment.statusCatalog.isOpen(request.statusKey) ? "—" : "Nothing owed")
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Menu {
                Button("Set Follow-Up Date…") {
                    followUpDraft = followUpDate ?? .now
                    isPickingFollowUp = true
                }
                if request.followUpOverrideAt != nil {
                    Button("Use Computed Date") {
                        setFollowUpOverride(nil)
                    }
                }
            } label: {
                Image(systemName: "calendar.badge.plus")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Set or clear a follow-up date by hand")
            .popover(isPresented: $isPickingFollowUp, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    DatePicker("Follow up on", selection: $followUpDraft, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                    HStack {
                        Spacer()
                        Button("Cancel") { isPickingFollowUp = false }
                        Button("Set") {
                            setFollowUpOverride(followUpDraft)
                            isPickingFollowUp = false
                        }
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(14)
            }
        }
    }

    private func setFollowUpOverride(_ date: Date?) {
        environment.workflow.setFollowUpOverride(request, to: date, context: modelContext)
    }

    // MARK: Hub files

    @ViewBuilder
    private var hubFiles: some View {
        let references = request.fileReferenceList
        let hasHub = environment.settings.hubFolderBookmark != nil
        VStack(alignment: .leading, spacing: 4) {
            ForEach(references, id: \.self) { reference in
                if RecordsRegister.hubPaths(in: reference).isEmpty {
                    Text(reference)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                } else {
                    Button {
                        if !environment.revealHubPath(reference) { missingHubPath = reference }
                    } label: {
                        Label(displayName(forHubPath: reference), systemImage: reference.hasSuffix("/") ? "folder" : "doc")
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .buttonStyle(.link)
                    .disabled(!hasHub)
                    .help(hasHub ? reference : "Choose the Hub folder in Settings → Register to open \(reference)")
                }
            }
        }
    }

    private func displayName(forHubPath path: String) -> String {
        let components = path.split(separator: "/").map(String.init)
        return components.suffix(2).joined(separator: " › ")
    }

    private func openRegisterRow(_ id: String) {
        let descriptor = FetchDescriptor<RecordsRequest>(predicate: #Predicate { $0.registerID == id })
        if let match = try? modelContext.fetch(descriptor).first {
            appState.open(match)
        }
    }
}

// MARK: - Shared chips

/// The register's R-number, set in the brand's tabular style.
struct RegisterIDChip: View {
    let registerID: String

    var body: some View {
        Text(registerID)
            .font(.caption.monospacedDigit().weight(.medium))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(Color.accentColor)
            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
    }
}

/// Follow-up countdown: neutral while it's ahead, orange when near or
/// due today, red once it's past — the same urgency scale as deadlines.
struct FollowUpBadge: View {
    let date: Date
    /// Business days until the follow-up date (negative once past), from
    /// `DeadlineEngine.businessDaysUntilFollowUp` — the unit every
    /// deadline badge uses.
    let businessDays: Int
    /// Lists show just "Follow up" (color carries the urgency; the date is
    /// in the tooltip); detail views spell out the countdown.
    var compact = false

    var body: some View {
        Label(compact ? "Follow up" : text(businessDays), systemImage: "arrowshape.turn.up.right")
            .font(.caption.weight(.medium))
            .badgeCapsule(color(businessDays))
            .help(helpText)
    }

    private var helpText: String {
        switch businessDays {
        case ..<0: "Follow up was due \(date.custodianDateText), \(-businessDays) business day\(businessDays == -1 ? "" : "s") ago"
        case 0: "Follow up today"
        default: "Follow up on \(date.custodianDateText), in \(businessDays) business day\(businessDays == 1 ? "" : "s")"
        }
    }

    private func text(_ days: Int) -> String {
        switch days {
        case ..<(-1): "Follow up · \(-days) days late"
        case -1: "Follow up · 1 day late"
        case 0: "Follow up today"
        case 1: "Follow up in 1 day"
        default: "Follow up in \(days) days"
        }
    }

    private func color(_ days: Int) -> Color {
        switch days {
        case ..<0: .red
        case 0...2: .orange
        default: .secondary
        }
    }
}
