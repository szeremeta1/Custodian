//
//  ReportChartLayoutTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The chart above a report: it plots exactly the table's figures, never
//  draws "nothing to measure" as zero, grows with its bars, keeps whole
//  numbers on a count axis and thins category labels before they
//  collide. All records are invented.
//

import AppKit
import Foundation
import Testing
@testable import Custodian

@Suite("Reports: charts")
@MainActor
struct ReportChartLayoutTests {
    private func point(_ id: String, _ value: Double, blank: Bool = false) -> ReportChartPoint {
        ReportChartPoint(id: id, label: "Group \(id)", value: value, colorHex: nil, isBlank: blank)
    }

    private func result(_ points: [ReportChartPoint], chart: ReportChartStyle = .bars, groupBy: ReportDimension = .agency) -> ReportResult {
        ReportResult(
            definition: ReportDefinition(id: "test", name: "Test", layout: .grouped, groupBy: groupBy, measures: [.requests], chart: chart),
            columns: [], rows: [], totals: nil, footnotes: [], chart: points, chartTitle: "Requests by Agency", chartKind: .count,
            matchedRequestCount: 0, unlimitedRowCount: 0, generatedAt: .now
        )
    }

    // MARK: The chart is the table

    @Test("Every library chart plots the table's own rows and figures")
    func chartMatchesTable() throws {
        let fixture = ReportFixture()
        for definition in ReportLibrary.all where definition.layout == .grouped && definition.chart != .none {
            let result = fixture.run(definition)
            let measure = try #require(definition.effectiveChartMeasure, "\(definition.name) charts nothing")
            let column = try #require(result.columns.firstIndex { $0.id == measure.rawValue }, "\(definition.name) charts a column it doesn't show")
            #expect(result.chart.map(\.id) == result.rows.map(\.id), "\(definition.name): chart rows differ from table rows")
            for (point, row) in zip(result.chart, result.rows) {
                #expect(point.label == row.values[0].displayText, "\(definition.name): chart label differs from the table")
                #expect(point.isBlank == row.values[column].isBlank, "\(definition.name): \(point.label) blank in one, not the other")
                if !point.isBlank {
                    #expect(point.value == row.values[column].number, "\(definition.name): \(point.label) charts a different figure")
                }
            }
        }
    }

    @Test("Workspace Summary charts each workspace's request count, largest first")
    func workspaceSummary() throws {
        let fixture = ReportFixture()
        let definition = try #require(ReportLibrary.report(id: "builtin.by-workspace"))
        let result = fixture.run(definition)
        // Two filed requests and a draft have no workspace; two are in the sample one.
        #expect(result.rows.map { $0.values[0].displayText } == ["No Workspace", "Sample Investigation"])
        #expect(result.rows.map { $0.values[1] } == [.count(3), .count(2)])
        let plan = ReportChartLayout.plan(for: result)
        #expect(plan.points.map(\.label) == ["No Workspace", "Sample Investigation"])
        #expect(plan.points.map(\.value) == [3, 2])
        #expect(result.totals?.values[1] == .count(5))
    }

    @Test("A group with nothing to measure is blank in the chart, not zero")
    func blanksAreNotZero() throws {
        let fixture = ReportFixture()
        let definition = ReportDefinition(
            id: "test", name: "On time", layout: .grouped, groupBy: .agency,
            measures: [.onTimeRate, .requests], sortColumn: ReportMeasure.requests.rawValue, chart: .bars
        )
        let result = fixture.run(definition)
        // The draft's "Unassigned" group has no deadline to keep or miss.
        let unassigned = try #require(result.chart.first { $0.label == "Unassigned" })
        #expect(unassigned.isBlank)
        let plan = ReportChartLayout.plan(for: result)
        #expect(!plan.points.contains { $0.label == "Unassigned" })
        #expect(plan.points.count == 2)
    }

    // MARK: What is drawn

    @Test("Bars keep the first rows and say whether they are the top ones")
    func truncation() {
        let ranked = (0..<40).map { point("\($0)", Double(40 - $0)) }
        let plan = ReportChartLayout.plan(for: result(ranked))
        #expect(plan.points.count == ReportChartLayout.maximumBars)
        #expect(plan.caption == "Top 12 of 40")

        let unranked = Array(ranked.reversed())
        #expect(ReportChartLayout.plan(for: result(unranked)).caption == "First 12 of 40")

        #expect(ReportChartLayout.plan(for: result(ranked), isPrinted: true).points.count == ReportChartLayout.maximumPrintedBars)
        #expect(ReportChartLayout.plan(for: result(Array(ranked.prefix(5)))).caption == nil)
    }

