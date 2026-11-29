//
//  PreviewSampleData.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Deterministic fixtures for SwiftUI previews and UI development.
//  Never runs against the production store.
//

import Foundation
import SwiftData

@MainActor
enum PreviewSampleData {
    static func populate(context: ModelContext, defaults: UserDefaults = .standard) {
        SeedService.seedIfNeeded(context: context, defaults: defaults)

        let workspace = Workspace(
            name: "Police Incident",
            summary: "Records related to the March 2026 incident on Main Street.",
            iconSystemName: "shield",
            colorHex: "#5E5CE6",
            sortOrder: 1
        )
        context.insert(workspace)

        let township = Agency(
            name: "Township of Maplewood",
            municipality: "Maplewood",
            county: "Essex",
            custodianName: "Jane Whitfield"
        )
        township.email = "clerk@maplewoodnj.gov"
        township.phone = "(973) 555-0147"
        township.website = "maplewoodnj.gov"
        township.mailingAddress = "574 Valley Street\nMaplewood, NJ 07040"
        context.insert(township)

        let prosecutor = Agency(
            name: "Essex County Prosecutor's Office",
            municipality: "Newark",
            county: "Essex",
            custodianName: "Records Unit"
        )
        prosecutor.email = "records@ecpo.gov"
        context.insert(prosecutor)

        let calendar = Calendar.current

        let submitted = RecordsRequest(title: "CAD reports — March 12 incident", workspace: workspace, agency: township)
        submitted.requestText = "All computer-aided dispatch (CAD) reports for incidents on Main Street between March 10 and March 14, 2026."
        submitted.statusKey = BuiltInStatus.awaitingResponse.rawValue
        submitted.submittedAt = calendar.date(byAdding: .day, value: -4, to: .now)
        submitted.statutoryDueAt = calendar.date(byAdding: .day, value: 5, to: .now)
        context.insert(submitted)

        let overdue = RecordsRequest(title: "Use-of-force reports 2024–2025", workspace: workspace, agency: prosecutor)
        overdue.requestText = "All use-of-force reports filed by officers of the Maplewood Police Department, January 2024 through December 2025."
        overdue.statusKey = BuiltInStatus.submitted.rawValue
        overdue.submittedAt = calendar.date(byAdding: .day, value: -20, to: .now)
        overdue.statutoryDueAt = calendar.date(byAdding: .day, value: -6, to: .now)
        context.insert(overdue)

        let completed = RecordsRequest(title: "2026 municipal budget", workspace: workspace, agency: township)
        completed.requestText = "The adopted municipal budget for fiscal year 2026."
        completed.statusKey = BuiltInStatus.completed.rawValue
        completed.submittedAt = calendar.date(byAdding: .day, value: -30, to: .now)
        completed.statutoryDueAt = calendar.date(byAdding: .day, value: -21, to: .now)
        completed.completedAt = calendar.date(byAdding: .day, value: -24, to: .now)
        completed.recordsReceivedSummary = "Budget PDF received by email."
        context.insert(completed)

        let draft = RecordsRequest(title: "Internal affairs summary reports", workspace: workspace, agency: township)
        draft.requestText = "Annual internal affairs summary reports for 2024 and 2025 as required by Attorney General guidelines."
        context.insert(draft)

        for request in [submitted, overdue, completed] {
            let created = TimelineEvent(kind: .created, occurredAt: request.createdAt)
            created.request = request
            context.insert(created)
            if let date = request.submittedAt {
                let event = TimelineEvent(kind: .submitted, occurredAt: date)
                event.request = request
                context.insert(event)
            }
        }
        if let completedAt = completed.completedAt {
            let event = TimelineEvent(kind: .completed, occurredAt: completedAt)
            event.request = completed
            context.insert(event)
        }

        let fee = FeeRecord(amount: 12.50, kind: .paid, note: "Copy fees")
        fee.request = completed
        context.insert(fee)

        let tag = Tag(name: "Priority", colorHex: "#FF9F0A")
        context.insert(tag)
        submitted.addTag(tag)
        overdue.addTag(tag)

        try? context.save()
    }
}
