//
//  ImportEngine+Sample.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  "Explore with sample data": a small invented library, brought in as an
//  ordinary import so that removing it is the same revert as any import,
//  and nothing the user adds alongside it is touched. Every name, number
//  and agency is fictional ("Township of Example" and friends).
//

import Foundation
import SwiftData

extension ImportEngine {
    static let sampleSourceSummary = "Sample data"

    /// True while the sample library is loaded.
    var isShowingSampleData: Bool { !settings.sampleDataBatchID.isEmpty }

    /// Loads the sample library into a workspace of its own.
    @discardableResult
    func loadSampleLibrary(now: Date = .now, context: ModelContext) -> ImportBatch? {
        guard !isShowingSampleData, let preview = try? ImportService.preview(csvData: Data(Self.sampleCSV(now: now).utf8)) else {
            return nil
        }
        let options = automaticOptions(for: preview, context: context)
        let plan = planRequests(preview: preview, options: options, context: context)
        let batch = applyRequests(plan: plan, preview: preview, options: options, workspace: nil,
                                  sourceSummary: Self.sampleSourceSummary, context: context)
        settings.sampleDataBatchID = batch.uid.uuidString
        return batch
    }

    /// Takes the sample library out again, with its workspace and agencies.
    func removeSampleLibrary(context: ModelContext) async {
        defer { settings.sampleDataBatchID = "" }
        guard let id = UUID(uuidString: settings.sampleDataBatchID) else { return }
        await revert(batchID: id, context: context)
    }

    /// The sample sheet, dated around `now` so deadlines look alive: some
    /// due soon, one overdue, some answered.
    static func sampleCSV(now: Date) -> String {
        let calendar = Calendar.current
        func day(_ offset: Int) -> String {
            let date = calendar.date(byAdding: .day, value: offset, to: now) ?? now
            return date.formatted(.iso8601.year().month().day())
        }
        let header = "Title,Agency,Workspace,Filed,Status,Confirmation #,Date of Response,Records Received,Request Text"
        let rows: [[String]] = [
            ["2026 budget worksheets", "Township of Example", "Sample Library", day(-4), "Submitted", "W100201", "", "",
             "Line-item budget worksheets for the 2026 municipal budget."],
            ["Police overtime by officer", "Township of Example", "Sample Library", day(-12), "Acknowledged", "W100188", "", "",
             "Overtime hours and pay by officer, January through June."],
            ["Park renovation contracts", "Borough of Sampleton", "Sample Library", day(-30), "Records received", "S-2026-0412", day(-22),
             "Three contracts and two change orders.", "Contracts and change orders for the Riverside Park renovation."],
            ["Council executive session minutes", "Borough of Sampleton", "Sample Library", day(-40), "Denied in part", "S-2026-0377", day(-31),
             "Minutes released with redactions.", "Approved minutes of closed sessions held in the first quarter."],
            ["Water main break reports", "Sampleton Municipal Utilities Authority", "Sample Library", day(-9), "Pending", "", "", "",
             "Incident reports for water main breaks in the last 12 months."],
            ["Body camera policy", "Sample County Sheriff's Office", "Sample Library", day(-2), "Submitted", "SCSO-88213", "", "",
             "The current body-worn camera policy and its last revision date."],
            ["Snow removal invoices", "Township of Example", "Sample Library", day(-60), "Closed", "W099874", day(-50),
             "Invoices for the last two winters.", "Invoices paid to snow removal contractors."],
        ]
        func field(_ text: String) -> String {
            text.contains(",") || text.contains("\"") ? "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : text
        }
        return ([header] + rows.map { $0.map(field).joined(separator: ",") }).joined(separator: "\n") + "\n"
    }
}
