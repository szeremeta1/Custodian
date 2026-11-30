//
//  ReportChartView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The chart above a grouped report: bars, columns, a line or a donut of
//  one figure per group, drawn from the report result's own chart points
//  so it always matches the table beneath it.
//

import Charts
import SwiftUI

struct ReportChartView: View {
    let result: ReportResult
    /// Printed charts skip hover and keep to a fixed number of bars.
    var isPrinted = false

    /// Bars past this many make the chart unreadable; the table has them all.
    static let maximumMarks = 15

    private var style: ReportChartStyle { result.definition.chart }

    private var points: [ReportChartPoint] {
        // Time series keep every period; others keep the biggest groups.
        if result.definition.groupBy?.isTimeSeries == true || style == .line {
            return Array(result.chart.suffix(36))
        }
        return Array(result.chart.prefix(Self.maximumMarks))
    }

    private var isTruncated: Bool { points.count < result.chart.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(result.chartTitle)
                    .font(.headline)
                Spacer()
                if isTruncated {
                    Text(style == .line ? "Latest \(points.count)" : "Top \(points.count) of \(result.chart.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            chart
                .accessibilityLabel(result.chartTitle)
        }
    }

    @ViewBuilder
    private var chart: some View {
        switch style {
        case .none:
            EmptyView()
        case .bars:
            Chart(points) { point in
                BarMark(
                    x: .value(result.chartTitle, point.value),
                    y: .value("Group", point.label)
                )
                .foregroundStyle(color(point))
                .annotation(position: .trailing, alignment: .leading) {
                    Text(Self.label(point.value, kind: result.chartKind))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .accessibilityLabel(point.label)
                .accessibilityValue(Self.label(point.value, kind: result.chartKind))
            }
            .chartYAxis {
                AxisMarks { _ in
                    AxisValueLabel(horizontalSpacing: 6)
                }
            }
            .chartXAxis { valueAxis }
        case .columns:
            Chart(points) { point in
                BarMark(
                    x: .value("Group", point.label),
                    y: .value(result.chartTitle, point.value)
                )
                .foregroundStyle(color(point))
                .accessibilityLabel(point.label)
                .accessibilityValue(Self.label(point.value, kind: result.chartKind))
            }
            .chartYAxis { valueAxis }
        case .line:
            Chart(points) { point in
                AreaMark(
                    x: .value("Period", point.label),
                    y: .value(result.chartTitle, point.value)
                )
                .foregroundStyle(.tint.opacity(0.12))
                LineMark(
                    x: .value("Period", point.label),
                    y: .value(result.chartTitle, point.value)
                )
                .foregroundStyle(.tint)
                PointMark(
                    x: .value("Period", point.label),
                    y: .value(result.chartTitle, point.value)
                )
                .foregroundStyle(.tint)
                .symbolSize(18)
                .accessibilityLabel(point.label)
                .accessibilityValue(Self.label(point.value, kind: result.chartKind))
            }
            .chartYAxis { valueAxis }
        case .donut:
            HStack(alignment: .center, spacing: 24) {
                Chart(points) { point in
                    SectorMark(
                        angle: .value(result.chartTitle, point.value),
                        innerRadius: .ratio(0.6),
                        angularInset: 1
                    )
                    .foregroundStyle(color(point))
                    .accessibilityLabel(point.label)
                    .accessibilityValue(Self.label(point.value, kind: result.chartKind))
                }
                .chartLegend(.hidden)
                .aspectRatio(1, contentMode: .fit)
                ReportChartLegend(points: points, kind: result.chartKind, colors: points.map(color))
            }
        }
    }

    private var valueAxis: some AxisContent {
        AxisMarks { value in
            AxisGridLine()
            AxisValueLabel {
                if let number = value.as(Double.self) {
                    Text(Self.label(number, kind: result.chartKind))
                }
            }
        }
    }

    private func color(_ point: ReportChartPoint) -> Color {
        if let hex = point.colorHex { return Color(hex: hex) }
        if style == .donut, let index = points.firstIndex(of: point) {
            return Self.palette[index % Self.palette.count]
        }
        return .accentColor
    }

    /// System colors for groups that have none of their own.
    static let palette: [Color] = [.blue, .orange, .green, .purple, .pink, .teal, .yellow, .indigo, .mint, .red, .brown, .cyan, .gray]

    static func label(_ value: Double, kind: ReportValueKind) -> String {
        switch kind {
        case .percent: value.formatted(.percent.precision(.fractionLength(0)))
        case .money: Decimal(value).formatted(.currency(code: "USD").precision(.fractionLength(0)))
        case .days: value.formatted(.number.precision(.fractionLength(0...1)))
        default: value.formatted(.number.precision(.fractionLength(0...1)))
        }
    }
}

/// A color key beside a donut, with each slice's figure.
struct ReportChartLegend: View {
    let points: [ReportChartPoint]
    let kind: ReportValueKind
    let colors: [Color]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(points.enumerated()), id: \.element.id) { index, point in
                HStack(spacing: 6) {
                    Circle()
                        .fill(colors.indices.contains(index) ? colors[index] : .gray)
                        .frame(width: 8, height: 8)
                    Text(point.label)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(ReportChartView.label(point.value, kind: kind))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .font(.callout)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: 280)
    }
}
