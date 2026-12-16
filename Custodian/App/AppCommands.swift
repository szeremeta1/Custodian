//
//  AppCommands.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Menu bar commands and their keyboard shortcuts.
//

import SwiftUI

struct AppCommands: Commands {
    let appState: AppState
    @FocusedValue(\.requestActions) private var requestActions
    @FocusedValue(\.printCommand) private var printCommand
    @Environment(\.openWindow) private var openWindow
    let appLock: AppLockService
    let updates: UpdateService

    /// While the app is locked no command may run: sheets and the palette
    /// open above the lock screen and would show the library through it.
    private var isLocked: Bool { appLock.isLocked }

    var body: some Commands {
        // Where every Mac app keeps it: right under About Custodian.
        CommandGroup(after: .appInfo) {
            if updates.isAvailable {
                Button("Check for Updates…") {
                    updates.checkForUpdates()
                }
                .disabled(!updates.canCheckForUpdates)
            }
        }

        CommandGroup(replacing: .newItem) {
            Button("New Request") {
                appState.isNewRequestPresented = true
            }
            .keyboardShortcut("n", modifiers: .command)
            .disabled(isLocked)

            Button("New Batch…") {
                appState.isNewBatchPresented = true
            }
            .keyboardShortcut("n", modifiers: [.command, .option])
            .disabled(isLocked)

            Button("New Workspace") {
                appState.isCreatingWorkspace = true
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .disabled(isLocked)

            Divider()

            Button("Import…") {
                appState.startImport()
            }
            .keyboardShortcut("i", modifiers: [.command, .shift])
            .disabled(isLocked)

            Button("Import History") {
                openWindow(id: ImportHistoryView.windowID)
            }
            .disabled(isLocked)

            Button("Export Requests…") {
                appState.isExportPresented = true
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(isLocked)

            Divider()

            Button("Verify Library Integrity…") {
                appState.isVerifyingFiles = true
            }
            .disabled(isLocked)

            Button("Open Encrypted Package…") {
                EncryptedPackageOpener.run()
            }
            .disabled(isLocked)
        }

        // ⌘P prints what's in front: a request's case file, a letter, a report,
        // an agency's summary. Where there is nothing to print the items are dimmed.
        CommandGroup(replacing: .printItem) {
            Button(printCommand.map { "Print \($0.subject)…" } ?? "Print…") {
                printCommand?.print()
            }
            .keyboardShortcut("p", modifiers: .command)
            .disabled(printCommand == nil || isLocked)

            Button(printCommand.map { "Save \($0.subject) as PDF…" } ?? "Save as PDF…") {
                printCommand?.saveAsPDF()
            }
            .keyboardShortcut("p", modifiers: [.command, .shift])
            .disabled(printCommand == nil || isLocked)
        }

        CommandGroup(after: .textEditing) {
            Button("Search Everything…") {
                appState.isCommandPalettePresented = true
            }
            .keyboardShortcut("k", modifiers: .command)
            .disabled(isLocked)
        }

        CommandGroup(before: .help) {
            Button("Setup Assistant…") {
                appState.isSetupAssistantPresented = true
            }
            .disabled(isLocked)
            Divider()
        }

        CommandMenu("Request") {
            requestButton("Mark Submitted…", requestActions?.markSubmitted)
                .keyboardShortcut("d", modifiers: [.command, .shift])
            requestButton("Record Response…", requestActions?.recordResponse)
                .keyboardShortcut("r", modifiers: [.command, .shift])
            requestButton("Grant Extension…", requestActions?.grantExtension)
                .keyboardShortcut("e", modifiers: [.command, .option])
            requestButton("Record Tolling…", requestActions?.recordTolling)
            requestButton("Add Fee…", requestActions?.addFee)
                .keyboardShortcut("p", modifiers: [.command, .option])
            requestButton("Record Release…", requestActions?.recordRelease)
            requestButton("Log Contact…", requestActions?.logContact)
                .keyboardShortcut("l", modifiers: [.command, .shift])
            requestButton("Log Follow-Up…", requestActions?.logFollowUp)
            requestButton("Start Appeal…", requestActions?.startAppeal)
            requestButton("Link to Request…", requestActions?.linkRequest)

            Divider()

            requestButton("Draft Follow-Up…", requestActions?.draftFollowUp)
                .keyboardShortcut("u", modifiers: [.command, .shift])
            Menu("Snooze Follow-Up") {
                ForEach(FollowUpSnooze.allCases) { snooze in
                    Button(snooze.displayName) { requestActions?.snoozeFollowUp?(snooze) }
                }
            }
            .disabled(requestActions?.snoozeFollowUp == nil)
            requestButton("Email Custodian", requestActions?.emailCustodian)
            requestButton("Generate Letter", requestActions?.generateLetter)
                .keyboardShortcut("g", modifiers: [.command, .option])
            requestButton("Filing Helper…", requestActions?.openFilingHelper)

            Divider()

            requestButton("Verify Integrity…", requestActions?.verifyFiles)
            requestButton("Export Evidence Package…", requestActions?.exportEvidence)
            requestButton("Export Appeal Packet…", requestActions?.exportAppealPacket)

            Divider()

            requestButton("Print Case File…", requestActions?.printCaseFile)
            requestButton("Print Document Index…", requestActions?.printDocumentIndex)
            requestButton("Print Fax or Mail Cover Sheet…", requestActions?.printCoverSheet)

            Divider()

            requestButton("Duplicate", requestActions?.duplicate)
                .keyboardShortcut("d", modifiers: .command)
            // Mail's shortcut for Archive; it unarchives an archived request.
            if let unarchive = requestActions?.unarchive {
                requestButton("Unarchive", unarchive)
                    .keyboardShortcut("a", modifiers: [.command, .control])
            } else {
                requestButton("Archive", requestActions?.archive)
                    .keyboardShortcut("a", modifiers: [.command, .control])
            }
        }

        CommandMenu("Go") {
            ForEach(SidebarItem.fixedDestinations, id: \.self) { destination in
                goButton(destination)
            }
            .disabled(isLocked)
            Divider()
            goButton(.archive)
                .disabled(isLocked)
        }
    }

    /// A Request menu item, disabled when the action doesn't apply.
    private func requestButton(_ title: String, _ action: (() -> Void)?) -> some View {
        Button(title) { action?() }
            .disabled(action == nil)
    }

    /// One Go menu item; the first nine carry ⌘1–⌘9 in sidebar order.
    @ViewBuilder
    private func goButton(_ destination: SidebarItem) -> some View {
        let button = Button(destination.title) { appState.sidebarSelection = destination }
        if let digit = destination.goShortcutDigit {
            button.keyboardShortcut(KeyEquivalent(digit), modifiers: .command)
        } else {
            button
        }
    }
}
