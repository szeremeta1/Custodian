//
//  ReplyReviewSheet.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Response intake on screen. A reply dropped on a request is filed, read
//  on this Mac, and a banner at the top of the request says what it
//  suggests. The Review Reply sheet lists each suggested change with the
//  words it came from; nothing is ticked to begin with, values can be
//  corrected, and only what is ticked is applied.
//

import SwiftData
import SwiftUI

// MARK: - Banner

/// Says, at the top of a request, that a reply dropped on it suggests
/// changes, with the way to review them or set them aside.
struct ReplySuggestionBanner: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState

    let request: RecordsRequest
    let readings: [ReplyReading]

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "doc.text.magnifyingglass")
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(ReplyReading.summary(of: readings))
                    .font(.headline)
                    .lineLimit(2)
                Text("Nothing changes until you review them.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Button("Dismiss") {
                environment.intake.dismissSuggestions(for: request)
            }
            .help("Set these suggestions aside. The reply stays filed, and you can read it again from its context menu.")
            Button("Review…") {
                appState.replyReview = ReplyReview(request: request, readings: readings)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(12)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Sheet

struct ReplyReviewSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let review: ReplyReview
    @State private var model: ReplyReviewModel

    init(review: ReplyReview) {
        self.review = review
        _model = State(initialValue: ReplyReviewModel(readings: review.readings))
    }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            Text("Review Reply")
                .font(.headline)
                .padding(.top, 18)

            if model.replies.isEmpty {
                ContentUnavailableView(
                    "Nothing to Update",
                    systemImage: "doc.text.magnifyingglass",
                    description: Text("Custodian found no date, fee, exemption, page count or outcome here that this request doesn't already record.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Form {
                    ForEach($model.replies) { $reply in
                        ReplyReviewSection(reply: $reply, lawID: review.request.lawID)
                    }
                }
                .formStyle(.grouped)
            }

            Divider()

            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(applyTitle) {
                    model.apply(to: review.request, intake: environment.intake, context: modelContext)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!model.canApply)
            }
            .padding()
        }
        .frame(width: 520, height: model.replies.isEmpty ? 280 : 540)
    }

    private var applyTitle: String {
        switch model.acceptedCount {
        case 0: "Apply"
        case 1: "Apply 1 Update"
        default: "Apply \(model.acceptedCount) Updates"
        }
    }
}

/// One reply in the sheet: its date, then each change it suggests.
private struct ReplyReviewSection: View {
    @Binding var reply: ReplyReviewModel.Reply
    let lawID: String

    var body: some View {
        Section {
            DatePicker("Reply dated", selection: $reply.replyDate, displayedComponents: .date)
                .help("Changes are recorded as of this day")
            ForEach($reply.items) { $item in
                ReplyProposalRow(item: $item, lawID: lawID)
            }
        } header: {
            Label(reply.reading.documentName, systemImage: reply.reading.kind.systemImage)
                .lineLimit(1)
                .truncationMode(.middle)
        } footer: {
            Text("Read on this Mac. Tick what is right, and correct anything that was misread.")
        }
    }
}

/// One suggested change: a switch, the words it came from, and its
/// values to correct once it is switched on.
private struct ReplyProposalRow: View {
    @Environment(AppEnvironment.self) private var environment

    @Binding var item: ReplyReviewModel.Item
    let lawID: String

    var body: some View {
        Toggle(isOn: $item.isAccepted) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ReplyWording.title(for: item.change, lawID: lawID, laws: environment.lawRegistry))
                    if !item.evidence.isEmpty {
                        Text("“\(item.evidence)”")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                    }
                }
            } icon: {
                Image(systemName: ReplyWording.symbol(for: item.change))
                    .foregroundStyle(.secondary)
            }
        }
        if item.isAccepted {
            ReplyProposalEditor(item: $item)
        }
    }
}

/// The values of a switched-on change, where it has any to correct.
private struct ReplyProposalEditor: View {
    @Binding var item: ReplyReviewModel.Item

    var body: some View {
        switch item.change {
        case .extend:
            DatePicker("New response date", selection: $item.date, displayedComponents: .date)
        case .statedDue:
            DatePicker("Agency's date", selection: $item.date, displayedComponents: .date)
        case .fee:
            TextField("Amount", value: $item.amount, format: .number.precision(.fractionLength(2)))
            Picker("Type", selection: $item.feeKind) {
                ForEach(FeeKind.allCases) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }
        case .release:
            TextField("Released in full", value: $item.pages.releasedInFull, format: .number)
            TextField("Released in part", value: $item.pages.releasedInPart, format: .number)
            TextField("Withheld", value: $item.pages.withheld, format: .number)
        case .respond:
            Picker("Outcome", selection: $item.outcome) {
                ForEach(ResponseOutcome.allCases) { outcome in
                    Text(outcome.displayName).tag(outcome)
                }
            }
        case .acknowledge, .exemption:
            EmptyView()
        }
    }
}
