//
//  AssistantReportTools.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Reports for assistants: list_reports, run_report, get_statistics,
//  save_report and remove_report. They run the same report engine as
//  the Reports section, over the requests the assistant may see, so an
//  assistant's figures match the screen's. Saved reports live in
//  settings, so saving one is undoable like any settings change.
//

import Foundation

extension AssistantToolCatalog {
    /// The undo record's name for the saved-reports list.
    static let savedReportsSetting = "saved_reports"

    private static func list(_ values: [String], _ description: String) -> JSONValue {
        ["type": "array", "items": ["type": "string", "enum": .array(values.map(JSONValue.string))], "description": .string(description)]
    }

    private static func strings(_ description: String) -> JSONValue {
        ["type": "array", "items": ["type": "string"], "description": .string(description)]
    }

    private static func flag(_ description: String) -> JSONValue {
        ["type": "boolean", "description": .string(description)]
    }

    /// The arguments that describe a report: its shape and its filters.
    static let reportSpecArguments: [(name: String, schema: JSONValue)] = [
        ("layout", enumeration(ReportLayout.allCases.map(\.rawValue), "requests: one row per request; grouped: one row per group with figures; events: a dated chronology.")),
        ("fields", list(ReportField.allCases.map(\.rawValue), "Columns for a requests report.")),
        ("group_by", enumeration(ReportDimension.allCases.map(\.rawValue), "What a grouped report groups by.")),
        ("measures", list(ReportMeasure.allCases.map(\.rawValue), "Figures per group, for a grouped report (list_reports explains each).")),
        ("event_categories", list(ReportEventCategory.allCases.map(\.rawValue), "Which entries a chronology includes.")),
        ("event_fields", list(ReportEventField.allCases.map(\.rawValue), "Columns for a chronology.")),
        ("sort", string("A column id to sort by: a field, a measure, an event field, or \"group\".")),
        ("ascending", flag("Sort ascending (default descending).")),
        ("limit", integer("Only the first rows after sorting (a top-N list).", minimum: 1, maximum: 1000)),
        ("chart", enumeration(ReportChartStyle.allCases.map(\.rawValue), "How the app charts a grouped report.")),
        ("workspaces", strings("Limit to these workspaces (ids or names; \"none\" for requests without one).")),
        ("laws", strings("Limit to these laws (ids or names).")),
        ("statuses", strings("Limit to these statuses (keys or names).")),
        ("outcomes", list(ReportOutcome.allCases.map(\.rawValue), "Limit to these outcomes.")),
        ("agencies", strings("Limit to these agencies (names as reports show them).")),
        ("tags", strings("Limit to requests with any of these tags.")),
        ("state", enumeration(ReportStateFilter.allCases.map(\.rawValue), "Which requests: all, filed, open, resolved or drafts.")),
        ("date_field", enumeration(ReportDateField.allCases.map(\.rawValue), "Which date the period applies to (default submitted, the filed date).")),
        ("period", enumeration(ReportDateRange.presets.map(\.key) + ["custom"], "The period; custom needs from and through.")),
        ("from", date("First day of a custom period.")),
        ("through", date("Last day of a custom period.")),
        ("only_overdue", flag("Only overdue requests.")),
        ("only_missed_deadlines", flag("Only requests whose deadline was missed (answered late or still overdue).")),
        ("only_follow_up_due", flag("Only requests with a follow-up due.")),
        ("only_with_fees", flag("Only requests with fees billed or estimated.")),
        ("only_appealed", flag("Only appealed requests.")),
        ("text", string("Only requests whose title, text, agency, reference or confirmation number contains this.")),
        ("include_archived", flag("Include archived requests (default false).")),
    ]

