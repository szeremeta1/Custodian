//
//  FOIAFeeDeadline.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Applies FOIA's late-response fee limitation (FOIAFeeLimitation) to a
//  stored request: works out which deadline governs and when the agency
//  first answered, so every fee view reads one judgment.
//

import Foundation

extension DeadlineEngine {
    /// Timeline kinds that are a determination on the merits.
    private static let determinationKinds: Set<TimelineEventKind> = [
        .responseReceived, .partialResponse, .completed, .noResponsiveRecords, .denied,
    ]

    /// Whether a late FOIA agency has forfeited fees on this request.
    /// Always `.notApplicable` for other laws and unsubmitted requests.
    func foiaFeeLimitation(for request: RecordsRequest, asOf now: Date = .now) -> FOIAFeeLimitation {
        guard request.lawID == FederalFOIA.lawID, request.submittedAt != nil else { return .notApplicable }

        // The governing deadline: a manual date (tolling) first; then an
        // extension, except an unusual-circumstances extension noticed
        // after the original deadline, which doesn't excuse the delay;
        // then the statutory date.
        let deadline: Date?
        if let override = request.overrideDueAt {
            deadline = override
        } else if request.extendedDueAt != nil, !request.extensionNoticeWasLate {
            deadline = request.extendedDueAt
        } else {
            deadline = request.statutoryDueAt
        }

        let determination = request.eventList
            .filter { Self.determinationKinds.contains($0.kind) }
            .map(\.occurredAt)
            .min()

        return FOIAFeeLimitation.assess(
            feeCategory: request.foiaFeeCategory,
            deadline: deadline,
            determinationOn: determination,
            asOf: now,
            calendar: calendar
        )
    }
}