    @Test("Blank groups don't use up a bar")
    func blanksDoNotCountTowardLimit() {
        let points = (0..<30).map { point("\($0)", Double($0), blank: $0.isMultiple(of: 2)) }
        let plan = ReportChartLayout.plan(for: result(points))
        #expect(plan.points.count == ReportChartLayout.maximumBars)
        #expect(plan.points.allSatisfy { !$0.isBlank })
        #expect(plan.caption == "First 12 of 15")
    }

    @Test("An empty month keeps its place on a time axis")
    func timeAxisKeepsEmptyPeriods() {
        let months = (0..<50).map { point("\($0)", Double($0), blank: $0 == 48) }
        let plan = ReportChartLayout.plan(for: result(months, chart: .columns, groupBy: .monthFiled))
        #expect(plan.points.count == ReportChartLayout.maximumPeriods)
        #expect(plan.points.last?.id == "49")
        #expect(plan.points.contains { $0.id == "48" && $0.isBlank })
        #expect(plan.caption == "Latest 36")
    }

    @Test("A donut sums its small slices into Other and still adds up")
    func donutOther() {
        let points = (0..<20).map { point("\($0)", Double(20 - $0)) } + [point("zero", 0), point("blank", 0, blank: true)]
        let plan = ReportChartLayout.plan(for: result(points, chart: .donut))
        #expect(plan.points.count == ReportChartLayout.maximumSlices)
        #expect(plan.points.last?.id == ReportChartLayout.otherSliceID)
        #expect(plan.points.last?.label == "Other (13)")
        #expect(plan.points.reduce(0) { $0 + $1.value } == points.reduce(0) { $0 + $1.value })

        let few = Array(points.prefix(4))
        #expect(ReportChartLayout.plan(for: result(few, chart: .donut)).points == few)
    }

    // MARK: Size

    @Test("A bar chart is as tall as its bars need")
    func barHeight() {
        let three = ReportChartLayout.height(for: result((0..<3).map { point("\($0)", 1) }))
        let many = ReportChartLayout.height(for: result((0..<60).map { point("\($0)", 1) }))
        #expect(three == ReportChartLayout.headerHeight + 3 * ReportChartLayout.barRowHeight + ReportChartLayout.valueAxisHeight)
        #expect(many == ReportChartLayout.headerHeight + CGFloat(ReportChartLayout.maximumBars) * ReportChartLayout.barRowHeight + ReportChartLayout.valueAxisHeight)
        #expect(ReportChartLayout.height(for: result([point("a", 1)], chart: .donut)) == ReportChartLayout.headerHeight + ReportChartLayout.standardPlotHeight)
    }

    @Test("The label column fits its labels but never crowds out the bars")
    func labelColumn() {
        #expect(ReportChartLayout.labelColumnWidth(longestLabel: 80, chartWidth: 900) == 80)
        #expect(ReportChartLayout.labelColumnWidth(longestLabel: 700, chartWidth: 900) == 280)
        #expect(ReportChartLayout.labelColumnWidth(longestLabel: 700, chartWidth: 400) == 160)
        #expect(ReportChartLayout.labelColumnWidth(longestLabel: 700, chartWidth: 0) == 0)
    }

    // MARK: Axes

    @Test("Count axes use whole numbers; percentages run to 100%")
    func valueTicks() throws {
        #expect(ReportChartLayout.valueTicks(for: [1], kind: .count) == [0, 1])
        #expect(ReportChartLayout.valueTicks(for: [3, 2], kind: .count) == [0, 1, 2, 3])
        #expect(ReportChartLayout.valueTicks(for: [7, 2], kind: .count) == [0, 2, 4, 6, 8])
        #expect(ReportChartLayout.valueTicks(for: [81, 3], kind: .count) == [0, 20, 40, 60, 80, 100])
        #expect(ReportChartLayout.valueTicks(for: [240], kind: .count) == [0, 50, 100, 150, 200, 250])
        #expect(ReportChartLayout.valueTicks(for: [0.33, 1], kind: .percent) == [0, 0.25, 0.5, 0.75, 1])
        #expect(ReportChartLayout.valueTicks(for: [1.5], kind: .days) == [0, 0.5, 1, 1.5])
        #expect(ReportChartLayout.valueTicks(for: [], kind: .count) == [0, 1])
        #expect(ReportChartLayout.valueTicks(for: [0, 0], kind: .money) == [0, 1])
        #expect(ReportChartLayout.valueTicks(for: [129, -20], kind: .money) == nil)

        for maximum in stride(from: 1.0, through: 5000, by: 7) {
            let ticks = try #require(ReportChartLayout.valueTicks(for: [maximum], kind: .count))
            #expect(ticks.allSatisfy { $0 == $0.rounded() }, "Fractional tick for a count of \(maximum)")
            #expect((ticks.last ?? 0) >= maximum, "Axis stops short of \(maximum)")
            #expect(ticks.count <= 7, "\(ticks.count) ticks for \(maximum)")
        }
    }

