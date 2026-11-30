//
//  RequestActionSheets.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Focused sheets for lifecycle moments: submission, extensions, responses,
//  fees, and custom milestones. Each funnels through RequestWorkflowService
//  so the timeline and deadlines stay authoritative.
//

import SwiftData
import SwiftUI

// MARK: - Mark Submitted

struct SubmitRequestSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let request: RecordsRequest

    @State private var submittedOn = Date.now
    @State private var method: SubmissionMethod = .email
    @State private var confirmationNumber = ""

    var body: some View {
        SheetScaffold(title: "Mark Submitted", confirmTitle: "Mark Submitted") {
            DatePicker("Date submitted", selection: $submittedOn, displayedComponents: .date)
            Picker("Method", selection: $method) {
                ForEach(SubmissionMethod.allCases) { method in
                    Label(method.displayName, systemImage: method.systemImage).tag(method)
                }
            }
            TextField("Confirmation number (optional)", text: $confirmationNumber)

            if let due = environment.deadlineEngine.statutoryDueDate(
                forSubmissionOn: submittedOn,
                lawID: request.lawID
            ) {
                LabeledContent("Response due") {
                    Text(due.custodianDateText)
                        .fontWeight(.medium)
                }
            }
        } onConfirm: {
            environment.workflow.markSubmitted(
                request,
                on: submittedOn,
                method: method,
                confirmationNumber: confirmationNumber,
                context: modelContext
            )
        }
        .onAppear { method = request.submissionMethod }
    }
}

// MARK: - Extension

