//
//  RequestTrackingSection.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The end-to-end tracking card on a request: who it went to and how,
//  when, under what receipt, when the statute (or the agency) says it's
//  due, what has come back, and when to follow up.
//

import SwiftData
import SwiftUI

struct RequestTrackingSection: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest
    @State private var isPickingFollowUp = false
    @State private var followUpDraft = Date.now

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                DetailSectionHeader(title: "Tracking", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                if !request.registerID.isEmpty {
                    ReferenceNumberChip(number: request.registerID)
                }
            }

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 8) {
                row("Agency", request.agency?.displayName ?? request.municipality)
                row("Channel", channelText)
                row("Filed", request.submittedAt?.custodianDateText ?? "Not yet submitted")
                row("Receipt / case no.", request.confirmationNumber.isEmpty ? "None on file" : request.confirmationNumber)
                if !request.topic.isEmpty {
                    row("Topic", request.topic)
                }
                if !request.identifiers.isEmpty {
                    row("Identifiers", request.identifiers)
                }
                row("Statutory due", statutoryText)
                if let stated = request.agencyStatedDueAt {
                    row("Agency says due", stated.custodianDateText)
                }
                if let due = request.effectiveDueDate, let basis = request.dueDateBasis, basis != .statutory {
                    row("Due", "\(due.custodianDateText), end of day (\(basis.displayName.lowercased()))")
                }
                GridRow {
                    label("Status")
                    StatusBadgeView(statusKey: request.statusKey)
                }
                row("Last reply", request.lastReplyAt?.custodianDateText ?? "None recorded")
                GridRow {
                    label("Follow up")
                    followUpControl
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
        guard let law else { return "No statutory clock" }
        let window = "\(law.terminology.statuteShortName), \(law.responsePeriod.displayText)"
        guard let due = request.statutoryDueAt else { return window }
        return "\(due.custodianDateText) (\(window))"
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
                Divider()
                SnoozeFollowUpMenu(requests: [request])
            } label: {
                Image(systemName: "calendar.badge.plus")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Snooze the follow-up, or set its date by hand")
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
}

// MARK: - Shared chips

/// A request's own reference number ("R-042"), in tabular figures.
struct ReferenceNumberChip: View {
    let number: String

    var body: some View {
        Text(number)
            .font(.caption.monospacedDigit().weight(.medium))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(Color.accentColor)
            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
            .help("Reference number \(number)")
            .accessibilityLabel("Reference number \(number)")
    }
}

/// The Reference No. text field, with the request already using the
/// number named beneath it. Shared by the New Request sheet and the
/// inspector so both say the same thing.
struct ReferenceNumberField: View {
    @Binding var number: String
    let takenBy: RecordsRequest?
    /// Runs on Return and when the field loses focus.
    var onCommit: () -> Void = {}
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            TextField("Reference No.", text: $number, prompt: Text("Optional, e.g. R-042"))
                .focused($isFocused)
                .onSubmit(onCommit)
                .onChange(of: isFocused) { _, focused in
                    if !focused { onCommit() }
                }
                .help("Your own number for this request, separate from the agency's confirmation number")
            if let takenBy {
                Label("Already used by “\(takenBy.displayTitle)”", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(2)
            }
        }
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
