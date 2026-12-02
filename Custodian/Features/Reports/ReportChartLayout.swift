//
//  ReportChartLayout.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The arithmetic behind a report chart: which points are drawn, how
//  tall the chart is, where the value axis ticks fall and how many
//  category labels fit. Pure values with no SwiftUI, so every rule here
//  is unit-tested. The chart views only draw what this decides.
//

import CoreGraphics
import Foundation

nonisolated enum ReportChartLayout {
    // MARK: Limits and sizes

    /// Bars past this many make the chart taller than the table it
    /// introduces; the table has every row.
    static let maximumBars = 12
    /// A printed page has less room above the rows.
    static let maximumPrintedBars = 10
    /// Columns for groups that are not periods of time.
    static let maximumColumns = 16
    /// Months, quarters or years on a time axis.
    static let maximumPeriods = 36
    /// Slices a donut can show before the small ones blur together; the
    /// rest are summed into "Other".
    static let maximumSlices = 8

    static let barRowHeight: CGFloat = 22
    static let printedBarRowHeight: CGFloat = 14
    /// The value axis labels under a bar chart.
    static let valueAxisHeight: CGFloat = 20
    /// The chart's title line and the gap beneath it.
    static let headerHeight: CGFloat = 26
    /// The plot of a column, line or donut chart.
    static let standardPlotHeight: CGFloat = 200
    /// Narrower than this, a category label under a column is unreadable.
    static let minimumCategoryLabelWidth: CGFloat = 60

    static let otherSliceID = "report.chart.other"

    // MARK: What is drawn

    struct Plan: Equatable, Sendable {
        /// The points to draw, in order. A blank point keeps its place on
        /// a time axis but gets no mark.
        var points: [ReportChartPoint]
        /// "Top 12 of 199", "Latest 36", or nil when everything is shown.
        var caption: String?
    }

    static func isTimeAxis(_ definition: ReportDefinition) -> Bool {
        definition.groupBy?.isTimeSeries == true || definition.chart == .line
    }

    /// The points a chart draws from a report's result. Groups with
    /// nothing to measure are left out (never drawn as zero), except on a
    /// time axis, where an empty period keeps its slot.
    static func plan(for result: ReportResult, isPrinted: Bool = false) -> Plan {
        let definition = result.definition
        if isTimeAxis(definition) {
            let points = Array(result.chart.suffix(maximumPeriods))
            return Plan(points: points, caption: points.count < result.chart.count ? "Latest \(points.count)" : nil)
        }

        let measured = result.chart.filter { !$0.isBlank }
        switch definition.chart {
        case .donut:
            return Plan(points: slices(measured.filter { $0.value > 0 }), caption: nil)
        case .columns:
            return truncated(measured, to: maximumColumns)
        default:
            return truncated(measured, to: isPrinted ? maximumPrintedBars : maximumBars)
        }
    }

    /// Whether there is anything to draw: at least one group with a
    /// figure other than zero. A chart of nothing but zeros is noise, so
    /// the report shows its table alone.
    static func hasMarks(_ result: ReportResult, isPrinted: Bool = false) -> Bool {
        guard result.definition.layout == .grouped, result.definition.chart != .none else { return false }
        return plan(for: result, isPrinted: isPrinted).points.contains { !$0.isBlank && $0.value != 0 }
    }

    private static func truncated(_ points: [ReportChartPoint], to limit: Int) -> Plan {
        guard points.count > limit else { return Plan(points: points, caption: nil) }
        // "Top" only when the rows really are ranked by the charted figure.
        let values = points.map(\.value)
        let isRanked = zip(values, values.dropFirst()).allSatisfy { $0 >= $1 }
        return Plan(points: Array(points.prefix(limit)), caption: "\(isRanked ? "Top" : "First") \(limit) of \(points.count)")
    }

    /// At most `maximumSlices` slices: the leading ones as they are, the
    /// rest summed into "Other" so the ring still adds up to the whole.
    static func slices(_ points: [ReportChartPoint]) -> [ReportChartPoint] {
        guard points.count > maximumSlices else { return points }
        let kept = points.prefix(maximumSlices - 1)
        let rest = points.dropFirst(maximumSlices - 1)
        let other = ReportChartPoint(
            id: otherSliceID, label: "Other (\(rest.count))", value: rest.reduce(0) { $0 + $1.value }, colorHex: nil
        )
        return Array(kept) + [other]
    }

    // MARK: Height

    /// The chart's whole height, title included: bar charts grow with
    /// their rows so every bar and its label get a full line.
    static func height(for result: ReportResult, isPrinted: Bool = false) -> CGFloat {
        guard result.definition.chart == .bars else { return headerHeight + standardPlotHeight }
        let rows = max(plan(for: result, isPrinted: isPrinted).points.count, 1)
        return headerHeight + CGFloat(rows) * (isPrinted ? printedBarRowHeight : barRowHeight) + valueAxisHeight
    }

    // MARK: Value axis

    /// Evenly spaced ticks from zero to just past the largest value:
    /// whole numbers for counts, quarters for percentages. Nil when a
    /// value is negative (a refund month), where the automatic axis is
    /// the honest one.
    static func valueTicks(for values: [Double], kind: ReportValueKind) -> [Double]? {
        guard !values.contains(where: { $0 < 0 }) else { return nil }
        let maximum = values.max() ?? 0
        if kind == .percent, maximum <= 1 {
            return [0, 0.25, 0.5, 0.75, 1]
        }
        guard maximum > 0 else { return [0, 1] }
        let step = tickStep(maximum: maximum, wholeNumbers: kind == .count || kind == .flag)
        let count = Int((maximum / step).rounded(.up))
        return (0...max(count, 1)).map { Double($0) * step }
    }

    private static func tickStep(maximum: Double, wholeNumbers: Bool) -> Double {
        let rough = maximum / 5
        let magnitude = pow(10, floor(log10(rough)))
        let candidates: [Double] = wholeNumbers ? [1, 2, 5, 10] : [1, 2, 2.5, 5, 10]
        let step = (candidates.first { $0 * magnitude >= rough } ?? 10) * magnitude
        return wholeNumbers ? max(1, step.rounded(.up)) : step
    }

    // MARK: Category labels

    /// Show every nth category label so each has room: 1 shows them all.
    static func labelStride(count: Int, plotWidth: CGFloat, minimumLabelWidth: CGFloat = minimumCategoryLabelWidth) -> Int {
        guard count > 0, plotWidth > 0 else { return 1 }
        let band = plotWidth / CGFloat(count)
        return max(1, Int((minimumLabelWidth / band).rounded(.up)))
    }

    /// Whether the category at `index` is one of the labelled ones. With
    /// a stride, labelling starts half a stride in, so the first label
    /// has room on its left instead of hanging off the chart's edge.
    static func isLabelled(index: Int, stride: Int) -> Bool {
        let first = stride / 2
        return index >= first && (index - first).isMultiple(of: max(stride, 1))
    }

    /// How wide the label under the category at `index` may be: its
    /// share of the axis, less a gap, and never past either end of the
    /// chart (the label is centered under its column).
    static func categoryLabelWidth(index: Int, count: Int, stride: Int, band: CGFloat, trailingRoom: CGFloat = 0) -> CGFloat {
        let share = band * CGFloat(max(stride, 1)) - 4
        let left = (CGFloat(index) + 0.5) * band
        let right = (CGFloat(count - index) - 0.5) * band + trailingRoom
        return max(1, min(share, 2 * min(left, right)))
    }

    /// The label column beside horizontal bars: as wide as the longest
    /// label needs, but never more than a share of the chart, so long
    /// agency names truncate instead of squeezing the bars out.
    static func labelColumnWidth(longestLabel: CGFloat, chartWidth: CGFloat) -> CGFloat {
        let limit = min(280, chartWidth * 0.4)
        return max(0, min(longestLabel.rounded(.up), limit))
    }
}