struct ExtensionSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest

    /// Empty = custom date; otherwise a statutory tier's id.
    @State private var tierID = ""
    @State private var newDate = Date.now
    @State private var noticeOn = Date.now
    @State private var note = ""

    private var tiers: [ExtensionTier] {
        environment.lawRegistry.law(id: request.lawID)?.extensionTiers ?? []
    }

    private var selectedTier: ExtensionTier? {
        tiers.first { $0.id == tierID }
    }

    /// Late notice under the 2024 amendments = deemed-denial evidence.
    private var noticeIsLate: Bool {
        guard selectedTier?.requiresNoticeWithinOriginalWindow == true,
              let originalDue = request.statutoryDueAt else { return false }
        return Calendar.current.startOfDay(for: noticeOn)
            > Calendar.current.startOfDay(for: originalDue)
    }

    var body: some View {
        SheetScaffold(title: "Grant Extension", confirmTitle: "Record Extension") {
            if !tiers.isEmpty {
                Picker("Reason", selection: $tierID) {
                    Text("Custom date").tag("")
                    ForEach(tiers) { tier in
                        Text(tier.name).tag(tier.id)
                    }
                }
                .onChange(of: tierID) { applyTierDate() }
            }

            DatePicker("New response date", selection: $newDate, displayedComponents: .date)
                .disabled(selectedTier != nil)

            if let tier = selectedTier {
                Text("\(tier.citation) — \(tier.note)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                DatePicker("Custodian's notice received", selection: $noticeOn, displayedComponents: .date)
                    .onChange(of: noticeOn) { applyTierDate() }
                if noticeIsLate {
                    Label(
                        lateNoticeWarning(for: tier),
                        systemImage: "exclamationmark.triangle"
                    )
                    .font(.caption)
                    .foregroundStyle(.orange)
                }
            }

            TextField("Note (optional)", text: $note, axis: .vertical)
                .lineLimit(2...4)
        } onConfirm: {
            environment.workflow.grantExtension(
                request,
                until: newDate,
                tier: selectedTier,
                noticeOn: selectedTier != nil ? noticeOn : nil,
                note: note,
                context: modelContext
            )
        }
        .onAppear {
            newDate = Calendar.current.date(byAdding: .day, value: 7, to: request.effectiveDueDate ?? .now) ?? .now
        }
    }

    /// A statutory tier fixes the date: its window counted from its anchor
    /// (submission, the notice, or the original deadline).
    private func applyTierDate() {
        guard let tier = selectedTier, let submitted = request.submittedAt else { return }
        if let due = environment.deadlineEngine.extensionDueDate(
            forSubmissionOn: submitted, tier: tier, lawID: request.lawID, noticeOn: noticeOn
        ) {
            newDate = due
        }
    }

    private func lateNoticeWarning(for tier: ExtensionTier) -> String {
        ["Notice arrived after the original deadline. Record it anyway.", tier.lateNoticeConsequence]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

// MARK: - Response

struct ResponseSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest

    @State private var outcome: ResponseOutcome = .complete
    @State private var summary = ""
    @State private var receivedOn = Date.now

    var body: some View {
        SheetScaffold(title: "Record Response", confirmTitle: "Record") {
            Picker("Outcome", selection: $outcome) {
                ForEach(ResponseOutcome.allCases) { outcome in
                    Text(outcome.displayName).tag(outcome)
                }
            }
            .pickerStyle(.inline)

            // A response can't predate the request it answers; an earlier
            // date would make response-time statistics negative.
            DatePicker(
                "Date received",
                selection: $receivedOn,
                in: Calendar.current.startOfDay(for: request.submittedAt ?? .distantPast)...,
                displayedComponents: .date
            )

            TextField(promptText, text: $summary, axis: .vertical)
                .lineLimit(3...6)
        } onConfirm: {
            environment.workflow.recordResponse(
                request,
                outcome: outcome,
                summary: summary,
                on: receivedOn,
                context: modelContext
            )
        }
    }

    private var promptText: String {
        switch outcome {
        case .complete: "What was received?"
        case .partial: "What was received so far?"
        case .noRecords: "The agency's explanation, if any"
        case .denied: "Grounds cited for the denial"
        }
    }
}

// MARK: - Fee

struct FeeSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest

    @State private var amountText = ""
    @State private var kind: FeeKind = .charged
    @State private var note = ""

    private var amount: Decimal? {
        MoneyInput.amount(from: amountText)
    }

    var body: some View {
        SheetScaffold(title: "Add Fee", confirmTitle: "Add Fee", confirmDisabled: amount == nil) {
            TextField("Amount", text: $amountText, prompt: Text("0.00"))
            Picker("Type", selection: $kind) {
                ForEach(FeeKind.allCases) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }
            TextField("Note (optional)", text: $note)
            FOIAFeeLimitationNote(request: request)
        } onConfirm: {
            if let amount {
                environment.workflow.addFee(amount: amount, kind: kind, note: note, to: request, context: modelContext)
            }
        }
    }
}

// MARK: - Milestone

struct MilestoneSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest

    @State private var title = ""
    @State private var detail = ""
    @State private var date = Date.now

    var body: some View {
        SheetScaffold(
            title: "Add Milestone",
            confirmTitle: "Add",
            confirmDisabled: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        ) {
            TextField("Title", text: $title, prompt: Text("e.g. Called the clerk's office"))
            DatePicker("Date", selection: $date)
            TextField("Details (optional)", text: $detail, axis: .vertical)
                .lineLimit(2...4)
        } onConfirm: {
            environment.workflow.addMilestone(
                title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                detail: detail.trimmingCharacters(in: .whitespacesAndNewlines),
                date: date,
                to: request,
                context: modelContext
            )
        }
    }
}

// MARK: - Shared scaffold

/// Consistent chrome for small action sheets: grouped form, Cancel/Confirm
/// footer, sensible default size.
struct SheetScaffold<Content: View>: View {
    @Environment(\.dismiss) private var dismiss

    var title: String
    var confirmTitle: String
    var confirmDisabled: Bool = false
    @ViewBuilder var content: Content
    var onConfirm: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.headline)
                .padding(.top, 18)

            Form {
                content
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(confirmTitle) {
                    onConfirm()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(confirmDisabled)
            }
            .padding()
        }
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}