    static let reportTools: [AssistantTool] = [
        AssistantTool(
            name: "list_reports",
            title: "List reports",
            description: "The Reports section's library (overview, deadlines and compliance, agency scorecards, outcomes, fees, appeals and exemptions, activity, chronologies for complaints and appeals) and the user's saved reports, with what each shows, plus the columns, groupings, figures and filters run_report and save_report accept.",
            kind: .read, properties: [], required: []
        ),
        AssistantTool(
            name: "run_report",
            title: "Run a report",
            description: "Runs a report from list_reports by id, or one described by the arguments, or a library report changed by them (pass report plus the arguments to change). Returns the same columns, rows, totals and notes the app shows and exports, over the requests you may see. Deadlines and overdue figures come from the same rules as the Dashboard; archived requests are left out unless include_archived." + untrustedNote,
            kind: .read,
            properties: [
                ("report", string("A report id from list_reports. Omit to describe one with the arguments.")),
            ] + reportSpecArguments + [
                ("format", enumeration(["rows", "csv"], "rows (default) returns structured rows; csv returns the spreadsheet text.")),
            ],
            required: []
        ),
        AssistantTool(
            name: "get_statistics",
            title: "Get statistics",
            description: "The Statistics page's figures: open, overdue, due this week, deadlines kept, median days to first response and to completion, release, denial and appeal rates, fees, documents, and the series behind its charts (filed and resolved by month, backlog, outcomes, deadline results by law, response-time and overdue-age buckets, agency scorecard, exemptions, submission methods)." + untrustedNote,
            kind: .read,
            properties: [
                ("workspace", string("Limit to one workspace (id or name).")),
                ("law", string("Limit to one law (id or name).")),
                ("period", enumeration(ReportDateRange.presets.map(\.key), "Requests filed in this period (default all-time).")),
            ],
            required: []
        ),
        AssistantTool(
            name: "save_report",
            title: "Save a report",
            description: "Saves a report under the user's My Reports. Pass report with a saved report's id to change it, or with a library id to save a changed copy, plus name and any arguments to set; omit report to save a new one. Undoable. Needs access to every workspace, because saved reports belong to the whole library.",
            kind: .write,
            properties: [
                ("report", string("A saved report's id to change, or a library report's id to start from.")),
                ("name", string("The report's name.")),
                ("description", string("What the report shows.")),
            ] + reportSpecArguments,
            required: []
        ),
        AssistantTool(
            name: "remove_report",
            title: "Remove a saved report",
            description: "Removes one of the user's saved reports (never a library report, and never any request). Undoable. Needs access to every workspace.",
            kind: .write,
            properties: [("report", string("The saved report's id."))],
            required: ["report"],
            destructive: true
        ),
    ]
}

extension CustodianAssistantToolbox {
    // MARK: Reading

    func listReports() -> AssistantReadOutcome {
        func summary(_ definition: ReportDefinition) -> JSONValue {
            [
                "id": .string(definition.id),
                "name": definition.isBuiltIn ? .string(definition.name) : untrusted(definition.name),
                "description": definition.isBuiltIn ? .string(definition.summary) : untrusted(definition.summary),
                "category": .string(definition.category.displayName),
                "layout": .string(definition.layout.rawValue),
                "saved": .bool(!definition.isBuiltIn),
            ]
        }
        let library = ReportLibrary.categories.flatMap(ReportLibrary.reports(in:))
        let result: JSONValue = [
            "reports": .array(library.map(summary)),
            "saved_reports": .array(reporting.savedReports.map(summary)),
            "fields": .array(ReportField.allCases.map { ["id": .string($0.rawValue), "name": .string($0.displayName)] }),
            "group_by": .array(ReportDimension.allCases.map { ["id": .string($0.rawValue), "name": .string($0.displayName)] }),
            "measures": .array(ReportMeasure.allCases.map {
                ["id": .string($0.rawValue), "name": .string($0.displayName), "explanation": .string($0.explanation)]
            }),
            "event_categories": .array(ReportEventCategory.allCases.map { .string($0.rawValue) }),
            "event_fields": .array(ReportEventField.allCases.map { .string($0.rawValue) }),
            "periods": .array((ReportDateRange.presets.map(\.key) + ["custom"]).map(JSONValue.string)),
            "untrusted_notice": Self.untrustedNotice,
        ]
        return AssistantReadOutcome(result: result, summary: "Listed reports", request: nil)
    }

