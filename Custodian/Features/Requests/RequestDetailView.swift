//
//  RequestDetailView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The full request canvas: header with lifecycle actions, request text,
//  attachments, correspondence, notes, fees, and the timeline. Structured
//  metadata editing lives in the inspector.
//

import SwiftData
import SwiftUI

struct RequestDetailView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Bindable var request: RecordsRequest

    @State private var isSubmitSheetPresented = false
    @State private var isExtensionSheetPresented = false
    @State private var isTollingSheetPresented = false
    @State private var isFilingHelperPresented = false
    @State private var isResponseSheetPresented = false
    @State private var isFeeSheetPresented = false
    @State private var isMilestoneSheetPresented = false
    @State private var isContactSheetPresented = false
    @State private var isFollowUpLogPresented = false
    @State private var isLinkSheetPresented = false
    @State private var isReleaseSheetPresented = false
    @State private var isFollowUpPresented = false
    @State private var isStartAppealPresented = false
    @State private var isVerifyingFiles = RequestDetailView.demoSheet == "verify"
    @State private var isExportingEvidence = RequestDetailView.demoSheet == "evidence"
    @State private var isExportingAppealPacket = RequestDetailView.demoSheet == "appeal-packet"
    @State private var isCoverSheetPresented = false
    @State private var newNoteText = ""
    @State private var isAddingCustomExemption = false
    @State private var customExemptionText = ""

    /// A demo launch can open one of these sheets for a screenshot.
    private static var demoSheet: String? {
        #if DEBUG
        DemoLibrary.isRequested ? DemoLibrary.argument("-demoRequestSheet") : nil
        #else
        nil
        #endif
    }

    var body: some View {
        @Bindable var appState = appState
        let assessment = environment.agenda.assessment(for: request)

        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if request.isArchived {
                    ArchivedRequestBanner(request: request)
                }

                let replies = environment.intake.suggestions(for: request)
                if !replies.isEmpty {
                    ReplySuggestionBanner(request: request, readings: replies)
                }

                header(assessment: assessment)

                if request.submittedAt != nil || !request.registerID.isEmpty {
                    RequestTrackingSection(request: request)
                }

                if let appeal = request.currentAppeal {
                    AppealCardView(request: request, appeal: appeal)
                }

                if let batch = request.batch {
                    BatchMembershipRow(batch: batch)
                }

                LinkedRequestsSection(request: request)

                requestTextSection

                AttachmentSectionView(request: request)

                emailSection

                notesSection

                feesSection

                ReleaseLedgerSection(request: request)

                exemptionsSection

                RequestTimelineView(
                    request: request,
                    isMilestoneSheetPresented: $isMilestoneSheetPresented,
                    isContactSheetPresented: $isContactSheetPresented,
                    isFollowUpLogPresented: $isFollowUpLogPresented,
                    canLogFollowUp: request.submittedAt != nil
                )
            }
            .padding(24)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(request.displayTitle)
        .navigationSubtitle(request.agency?.displayName ?? "")
        .focusedSceneValue(\.requestActions, commandActions)
        .focusedSceneValue(\.printCommand, PrintCommand(
            subject: "Case File",
            print: { environment.printing.present(environment.printing.caseFileJob(for: request)) },
            saveAsPDF: { environment.printing.saveAsPDF(environment.printing.caseFileJob(for: request)) }
        ))
        .inspector(isPresented: $appState.isInspectorPresented) {
            RequestInspectorView(request: request)
                .inspectorColumnWidth(min: 260, ideal: 300, max: 360)
        }
        .toolbar {
            ToolbarItemGroup {
                Button {
                    generateDocuments()
                } label: {
                    Label("Generate", systemImage: "wand.and.stars")
                }
                .help("Generate a letter from this request")

                Button {
                    emailCustodian()
                } label: {
                    Label("Email", systemImage: "envelope")
                }
                .help("Email the records custodian")
                .disabled((request.agency?.email ?? "").isEmpty)

                if let portal = request.agency?.submissionPortalURL {
                    Button {
                        openPortal(portal)
                    } label: {
                        Label("Portal", systemImage: "rectangle.portrait.and.arrow.forward")
                    }
                    .help("Copies the generated request letter and opens the agency's submission portal")
                }

                Button {
                    isFilingHelperPresented = true
                } label: {
                    Label("Filing Helper", systemImage: "list.clipboard")
                }
                .help("Copy each answer an online request form asks for, and open FOIA.gov or the agency's portal")

                if environment.intelligence != nil {
                    Button {
                        isFollowUpPresented = true
                    } label: {
                        Label("Draft Follow-Up", systemImage: "sparkles")
                    }
                    .help("Apple Intelligence drafts a follow-up on this Mac; you review before sending")
                    .disabled(request.submittedAt == nil)
                }

                Menu {
                    Button("Case File…") { printCaseFile() }
                    Button("Document Index…") { printDocumentIndex() }
                    Button("Fax or Mail Cover Sheet…") { isCoverSheetPresented = true }
                    Divider()
                    Button("Save Case File as PDF…") { saveCaseFileAsPDF() }
                } label: {
                    Label("Print", systemImage: "printer")
                }
                .help("Print this request's case file, document index or a cover sheet")

                ArchiveToolbarButton(request: request)

                Spacer()

                Button {
                    appState.isInspectorPresented.toggle()
                } label: {
                    Label("Inspector", systemImage: "sidebar.trailing")
                }
                .help("Show or hide the inspector")
            }
        }
        .sheet(isPresented: $isSubmitSheetPresented) { SubmitRequestSheet(request: request) }
        .sheet(isPresented: $isExtensionSheetPresented) { ExtensionSheet(request: request) }
        .sheet(isPresented: $isTollingSheetPresented) { TollingSheet(request: request) }
        .sheet(isPresented: $isFilingHelperPresented) { FilingHelperSheet(request: request) }
        .sheet(isPresented: $isResponseSheetPresented) { ResponseSheet(request: request) }
        .sheet(isPresented: $isFeeSheetPresented) { FeeSheet(request: request) }
        .sheet(isPresented: $isMilestoneSheetPresented) { MilestoneSheet(request: request) }
        .sheet(isPresented: $isContactSheetPresented) { LogContactSheet(request: request) }
        .sheet(isPresented: $isFollowUpLogPresented) { LogFollowUpSheet(request: request) }
        .sheet(isPresented: $isLinkSheetPresented) { LinkRequestSheet(request: request) }
        .sheet(isPresented: $isReleaseSheetPresented) { ReleaseSheet(request: request, entry: nil) }
        .sheet(isPresented: $isFollowUpPresented) { FollowUpSheet(request: request) }
        .sheet(isPresented: $isStartAppealPresented) { StartAppealSheet(request: request) }
        .sheet(isPresented: $isVerifyingFiles) { IntegrityCheckSheet(request: request) }
        .sheet(isPresented: $isExportingEvidence) { EvidencePackageSheet(request: request) }
        .sheet(isPresented: $isExportingAppealPacket) { AppealPacketSheet(request: request) }
        .sheet(isPresented: $isCoverSheetPresented) { CoverSheetSheet(request: request) }
        .sheet(item: $appState.replyReview) { ReplyReviewSheet(review: $0) }
        .dropDestination(for: URL.self) { urls, _ in
            // Filed as always, then read: a reply's dates, fees and
            // outcome are suggested, never applied.
            let intake = environment.intake
            let context = modelContext
            Task {
                await intake.attachReplies(urls, to: request, context: context)
            }
            return true
        }
        .onChange(of: request.persistentModelID) {
            // A draft note typed for one request must not follow the
            // selection to another.
            newNoteText = ""
        }
    }

    // MARK: Header

    @ViewBuilder
    private func header(assessment: DeadlineAssessment) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Title", text: trackedText(\.title), prompt: Text("Untitled Request"))
                .textFieldStyle(.plain)
                .font(.system(.largeTitle, design: .default, weight: .bold))

            HStack(spacing: 8) {
                statusMenu
                DeadlineBadgeView(assessment: assessment)

                // The same assessment as the badge: a resolved request has
                // no running clock, so it shows no due date here.
                if let due = assessment.dueDate {
                    Text("Due \(due.custodianDateText)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if assessment.dueDate != nil, request.hasManualDeadlineOverride {
                    Text("(manual override)")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Spacer()
            }

            if !request.tagList.isEmpty {
                HStack(spacing: 4) {
                    ForEach(request.tagList) { tag in
                        TagChipView(tag: tag)
                    }
                }
            }

            // Lifecycle action bar — the natural next steps, in order.
            HStack(spacing: 10) {
                if request.submittedAt == nil {
                    Button {
                        isSubmitSheetPresented = true
                    } label: {
                        Label("Mark Submitted…", systemImage: "paperplane")
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button {
                        isResponseSheetPresented = true
                    } label: {
                        Label("Record Response…", systemImage: "tray.and.arrow.down")
                    }
                    Button {
                        isExtensionSheetPresented = true
                    } label: {
                        Label("Grant Extension…", systemImage: "calendar.badge.clock")
                    }
                    if canRecordTolling {
                        Button {
                            isTollingSheetPresented = true
                        } label: {
                            Label("Record Tolling…", systemImage: "pause.circle")
                        }
                        .help("The agency stopped the clock while it waited for your answer")
                    }
                }
                Button {
                    isFeeSheetPresented = true
                } label: {
                    Label("Add Fee…", systemImage: "dollarsign.circle")
                }
                if canStartAppeal {
                    Button {
                        isStartAppealPresented = true
                    } label: {
                        Label("Appeal…", systemImage: "arrow.uturn.up")
                    }
                }
            }
            .controlSize(.regular)
        }
    }

    /// The Request menu's actions, available under the same conditions as
    /// the buttons on this screen.
    private var commandActions: RequestCommandActions {
        let submitted = request.submittedAt != nil
        let hasIntelligence = environment.intelligence != nil
        let hasCustodianEmail = !(request.agency?.email ?? "").isEmpty
        let archiving = RequestArchiver(environment: environment, appState: appState, context: modelContext)
            .commandActions(for: [request])
        return RequestCommandActions(
            markSubmitted: submitted ? nil : { isSubmitSheetPresented = true },
            recordResponse: submitted ? { isResponseSheetPresented = true } : nil,
            grantExtension: submitted ? { isExtensionSheetPresented = true } : nil,
            recordTolling: canRecordTolling ? { isTollingSheetPresented = true } : nil,
            addFee: { isFeeSheetPresented = true },
            recordRelease: { isReleaseSheetPresented = true },
            logContact: { isContactSheetPresented = true },
            logFollowUp: submitted ? { isFollowUpLogPresented = true } : nil,
            linkRequest: { isLinkSheetPresented = true },
            startAppeal: canStartAppeal ? { isStartAppealPresented = true } : nil,
            draftFollowUp: hasIntelligence && submitted ? { isFollowUpPresented = true } : nil,
            snoozeFollowUp: environment.agenda.isFollowUpDue(request) ? { snooze in
                environment.workflow.snoozeFollowUp(request, for: snooze, context: modelContext)
            } : nil,
            emailCustodian: hasCustodianEmail ? { emailCustodian() } : nil,
            generateLetter: { generateDocuments() },
            openFilingHelper: { isFilingHelperPresented = true },
            verifyFiles: { isVerifyingFiles = true },
            exportEvidence: { isExportingEvidence = true },
            exportAppealPacket: { isExportingAppealPacket = true },
            printCaseFile: { printCaseFile() },
            printDocumentIndex: { printDocumentIndex() },
            printCoverSheet: { isCoverSheetPresented = true },
            duplicate: {
                appState.selectedRequest = environment.workflow.duplicate(request, context: modelContext)
            },
            archive: archiving.archive,
            unarchive: archiving.unarchive
        )
    }

    private func printCaseFile() {
        environment.printing.present(environment.printing.caseFileJob(for: request))
    }

    private func saveCaseFileAsPDF() {
        environment.printing.saveAsPDF(environment.printing.caseFileJob(for: request))
    }

    private func printDocumentIndex() {
        environment.printing.present(environment.printing.documentIndexJob(for: request))
    }

    /// Tolling applies once the clock is running, under a law that allows
    /// the agency to stop it (FOIA).
    private var canRecordTolling: Bool {
        guard request.submittedAt != nil, request.effectiveDueDate != nil else { return false }
        return environment.lawRegistry.law(id: request.lawID)?.tollingRules.isEmpty == false
    }

    /// Appeals begin from a resolution (denied, no records, completed
    /// inadequately, closed) with no appeal already in play. An Appealed
    /// request whose appeal concluded may appeal again — GRC first, then
    /// Superior Court is a normal progression.
    private var canStartAppeal: Bool {
        guard request.activeAppeal == nil else { return false }
        return BuiltInStatus(rawValue: request.statusKey)?.isResolution == true
            || request.statusKey == BuiltInStatus.appealed.rawValue
    }

    private var statusMenu: some View {
        Menu {
            ForEach(environment.statusCatalog.definitions, id: \.key) { definition in
                Button {
                    environment.workflow.changeStatus(request, to: definition.key, context: modelContext)
                } label: {
                    if definition.key == request.statusKey {
                        Label(definition.name, systemImage: "checkmark")
                    } else {
                        Text(definition.name)
                    }
                }
            }
        } label: {
            StatusBadgeView(statusKey: request.statusKey)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    // MARK: Request text

    private var requestTextSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            DetailSectionHeader(title: "Records Requested", systemImage: "doc.text")
            TextEditor(text: trackedText(\.requestText))
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(minHeight: 120)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    // MARK: Emails

    private var emailSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            DetailSectionHeader(title: "Correspondence", systemImage: "envelope")

            if request.emailList.isEmpty {
                Text("Drag emails (.eml) from Mail or Outlook here to file them with this request.")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            } else {
                VStack(spacing: 0) {
                    ForEach(request.emailsByDate) { email in
                        EmailRowView(email: email)
                        Divider()
                    }
                }
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    // MARK: Notes

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            DetailSectionHeader(title: "Notes", systemImage: "note.text")

            HStack {
                TextField("Add a note…", text: $newNoteText, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addNote)
                Button("Add", action: addNote)
                    .disabled(newNoteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            ForEach(request.notesByDate) { note in
                NoteRowView(note: note)
            }
        }
    }

    // MARK: Fees

    @ViewBuilder
    private var feesSection: some View {
        if !request.feeList.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                DetailSectionHeader(title: "Fees", systemImage: "dollarsign.circle")

                VStack(spacing: 0) {
                    ForEach(request.feesByDate) { fee in
                        FeeRowView(fee: fee)
                        Divider()
                    }

                    let settlement = request.feeSettlement
                    feeTotalRow("Paid to date", settlement.paid)
                        .help("Payments less refunds")
                    if settlement.outstanding > 0 {
                        Divider()
                        feeTotalRow("Outstanding", settlement.outstanding)
                            .help("Charges not yet paid or waived")
                    }
                }
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                FOIAFeeLimitationNote(request: request)
            }
        }
    }

    private func feeTotalRow(_ title: String, _ amount: Decimal) -> some View {
        HStack {
            Text(title)
                .font(.callout.weight(.medium))
            Spacer()
            Text(Formatters.currencyText(amount))
                .font(.callout.weight(.semibold))
                .monospacedDigit()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: Exemptions

    /// The exemption ledger for this request. Surfaces once a claim exists
    /// or once the request is in denial/appeal territory, where recording
    /// claims is the next move.
    @ViewBuilder
    private var exemptionsSection: some View {
        if !request.exemptionList.isEmpty
            || request.statusKey == BuiltInStatus.denied.rawValue
            || request.statusKey == BuiltInStatus.partialResponse.rawValue
            || request.currentAppeal != nil {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    DetailSectionHeader(title: "Exemptions Cited", systemImage: "hand.raised")
                    Menu {
                        ForEach(exemptionCatalog) { descriptor in
                            Button(descriptor.name) {
                                environment.workflow.recordExemption(
                                    code: descriptor.id,
                                    name: descriptor.name,
                                    on: request,
                                    context: modelContext
                                )
                            }
                        }
                        if !exemptionCatalog.isEmpty { Divider() }
                        Button("Other…") { isAddingCustomExemption = true }
                    } label: {
                        Label("Record", systemImage: "plus")
                    }
                    .fixedSize()
                }

                if request.exemptionList.isEmpty {
                    Text("Record each exemption the \(law?.terminology.custodianTitle.lowercased() ?? "custodian") cites — the dashboard tracks your win rate per exemption.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(request.exemptionList.sorted(by: { $0.claimedOn < $1.claimedOn })) { claim in
                            ExemptionRowView(request: request, claim: claim)
                            Divider()
                        }
                    }
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            .alert("Record Exemption", isPresented: $isAddingCustomExemption) {
                TextField("Exemption cited (e.g. a statute)", text: $customExemptionText)
                Button("Record") {
                    let text = customExemptionText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty {
                        environment.workflow.recordExemption(
                            code: text, name: text, on: request, context: modelContext
                        )
                    }
                    customExemptionText = ""
                }
                Button("Cancel", role: .cancel) { customExemptionText = "" }
            } message: {
                Text("Record an exemption outside the catalog exactly as the agency cited it.")
            }
        }
    }

    private var exemptionCatalog: [ExemptionDescriptor] {
        environment.lawRegistry.law(id: request.lawID)?.exemptionCatalog ?? []
    }

    private var law: (any PublicRecordsLaw)? {
        environment.lawRegistry.law(id: request.lawID)
    }

    // MARK: Actions

    /// Binding to a free-text field on the request that also stamps
    /// `updatedAt`, so the list's recency sort tracks edits.
    private func trackedText(_ keyPath: ReferenceWritableKeyPath<RecordsRequest, String>) -> Binding<String> {
        Binding(
            get: { request[keyPath: keyPath] },
            set: {
                request[keyPath: keyPath] = $0
                request.updatedAt = .now
            }
        )
    }

    private func addNote() {
        let text = newNoteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        environment.workflow.addNote(text, to: request, context: modelContext)
        newNoteText = ""
    }

    private func generateDocuments() {
        appState.composeLetter(for: request)
    }

    /// Portals have no inbound API — the native hand-off is: composed
    /// letter on the clipboard, portal in the browser, paste. Falls back
    /// to the raw records description if no letter template exists for
    /// the request's law.
    private func openPortal(_ portal: URL) {
        let text = environment.generator.requestLetter(
            for: request, context: modelContext, settings: environment.settings
        ) ?? request.requestText
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        NSWorkspace.shared.open(portal)
    }

    private func emailCustodian() {
        guard let agency = request.agency else { return }
        let law = environment.lawRegistry.law(id: request.lawID)
        environment.email.compose(
            to: agency.email,
            subject: "\(law?.terminology.requestNoun ?? "Records Request"): \(request.displayTitle)",
            body: request.requestText,
            client: environment.settings.preferredEmailClient
        )
    }
}

// MARK: - Note row

private struct NoteRowView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    let note: Note

    @State private var isConfirmingDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(note.text)
                .textSelection(.enabled)
            Text(note.createdAt.custodianDateTimeText)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contextMenu {
            Button("Delete Note…", role: .destructive) {
                isConfirmingDelete = true
            }
        }
        .confirmationDialog("Delete this note?", isPresented: $isConfirmingDelete) {
            Button("Delete Note", role: .destructive) {
                environment.workflow.deleteNote(note, context: modelContext)
            }
        } message: {
            Text("The note is permanently removed. Its timeline entry is kept.")
        }
    }
}

