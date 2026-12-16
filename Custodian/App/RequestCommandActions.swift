//
//  RequestCommandActions.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What the Request menu can do for the request on screen. The request
//  detail publishes these as a focused scene value; AppCommands reads
//  them, so menu items are enabled exactly when the same action is
//  available on the request itself, and run the same code.
//

import SwiftUI

struct RequestCommandActions {
    /// Each action is nil when it doesn't apply to the request right now.
    var markSubmitted: (() -> Void)?
    var recordResponse: (() -> Void)?
    var grantExtension: (() -> Void)?
    var recordTolling: (() -> Void)?
    var addFee: (() -> Void)?
    var recordRelease: (() -> Void)?
    var logContact: (() -> Void)?
    /// Records a follow-up sent to the agency; nil before it is filed.
    var logFollowUp: (() -> Void)?
    var linkRequest: (() -> Void)?
    var startAppeal: (() -> Void)?
    var draftFollowUp: (() -> Void)?
    /// Puts the follow-up off; nil unless one is due.
    var snoozeFollowUp: ((FollowUpSnooze) -> Void)?
    var emailCustodian: (() -> Void)?
    var generateLetter: (() -> Void)?
    var openFilingHelper: (() -> Void)?
    var verifyFiles: (() -> Void)?
    var exportEvidence: (() -> Void)?
    var exportAppealPacket: (() -> Void)?
    var printCaseFile: (() -> Void)?
    var printDocumentIndex: (() -> Void)?
    var printCoverSheet: (() -> Void)?
    var duplicate: (() -> Void)?
    /// Exactly one of these two applies: Archive for requests in view,
    /// Unarchive for archived ones.
    var archive: (() -> Void)?
    var unarchive: (() -> Void)?
}

extension FocusedValues {
    /// The request detail's actions, while a request is on screen (only
    /// Archive or Unarchive while several are selected).
    @Entry var requestActions: RequestCommandActions?
}