    @Test("Category labels thin out before they collide")
    func labelStride() {
        #expect(ReportChartLayout.labelStride(count: 6, plotWidth: 600) == 1)
        #expect(ReportChartLayout.labelStride(count: 12, plotWidth: 600) == 2)
        #expect(ReportChartLayout.labelStride(count: 36, plotWidth: 840) == 3)
        #expect(ReportChartLayout.labelStride(count: 0, plotWidth: 840) == 1)
        #expect(ReportChartLayout.labelStride(count: 12, plotWidth: 0) == 1)
    }

    @Test("With a stride, labels start half a stride in and stay inside the chart")
    func strideLabels() {
        #expect((0..<6).filter { ReportChartLayout.isLabelled(index: $0, stride: 1) } == [0, 1, 2, 3, 4, 5])
        #expect((0..<7).filter { ReportChartLayout.isLabelled(index: $0, stride: 2) } == [1, 3, 5])
        #expect((0..<12).filter { ReportChartLayout.isLabelled(index: $0, stride: 6) } == [3, 9])

        // Every label fits between the chart's edges, centered on its column.
        for (count, stride, band) in [(36, 6, 11.0), (16, 2, 30.0), (5, 1, 80.0), (12, 3, 20.0)] {
            for index in 0..<count where ReportChartLayout.isLabelled(index: index, stride: stride) {
                let width = ReportChartLayout.categoryLabelWidth(index: index, count: count, stride: stride, band: band)
                let center = (Double(index) + 0.5) * band
                #expect(center - width / 2 >= 0, "Label \(index) of \(count) hangs off the left")
                #expect(center + width / 2 <= Double(count) * band, "Label \(index) of \(count) hangs off the right")
                #expect(width <= band * Double(stride), "Label \(index) of \(count) runs into the next one")
            }
        }
    }

    @Test("A chart of nothing but zeros or blanks is not drawn")
    func nothingToChart() {
        #expect(ReportChartLayout.hasMarks(result([point("a", 0), point("b", 3)])))
        #expect(!ReportChartLayout.hasMarks(result([point("a", 0), point("b", 0)])))
        #expect(!ReportChartLayout.hasMarks(result([point("a", 5, blank: true)])))
        #expect(!ReportChartLayout.hasMarks(result([])))
        #expect(!ReportChartLayout.hasMarks(result([point("a", 2)], chart: .none)))
    }

    @Test("Statistics slices carry a color only when the group has one")
    func sliceColors() {
        let fixture = ReportFixture()
        let stats = fixture.environment.reporting.statistics(for: fixture.requests, filter: ReportFilter())
        #expect(stats.methods.count > 1)
        // Email and portal used to share one fallback gray, so the donut
        // was a single-colored ring.
        #expect(stats.methods.allSatisfy { $0.colorHex == nil })
        #expect(stats.outcomes.allSatisfy { $0.colorHex != nil })
    }

    // MARK: Table headers

    @Test("Every library column opens wide enough for its whole title")
    func columnsFitTheirTitles() {
        let fixture = ReportFixture()
        for definition in ReportLibrary.all {
            for column in fixture.run(definition).columns {
                #expect(
                    ReportResultTable.idealWidth(column) >= ReportResultTable.headerWidth(column.title),
                    "\(definition.name): \"\(column.title)\" opens truncated"
                )
            }
        }
        let font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
        let title = "Median Days to First Response"
        #expect(ReportResultTable.headerWidth(title) > (title as NSString).size(withAttributes: [.font: font]).width)
    }
}