// MARK: - Fee row

private struct FeeRowView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    let fee: FeeRecord

    @State private var isConfirmingDelete = false

    var body: some View {
        HStack {
            Text(fee.kind.displayName)
                .foregroundStyle(.secondary)
            if !fee.note.isEmpty {
                Text(fee.note)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Spacer()
            Text(Formatters.currencyText(fee.amount))
                .monospacedDigit()
            Text(fee.incurredAt.custodianDateText)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contextMenu {
            Button("Delete Fee…", role: .destructive) {
                isConfirmingDelete = true
            }
        }
        .confirmationDialog("Delete this fee?", isPresented: $isConfirmingDelete) {
            Button("Delete Fee", role: .destructive) {
                environment.workflow.deleteFee(fee, context: modelContext)
            }
        } message: {
            Text("The \(Formatters.currencyText(fee.amount)) entry is permanently removed. Its timeline entry is kept.")
        }
    }
}

// MARK: - Exemption row

private struct ExemptionRowView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    let request: RecordsRequest
    let claim: ExemptionClaim

    @State private var isConfirmingDelete = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(claim.displayName)
                    .font(.callout)
                if !claim.detail.isEmpty {
                    Text(claim.detail)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                }
            }
            Spacer()
            Menu {
                ForEach(ExemptionOutcome.allCases) { outcome in
                    Button {
                        environment.workflow.setExemptionOutcome(claim, to: outcome, context: modelContext)
                    } label: {
                        Label(outcome.displayName, systemImage: outcome.systemImage)
                    }
                }
            } label: {
                Label(claim.outcome.displayName, systemImage: claim.outcome.systemImage)
                    .font(.caption)
                    .foregroundStyle(claim.outcome.isWin ? Color.green : .secondary)
            }
            .fixedSize()
            Text(claim.claimedOn.custodianDateText)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contextMenu {
            Button("Delete Exemption…", role: .destructive) {
                isConfirmingDelete = true
            }
        }
        .confirmationDialog("Delete this exemption claim?", isPresented: $isConfirmingDelete) {
            Button("Delete Exemption", role: .destructive) {
                environment.workflow.removeExemption(claim, context: modelContext)
            }
        } message: {
            Text("The ledger entry is removed; its timeline entries are kept.")
        }
    }
}