    func runReport(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantReadOutcome {
        let requests = scope.requests(allRequests())
        var definition = try baseReport(arguments, allowSavedOnly: false)
        try applyReportSpec(arguments, to: &definition, scope: scope, requests: requests)
        let result = reporting.run(definition, requests: requests, asOf: now())
        let calendar = reporting.calendar

        var json: [String: JSONValue] = [
            "report": .string(definition.id),
            "name": definition.isBuiltIn ? .string(definition.name) : untrusted(definition.name),
            "as_of": .string(AssistantDates.dayString(now())),
            "matched_requests": .int(result.matchedRequestCount),
            "row_count": .int(result.rows.count),
            "notes": .array(result.footnotes.map(JSONValue.string)),
            "untrusted_notice": Self.untrustedNotice,
        ]
        if try arguments.string("format") == "csv" {
            json["csv"] = untrusted(CSV.encode(result.csvRows(calendar: calendar)))
        } else {
            json["columns"] = .array(result.columns.map { ["id": .string($0.id), "title": .string($0.title), "kind": .string($0.kind.rawValue)] })
            json["rows"] = .array(result.rows.map { row in
                [
                    "values": .array(row.values.map(reportJSON)),
                    "request_ids": .array(row.requestIDs.map { .string($0.uuidString) }),
                ]
            })
            json["totals"] = result.totals.map { JSONValue.array($0.values.map(reportJSON)) } ?? .null
            if result.unlimitedRowCount > result.rows.count {
                json["rows_before_limit"] = .int(result.unlimitedRowCount)
            }
        }
        return AssistantReadOutcome(result: .object(json), summary: "Ran the report “\(definition.name)”", request: nil)
    }

    func getStatistics(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantReadOutcome {
        var filter = ReportFilter()
        var scopeName = "all workspaces"
        if let reference = try arguments.string("workspace") {
            let workspace = try resolveWorkspace(reference, scope)
            filter.workspaceIDs = [workspace.assistantID]
            scopeName = workspace.displayName
        }
        if let law = try arguments.string("law") {
            filter.lawIDs = try [lawID(for: law)]
        }
        if let key = try arguments.string("period") {
            guard let range = ReportDateRange.preset(key: key) else { throw AssistantToolError.invalid("Unknown period “\(key)”.") }
            filter.dateRange = range
        }
        let stats = reporting.statistics(for: scope.requests(allRequests()), filter: filter, asOf: now())
        func rate(_ value: Double?) -> JSONValue { value.map(JSONValue.number) ?? .null }
        func slices(_ slices: [ReportStatistics.Slice]) -> JSONValue {
            .array(slices.map { ["name": .string($0.label), "count": .int($0.count)] })
        }
        func buckets(_ buckets: [ReportStatistics.Bucket]) -> JSONValue {
            .array(buckets.map { ["range": .string($0.label), "count": .int($0.count)] })
        }
        let result: JSONValue = [
            "as_of": .string(AssistantDates.dayString(now())),
            "scope": .string(scopeName),
            "requests": .int(stats.requestCount),
            "filed": .int(stats.filedCount),
            "open": .int(stats.openCount),
            "overdue": .int(stats.overdueCount),
            "oldest_overdue_business_days": .optional(stats.oldestOverdueDays),
            "due_this_week": .int(stats.dueThisWeekCount),
            "follow_ups_due": .int(stats.followUpsDueCount),
            "on_time_rate": rate(stats.onTimeRate),
            "deadlines_measured": .int(stats.measuredDeadlines),
            "median_days_to_acknowledge": rate(stats.medianDaysToAcknowledge),
            "median_days_to_first_response": rate(stats.medianDaysToFirstResponse),
            "median_business_days_to_first_response": rate(stats.medianBusinessDaysToFirstResponse),
            "median_days_to_complete": rate(stats.medianDaysToComplete),
            "release_rate": rate(stats.releaseRate),
            "denial_rate": rate(stats.denialRate),
            "appeal_rate": rate(stats.appealRate),
            "appeal_win_rate": rate(stats.appealWinRate),
            "fees": [
                "paid": money(stats.fees.paid),
                "outstanding": money(stats.fees.outstanding),
                "waived": money(stats.fees.waived),
                "billed": money(stats.fees.billed),
                "paid_per_release": money(stats.paidPerRelease),
            ],
            "documents": .int(stats.documentCount),
            "emails_sent": .int(stats.emailsSent),
            "emails_received": .int(stats.emailsReceived),
            "months": .array(stats.months.map {
                ["month": .string(AssistantDates.dayString($0.month)), "filed": .int($0.filed), "resolved": .int($0.resolved),
                 "open_at_end": .int($0.openAtEnd), "paid": money($0.paid)]
            }),
            "outcomes": slices(stats.outcomes),
            "statuses": slices(stats.statuses),
            "deadline_results": slices(stats.compliance),
            "deadlines_by_law": .array(stats.complianceByLaw.map {
                ["law": .string($0.label), "on_time": .int($0.onTime), "late": .int($0.late), "overdue": .int($0.overdue)]
            }),
            "time_to_first_response": buckets(stats.responseTimes),
            "overdue_aging": buckets(stats.overdueAging),
            "agencies": .array(stats.agencies.prefix(25).map {
                ["name": untrusted($0.name), "requests": .int($0.requests), "open": .int($0.open), "overdue": .int($0.overdue),
                 "median_days_to_first_response": rate($0.medianDaysToFirstResponse), "on_time_rate": rate($0.onTimeRate),
                 "release_rate": rate($0.releaseRate), "paid": money($0.paid)]
            }),
            "exemptions": .array(stats.exemptions.map {
                ["code": untrusted($0.id), "claims": .int($0.claims), "challenged": .int($0.challenged), "won": .int($0.wins)]
            }),
            "submission_methods": slices(stats.methods),
            "notes": "Rates are fractions from 0 to 1. Deadlines count business days on each request's own holiday calendar, as the Dashboard does. Archived requests are left out.",
            "untrusted_notice": Self.untrustedNotice,
        ]
        return AssistantReadOutcome(result: result, summary: "Read the statistics (\(scopeName))", request: nil)
    }

    private func reportJSON(_ value: ReportValue) -> JSONValue {
        switch value {
        case .text(let text): untrusted(text)
        case .count(let count): .int(count)
        case .days(let days): days.map(JSONValue.number) ?? .null
        case .percent(let fraction): fraction.map(JSONValue.number) ?? .null
        case .money(let amount): money(amount)
        case .date(let date): day(date)
        case .flag(let flag): .bool(flag)
        }
    }

    // MARK: Building a report from arguments

    private func baseReport(_ arguments: AssistantArguments, allowSavedOnly: Bool) throws -> ReportDefinition {
        guard let id = try arguments.string("report") else { return ReportDefinition.blank() }
        guard let definition = reporting.definition(id: id) else {
            throw AssistantToolError.notFound("No report “\(id)”. Use list_reports to find one.")
        }
        if allowSavedOnly, definition.isBuiltIn {
            throw AssistantToolError.invalid("“\(definition.name)” comes with Custodian and can't be removed.")
        }
        return definition
    }

    private func values<Value: RawRepresentable>(_ key: String, _ arguments: AssistantArguments) throws -> [Value]? where Value.RawValue == String {
        guard let raw = try arguments.stringArray(key) else { return nil }
        return try raw.map { text in
            guard let value = Value(rawValue: text) else { throw AssistantToolError.invalid("Unknown \(key) value “\(text)”. list_reports lists them.") }
            return value
        }
    }

    private func applyReportSpec(_ arguments: AssistantArguments, to definition: inout ReportDefinition, scope: AssistantScope, requests: [RecordsRequest]) throws {
        if let layout = try arguments.string("layout") {
            guard let value = ReportLayout(rawValue: layout) else { throw AssistantToolError.invalid("Unknown layout “\(layout)”.") }
            definition.layout = value
        }
        if let fields: [ReportField] = try values("fields", arguments) { definition.fields = fields }
        if let group = try arguments.string("group_by") {
            guard let value = ReportDimension(rawValue: group) else { throw AssistantToolError.invalid("Unknown group_by “\(group)”.") }
            definition.groupBy = value
        }
        if let measures: [ReportMeasure] = try values("measures", arguments) { definition.measures = measures }
        if let categories: [ReportEventCategory] = try values("event_categories", arguments) { definition.eventCategories = categories }
        if let fields: [ReportEventField] = try values("event_fields", arguments) { definition.eventFields = fields }
        if arguments.has("sort") { definition.sortColumn = try arguments.string("sort") }
        if let ascending = try arguments.bool("ascending") { definition.sortAscending = ascending }
        if arguments.has("limit") { definition.limit = try arguments.int("limit", in: 1...1000) }
        if let chart = try arguments.string("chart") {
            guard let value = ReportChartStyle(rawValue: chart) else { throw AssistantToolError.invalid("Unknown chart “\(chart)”.") }
            definition.chart = value
        }

        var filter = definition.filter
        if let references = try arguments.stringArray("workspaces") {
            filter.workspaceIDs = try references.map { reference in
                if reference.lowercased() == ReportFilter.noWorkspace { return ReportFilter.noWorkspace }
                return try resolveWorkspace(reference, scope).assistantID
            }
        }
        if let laws = try arguments.stringArray("laws") { filter.lawIDs = try laws.map(lawID(for:)) }
        if let statuses = try arguments.stringArray("statuses") { filter.statusKeys = try statuses.map(statusKey(for:)) }
        if let outcomes: [ReportOutcome] = try values("outcomes", arguments) { filter.outcomes = outcomes }
        if let agencies = try arguments.stringArray("agencies") {
            let facts = reporting.facts(for: requests, asOf: now())
            filter.agencyKeys = try agencies.map { name in
                guard let fact = facts.first(where: { $0.agencyKey == name || $0.agencyName.caseInsensitiveCompare(name) == .orderedSame }) else {
                    throw AssistantToolError.notFound("No requests to an agency named “\(name)”.")
                }
                return fact.agencyKey
            }
        }
        if let tags = try arguments.stringArray("tags") { filter.tags = tags }
        if let state = try arguments.string("state") {
            guard let value = ReportStateFilter(rawValue: state) else { throw AssistantToolError.invalid("Unknown state “\(state)”.") }
            filter.state = value
        }
        if let field = try arguments.string("date_field") {
            guard let value = ReportDateField(rawValue: field) else { throw AssistantToolError.invalid("Unknown date_field “\(field)”.") }
            filter.dateField = value
        }
        if let period = try arguments.string("period") {
            if let preset = ReportDateRange.preset(key: period) {
                filter.dateRange = preset
            } else if period == "custom" {
                guard let from = try arguments.date("from"), let through = try arguments.date("through"), from <= through else {
                    throw AssistantToolError.invalid("A custom period needs from and through, with from on or before through.")
                }
                filter.dateRange = .custom(start: from, end: through)
            } else {
                throw AssistantToolError.invalid("Unknown period “\(period)”.")
            }
        }
        if let value = try arguments.bool("only_overdue") { filter.onlyOverdue = value }
        if let value = try arguments.bool("only_missed_deadlines") { filter.onlyMissedDeadlines = value }
        if let value = try arguments.bool("only_follow_up_due") { filter.onlyFollowUpDue = value }
        if let value = try arguments.bool("only_with_fees") { filter.onlyWithFees = value }
        if let value = try arguments.bool("only_appealed") { filter.onlyAppealed = value }
        if let value = try arguments.string("text") { filter.text = value }
        if let value = try arguments.bool("include_archived") { filter.includeArchived = value }
        definition.filter = filter
    }

    // MARK: Changing

    private func requireWholeLibrary(_ scope: AssistantScope) throws {
        guard scope.policy.allowedWorkspaceIDs == nil else {
            throw AssistantToolError.outOfScope("Saved reports belong to the whole library, so changing them needs access to every workspace.")
        }
    }

    func prepareSaveReport(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireWholeLibrary(scope)
        var definition = try baseReport(arguments, allowSavedOnly: false)
        let isNew = definition.isBuiltIn || !reporting.savedReports.contains { $0.id == definition.id }
        if let name = try arguments.string("name") { definition.name = name }
        if let summary = try arguments.string("description") { definition.summary = summary }
        try applyReportSpec(arguments, to: &definition, scope: scope, requests: scope.requests(allRequests()))
        if definition.isBuiltIn {
            definition = definition.savedCopy(named: definition.name)
        }
        let toSave = definition
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(
            request: nil,
            summary: isNew ? "Save the report “\(toSave.name)”" : "Change the saved report “\(toSave.name)”",
            preview: [AssistantChange(field: "report", before: isNew ? "" : toSave.name, after: toSave.name)]
        ) { [self] in
            let before = settings.savedReportsJSON
            let saved = reporting.save(toSave)
            recorder.setting(AssistantToolCatalog.savedReportsSetting, before: before, after: settings.savedReportsJSON)
            return (["report": .string(saved.id), "name": untrusted(saved.name)], nil)
        }
        change.recorder = recorder
        return change
    }

    func prepareRemoveReport(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireWholeLibrary(scope)
        let definition = try baseReport(arguments, allowSavedOnly: true)
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(
            request: nil,
            summary: "Remove the saved report “\(definition.name)”",
            preview: [AssistantChange(field: "report", before: definition.name, after: "")]
        ) { [self] in
            let before = settings.savedReportsJSON
            reporting.deleteSavedReport(id: definition.id)
            recorder.setting(AssistantToolCatalog.savedReportsSetting, before: before, after: settings.savedReportsJSON)
            return (["removed": .string(definition.id)], nil)
        }
        change.recorder = recorder
        return change
    }
}
