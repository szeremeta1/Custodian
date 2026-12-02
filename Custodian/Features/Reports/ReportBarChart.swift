//
//  ReportBarChart.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Horizontal bars with their labels in a column of their own, the way
//  Storage and Screen Time list things: name on the left, bar beside it,
//  figure after the bar. Reports and Statistics both draw their bar
//  charts with this one view.
//
//  The labels are laid out here rather than by Swift Charts' category
//  axis. That axis draws each label inside the plot at the top edge of
//  its row and shrinks the bars to hairlines, so names were struck
//  through by the bar of the row above. Rows are placed on a numeric
//  scale instead, one unit per row, so a label and its bar always share
//  the same line whatever the system's axis defaults are.
//

import AppKit
import Charts
import SwiftUI

/// One row of a bar chart: a label, one or more stacked segments, and
/// the figure written after the bar.
struct ReportBarRow: Identifiable {
    struct Segment {
        var value: Double
        var color: Color
    }

    var id: String
    var label: String
    var segments: [Segment]
    var valueText: String

    init(id: String, label: String, segments: [Segment], valueText: String) {
        self.id = id
        self.label = label
        self.segments = segments
        self.valueText = valueText
    }

    init(id: String, label: String, value: Double, color: Color, valueText: String) {
        self.init(id: id, label: label, segments: [Segment(value: value, color: color)], valueText: valueText)
    }

    var total: Double { segments.reduce(0) { $0 + $1.value } }
}

struct ReportBarChart: View {
    let rows: [ReportBarRow]
    var kind: ReportValueKind = .count
    var rowHeight: CGFloat = ReportChartLayout.barRowHeight
    /// Printed charts use fixed point sizes, like the rest of the page.
    var isPrinted = false

    /// One stacked piece of one row, placed on the numeric row scale.
    private struct Span: Identifiable {
        let id: String
        let label: String
        let valueText: String
        let start: Double
        let end: Double
        let low: Double
        let high: Double
        let color: Color
    }

    /// Where a row's figure is written: the end of its bar.
    private struct Tip: Identifiable {
        let id: String
        let valueText: String
        let end: Double
        let low: Double
        let high: Double
    }

    private var labelFont: Font { isPrinted ? .system(size: 8.5) : .callout }
    private var valueFont: Font { isPrinted ? .system(size: 8) : .caption }
    private var labelNSFont: NSFont { isPrinted ? .systemFont(ofSize: 8.5) : .preferredFont(forTextStyle: .callout) }
    private var valueNSFont: NSFont { isPrinted ? .systemFont(ofSize: 8) : .preferredFont(forTextStyle: .caption1) }

    private var plotHeight: CGFloat { CGFloat(rows.count) * rowHeight }

    var body: some View {
        GeometryReader { proxy in
            let labelWidth = ReportChartLayout.labelColumnWidth(
                longestLabel: Self.widest(rows.map(\.label), font: labelNSFont),
                chartWidth: proxy.size.width
            )
            HStack(alignment: .top, spacing: 8) {
                labels(width: labelWidth)
                chart
            }
        }
        .frame(height: plotHeight + ReportChartLayout.valueAxisHeight, alignment: .top)
    }

    // MARK: Labels

    private func labels(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                Text(row.label)
                    .font(labelFont)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(width: width, height: rowHeight, alignment: .leading)
                    .help(row.label)
            }
        }
        // VoiceOver reads each bar with its label and figure.
        .accessibilityHidden(true)
    }

    // MARK: Bars

    private var spans: [Span] {
        var spans: [Span] = []
        for (index, row) in rows.enumerated() {
            let top = Double(rows.count - index)
            var start = 0.0
            for (segmentIndex, segment) in row.segments.enumerated() where segment.value != 0 {
                spans.append(Span(
                    id: "\(row.id)#\(segmentIndex)", label: row.label, valueText: row.valueText,
                    start: start, end: start + segment.value, low: top - 0.8, high: top - 0.2, color: segment.color
                ))
                start += segment.value
            }
        }
        return spans
    }

    private var tips: [Tip] {
        rows.enumerated().map { index, row in
            let top = Double(rows.count - index)
            return Tip(id: row.id, valueText: row.valueText, end: max(row.total, 0), low: top - 0.8, high: top - 0.2)
        }
    }

    private var ticks: [Double]? {
        ReportChartLayout.valueTicks(for: rows.map(\.total), kind: kind)
    }

    /// Room past the longest bar for its figure, so "100%" is never clipped.
    private var tipRoom: CGFloat {
        Self.widest(rows.map(\.valueText), font: valueNSFont) + 10
    }

    @ChartContentBuilder
    private var spanMarks: some ChartContent {
        ForEach(spans) { span in
            RectangleMark(
                xStart: .value("Start", span.start),
                xEnd: .value("End", span.end),
                yStart: .value("Row", span.low),
                yEnd: .value("Row", span.high)
            )
            .foregroundStyle(span.color)
            .cornerRadius(isPrinted ? 1.5 : 3)
            .accessibilityLabel(span.label)
            .accessibilityValue(span.valueText)
        }
    }

    /// An invisible mark at the end of each bar that carries its figure.
    @ChartContentBuilder
    private var tipMarks: some ChartContent {
        ForEach(tips) { tip in
            RectangleMark(
                xStart: .value("Start", tip.end),
                xEnd: .value("End", tip.end),
                yStart: .value("Row", tip.low),
                yEnd: .value("Row", tip.high)
            )
            .foregroundStyle(.clear)
            .annotation(position: .trailing, alignment: .leading, spacing: 5) {
                tipLabel(tip.valueText)
            }
            .accessibilityHidden(true)
        }
    }

    private func tipLabel(_ text: String) -> some View {
        Text(text)
            .font(valueFont)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
    }

    private var marks: some View {
        Chart {
            spanMarks
            tipMarks
        }
        .chartYScale(domain: 0...Double(max(rows.count, 1)))
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartPlotStyle { plot in
            plot.frame(height: plotHeight)
        }
    }

    private func tickLabel(_ value: AxisValue) -> some View {
        Text(value.as(Double.self).map { ReportChartView.axisLabel($0, kind: kind) } ?? "")
            .font(valueFont)
    }

    @ViewBuilder
    private var chart: some View {
        if let ticks, let upper = ticks.last {
            marks
                .chartXScale(domain: 0...upper, range: .plotDimension(endPadding: tipRoom))
                .chartXAxis {
                    AxisMarks(values: ticks) { value in
                        AxisGridLine()
                        AxisValueLabel { tickLabel(value) }
                    }
                }
        } else {
            marks
                .chartXScale(range: .plotDimension(endPadding: tipRoom))
                .chartXAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        AxisValueLabel { tickLabel(value) }
                    }
                }
        }
    }

    // MARK: Measuring

    /// The width of the widest of some strings in a font, so the label
    /// column is exactly as wide as it needs to be.
    static func widest(_ strings: [String], font: NSFont) -> CGFloat {
        strings.reduce(0) { widest, string in
            max(widest, (string as NSString).size(withAttributes: [.font: font]).width)
        }
        .rounded(.up) + 2
    }
}
