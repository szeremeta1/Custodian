//
//  ReportChartView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The chart above a grouped report: bars, columns, a line or a donut of
//  one figure per group, drawn from the report result's own chart points
//  so it always matches the table beneath it. ReportChartLayout decides
//  what is drawn and how big; this file only draws it.
//

import Charts
import SwiftUI

struct ReportChartView: View {
    let result: ReportResult
    /// Printed charts use fixed sizes and fewer bars.
    var isPrinted = false

    private var style: ReportChartStyle { result.definition.chart }

    var body: some View {
        let plan = ReportChartLayout.plan(for: result, isPrinted: isPrinted)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(result.chartTitle)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                if let caption = plan.caption {
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            if plan.points.contains(where: { !$0.isBlank }) {
                chart(plan.points)
                    .accessibilityLabel(result.chartTitle)
            } else {
                Text("Nothing to chart yet.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func chart(_ points: [ReportChartPoint]) -> some View {
        switch style {
        case .none:
            EmptyView()
        case .bars:
            ReportBarChart(
                rows: points.map { point in
                    ReportBarRow(
                        id: point.id, label: point.label, value: point.value,
                        color: color(point, in: points), valueText: Self.label(point.value, kind: result.chartKind)
                    )
                },
                kind: result.chartKind,
                rowHeight: isPrinted ? ReportChartLayout.printedBarRowHeight : ReportChartLayout.barRowHeight,
                isPrinted: isPrinted
            )
        case .columns, .line:
            ReportCategoryChart(
                points: points,
                kind: result.chartKind,
                title: result.chartTitle,
                isLine: style == .line,
                colors: points.map { color($0, in: points) }
            )
        case .donut:
            HStack(alignment: .center, spacing: 24) {
                Chart(points) { point in
                    SectorMark(
                        angle: .value(result.chartTitle, point.value),
                        innerRadius: .ratio(0.6),
                        angularInset: 1
                    )
                    .foregroundStyle(color(point, in: points))
                    .accessibilityLabel(point.label)
                    .accessibilityValue(Self.label(point.value, kind: result.chartKind))
                }
                .chartLegend(.hidden)
                .aspectRatio(1, contentMode: .fit)
                .frame(minWidth: 90)
                ReportChartLegend(points: points, kind: result.chartKind, colors: points.map { color($0, in: points) })
                Spacer(minLength: 0)
            }
        }
    }

    private func color(_ point: ReportChartPoint, in points: [ReportChartPoint]) -> Color {
        if let hex = point.colorHex { return Color(hex: hex) }
        if point.id == ReportChartLayout.otherSliceID { return .gray }
        if style == .donut, let index = points.firstIndex(of: point) {
            return Self.palette[index % Self.palette.count]
        }
        return .accentColor
    }

    /// System colors for groups that have none of their own.
    static let palette: [Color] = [.blue, .orange, .green, .purple, .pink, .teal, .yellow, .indigo, .mint, .red, .brown, .cyan]

    /// A figure written beside a mark: the same text the table shows.
    static func label(_ value: Double, kind: ReportValueKind) -> String {
        switch kind {
        case .percent: value.formatted(.percent.precision(.fractionLength(0)))
        case .money: ReportFormat.money(Decimal(value))
        default: value.formatted(.number.precision(.fractionLength(0...1)))
        }
    }

    /// A tick on the value axis: rounder than the figures themselves.
    static func axisLabel(_ value: Double, kind: ReportValueKind) -> String {
        switch kind {
        case .percent: value.formatted(.percent.precision(.fractionLength(0)))
        case .money: Decimal(value).formatted(.currency(code: "USD").precision(.fractionLength(0)))
        default: value.formatted(.number.precision(.fractionLength(0...1)))
        }
    }
}

// MARK: - Columns and lines

/// Columns or a line over named groups or periods. Category labels are
/// thinned to every nth when the columns get narrow, so they never run
/// into each other, and a period with nothing to measure keeps its place
/// on the axis without a mark.
struct ReportCategoryChart: View {
    let points: [ReportChartPoint]
    let kind: ReportValueKind
    let title: String
    var isLine = false
    var colors: [Color] = []

    /// Room the value axis takes beside the plot, for sizing labels.
    private static let valueAxisAllowance: CGFloat = 44

    private var drawn: [ReportChartPoint] { points.filter { !$0.isBlank } }

    private var ticks: [Double]? {
        ReportChartLayout.valueTicks(for: drawn.map(\.value), kind: kind)
    }

    private func color(_ point: ReportChartPoint) -> Color {
        guard let index = points.firstIndex(of: point), colors.indices.contains(index) else { return .accentColor }
        return colors[index]
    }

    var body: some View {
        GeometryReader { proxy in
            let plotWidth = max(proxy.size.width - Self.valueAxisAllowance, 1)
            let stride = ReportChartLayout.labelStride(count: points.count, plotWidth: plotWidth)
            let band = plotWidth / CGFloat(max(points.count, 1))
            scaled(categories(stride: stride, band: band))
        }
    }

    /// The marks on their category axis, labelling every `stride`th group.
    private func categories(stride: Int, band: CGFloat) -> some View {
        let indexes = Dictionary(points.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        return Chart {
            if isLine {
                lineMarks
            } else {
                columnMarks(annotated: stride == 1)
            }
        }
        .chartXScale(domain: points.map(\.id))
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel {
                    categoryLabel(value.as(String.self).flatMap { indexes[$0] }, stride: stride, band: band)
                }
            }
        }
    }

    @ViewBuilder
    private func categoryLabel(_ index: Int?, stride: Int, band: CGFloat) -> some View {
        if let index, ReportChartLayout.isLabelled(index: index, stride: stride) {
            Text(points[index].label)
                .lineLimit(stride == 1 ? 2 : 1)
                .truncationMode(.tail)
                .multilineTextAlignment(.center)
                .frame(width: ReportChartLayout.categoryLabelWidth(
                    index: index, count: points.count, stride: stride, band: band, trailingRoom: Self.valueAxisAllowance
                ))
        }
    }

    @ChartContentBuilder
    private var lineMarks: some ChartContent {
        ForEach(drawn) { point in
            AreaMark(x: .value("Period", point.id), y: .value(title, point.value))
                .foregroundStyle(.tint.opacity(0.12))
            LineMark(x: .value("Period", point.id), y: .value(title, point.value))
                .foregroundStyle(.tint)
            PointMark(x: .value("Period", point.id), y: .value(title, point.value))
                .foregroundStyle(.tint)
                .symbolSize(18)
                .accessibilityLabel(point.label)
                .accessibilityValue(ReportChartView.label(point.value, kind: kind))
        }
    }

    @ChartContentBuilder
    private func columnMarks(annotated: Bool) -> some ChartContent {
        ForEach(drawn) { point in
            BarMark(x: .value("Group", point.id), y: .value(title, point.value), width: .ratio(0.62))
                .foregroundStyle(color(point))
                .cornerRadius(3)
                .annotation(position: .top, spacing: 3) {
                    if annotated {
                        Text(ReportChartView.label(point.value, kind: kind))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .accessibilityLabel(point.label)
                .accessibilityValue(ReportChartView.label(point.value, kind: kind))
        }
    }

    private func tickLabel(_ value: AxisValue) -> some View {
        Text(value.as(Double.self).map { ReportChartView.axisLabel($0, kind: kind) } ?? "")
    }

    /// The value axis: fixed ticks from zero, with headroom above the
    /// tallest column for its figure.
    @ViewBuilder
    private func scaled(_ chart: some View) -> some View {
        if let ticks, let upper = ticks.last {
            chart
                .chartYScale(domain: 0...upper, range: .plotDimension(endPadding: 16))
                .chartYAxis {
                    AxisMarks(values: ticks) { value in
                        AxisGridLine()
                        AxisValueLabel { tickLabel(value) }
                    }
                }
        } else {
            chart
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        AxisValueLabel { tickLabel(value) }
                    }
                }
        }
    }
}

// MARK: - Legend

/// A color key beside a donut, with each slice's figure and share.
struct ReportChartLegend: View {
    let points: [ReportChartPoint]
    let kind: ReportValueKind
    let colors: [Color]

    /// Shares only mean something for figures that add up.
    private var total: Double {
        kind == .count || kind == .money ? points.reduce(0) { $0 + $1.value } : 0
    }

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 5) {
            ForEach(Array(points.enumerated()), id: \.element.id) { index, point in
                GridRow {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(colors.indices.contains(index) ? colors[index] : .gray)
                            .frame(width: 8, height: 8)
                        Text(point.label)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .help(point.label)
                    }
                    Text(ReportChartView.label(point.value, kind: kind))
                        .monospacedDigit()
                        .gridColumnAlignment(.trailing)
                    Text(total > 0 ? (point.value / total).formatted(.percent.precision(.fractionLength(0))) : "")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .gridColumnAlignment(.trailing)
                }
                .font(.callout)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: 340, alignment: .leading)
    }
}