// MARK: - Email row

struct EmailRowView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    let email: EmailMessage

    @State private var isConfirmingDelete = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: email.direction.systemImage)
                .foregroundStyle(email.direction == .incoming ? Color.blue : Color.green)
                .frame(width: 16)

            VStack(alignment: .leading, spacing: 2) {
                Text(email.displaySubject)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Text(email.sender)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if !email.bodyPreview.isEmpty {
                    Text(email.bodyPreview)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                }
            }
            Spacer()
            if let sent = email.sentAt {
                Text(sent.custodianDateText)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contextMenu {
            if !email.storedFileRelativePath.isEmpty {
                Button("Open Original") {
                    let url = environment.attachmentStore.url(forRelativePath: email.storedFileRelativePath)
                    NSWorkspace.shared.open(url)
                }
            }
            if let request = email.request, email.direction == .incoming {
                Button("Read for Updates…") {
                    let readings = [environment.intake.reading(of: email)].compactMap { $0 }
                    appState.replyReview = ReplyReview(request: request, readings: readings)
                }
            }
            Button("Delete…", role: .destructive) {
                isConfirmingDelete = true
            }
        }
        .confirmationDialog("Delete “\(email.displaySubject)”?", isPresented: $isConfirmingDelete) {
            Button("Delete Email", role: .destructive) {
                let workflow = environment.workflow
                let context = modelContext
                let target = email
                Task {
                    await workflow.removeEmail(target, context: context)
                }
            }
        } message: {
            Text("The stored copy of the message filed with this request is also removed.")
        }
    }
}
