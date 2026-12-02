//
//  IntegrityCheckSheet.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Verify Integrity: hashes every document and saved message (of one
//  request or of the whole library) and compares each with the fingerprint
//  taken when it was filed, then checks every timeline entry against its
//  seal. Shows what no longer matches; changes nothing.
//

import AppKit
import SwiftData
import SwiftUI

struct IntegrityCheckSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    /// Nil checks the whole library.
    let request: RecordsRequest?

    @State private var report: IntegrityReport?

    var body: some View {
        VStack(spacing: 0) {
            Text(request == nil ? "Verify Library Integrity" : "Verify Integrity")
                .font(.headline)
                .padding(.top, 18)
                .padding(.bottom, 12)

            Group {
                if let report {
                    IntegrityReportView(report: report)
                } else {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("Comparing each file with its fingerprint and each timeline entry with its seal…")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 160)
                    .padding(.horizontal, 24)
                }
            }

            Divider()

            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(width: 520)
        .task {
            report = await environment.integrity.verify(request: request, context: modelContext)
        }
    }
}

struct IntegrityReportView: View {
    let report: IntegrityReport

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            IntegritySummaryRow(
                isClean: report.problems.isEmpty,
                headline: IntegrityWording.headline(for: report),
                counts: IntegrityWording.counts(for: report)
            )

            if !report.problems.isEmpty {
                IntegrityProblemList {
                    ForEach(report.problems) { finding in
                        IntegrityProblemRow(finding: finding)
                        Divider()
                    }
                }
                Text("A changed file is not the file Custodian received: it was edited, replaced or damaged after it was filed. Linked files live outside Custodian, where any app can change them. Nothing has been repaired or removed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            IntegritySummaryRow(
                isClean: report.brokenTimelines.isEmpty,
                headline: IntegrityWording.timelineHeadline(for: report),
                counts: IntegrityWording.timelineCounts(for: report)
            )

            if !report.brokenTimelines.isEmpty {
                IntegrityProblemList {
                    ForEach(report.brokenTimelines) { finding in
                        TimelineProblemRow(finding: finding)
                        Divider()
                    }
                }
                Text("An entry that doesn’t match its seal was changed after Custodian wrote it, by another tool or by damage on disk. Nothing has been repaired or removed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if report.timelines.count == 1, let seal = report.timelines.first?.report.headSeal, !seal.isEmpty {
                TimelineSealLine(seal: seal)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One half of the report: the files, or the timeline.
private struct IntegritySummaryRow: View {
    let isClean: Bool
    let headline: String
    let counts: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isClean ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.largeTitle)
                .symbolRenderingMode(isClean ? .hierarchical : .multicolor)
                .foregroundStyle(isClean ? Color.green : Color.primary)
                .frame(width: 40)
                .accessibilityLabel(isClean ? "Passed" : "Needs a look")
            VStack(alignment: .leading, spacing: 4) {
                Text(headline)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if !counts.isEmpty {
                    Text(counts)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct IntegrityProblemList<Rows: View>: View {
    @ViewBuilder let rows: Rows

    var body: some View {
        ScrollView {
            VStack(spacing: 0) { rows }
        }
        .frame(maxHeight: 200)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// The newest seal of one request's timeline, to note somewhere else.
private struct TimelineSealLine: View {
    let seal: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Timeline seal")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(seal)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help("One value that stands for the whole timeline as it is now. Keep a copy somewhere else and you can show later that nothing before today was changed.")
            }
            Spacer(minLength: 8)
            Button("Copy Timeline Seal") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(seal, forType: .string)
            }
            .controlSize(.small)
        }
    }
}

private struct TimelineProblemRow: View {
    let finding: TimelineFinding

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "clock.badge.exclamationmark")
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(finding.requestTitle)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(finding.requestTitle)
                Text(IntegrityWording.detail(for: finding.report))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Text("Altered")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(.quaternary, in: Capsule())
                .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct IntegrityProblemRow: View {
    let finding: IntegrityFinding

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: finding.status == .missing ? "questionmark.folder" : "doc.badge.ellipsis")
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(finding.name)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(finding.name)
                Text(IntegrityWording.detail(for: finding))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if finding.status == .changed {
                    Text("Filed as \(finding.recordedSHA256.prefix(16))…  now \(finding.currentSHA256.prefix(16))…")
                        .font(.caption.monospaced())
                        .foregroundStyle(.tertiary)
                        .textSelection(.enabled)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text(finding.status == .missing ? "Missing" : "Changed")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(.quaternary, in: Capsule())
                .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

/// The words Verify Integrity uses, in one place.
enum IntegrityWording {
    static func headline(for report: IntegrityReport) -> String {
        let total = report.findings.count
        if total == 0 { return "There are no files to check." }
        if report.isClean {
            return total == 1 ? "The file is as it was filed." : "All \(total) files are as they were filed."
        }
        let problems = report.problems.count
        return problems == 1 ? "1 file needs a look." : "\(problems) files need a look."
    }

    static func counts(for report: IntegrityReport) -> String {
        var parts: [String] = []
        let verified = report.count(.verified)
        if verified > 0 {
            parts.append(verified == 1 ? "1 matches its fingerprint" : "\(verified) match their fingerprints")
        }
        let changed = report.count(.changed)
        if changed > 0 { parts.append("\(changed) changed") }
        let missing = report.count(.missing)
        if missing > 0 { parts.append("\(missing) missing") }
        let recorded = report.count(.recorded)
        if recorded > 0 { parts.append("\(recorded) fingerprinted just now (filed before fingerprints were kept)") }
        return parts.joined(separator: " · ")
    }

    static func detail(for finding: IntegrityFinding) -> String {
        let kind = finding.kind == .email ? "Saved message" : (finding.isLinked ? "Linked file" : "Document")
        let place = finding.requestTitle.isEmpty ? "not on a request" : "on “\(finding.requestTitle)”"
        return "\(kind) \(place)"
    }

    // MARK: Timeline

    static func timelineHeadline(for report: IntegrityReport) -> String {
        if report.timelineEntryCount == 0 { return "There are no timeline entries to check." }
        let broken = report.brokenTimelines.count
        if broken > 0 {
            if report.timelines.count == 1 { return "The timeline doesn’t match its seals." }
            return broken == 1 ? "1 timeline doesn’t match its seals." : "\(broken) timelines don’t match their seals."
        }
        let sealed = report.timelines.filter { $0.report.sealedCount > 0 }.count
        return sealed == 1 ? "The timeline is as it was sealed." : "All \(sealed) timelines are as they were sealed."
    }

    static func timelineCounts(for report: IntegrityReport) -> String {
        var parts: [String] = []
        let entries = report.timelineEntryCount
        if entries > 0 { parts.append(entries == 1 ? "1 entry sealed" : "\(entries) entries sealed") }
        let removed = report.timelines.reduce(0) { $0 + $1.report.removed.count }
        if removed > 0 {
            let numbers = report.timelines.count == 1 ? " (\(list(report.timelines[0].report.removed)))" : ""
            parts.append("\(removed) removed after sealing\(numbers)")
        }
        let later = report.timelines.reduce(0) { $0 + $1.report.sealedLater }
        if later > 0 { parts.append("\(later) written before sealing began, sealed afterwards") }
        let pending = report.timelines.reduce(0) { $0 + $1.report.pendingCount }
        if pending > 0 { parts.append("\(pending) not sealed yet") }
        return parts.joined(separator: " · ")
    }

    static func detail(for report: TimelineSealReport) -> String {
        var parts: [String] = []
        if !report.altered.isEmpty {
            parts.append(report.altered.count == 1
                ? "Entry \(list(report.altered)) was changed after it was sealed"
                : "Entries \(list(report.altered)) were changed after they were sealed")
        }
        if !report.brokenLinks.isEmpty {
            parts.append(report.brokenLinks.count == 1
                ? "Entry \(list(report.brokenLinks)) doesn’t follow the entry before it"
                : "Entries \(list(report.brokenLinks)) don’t follow the entries before them")
        }
        if report.headMismatch { parts.append("The newest seal on record isn’t the newest entry’s") }
        if !report.removed.isEmpty {
            parts.append("\(report.removed.count) removed (\(list(report.removed)))")
        }
        return parts.joined(separator: ". ") + (parts.isEmpty ? "" : ".")
    }

    /// "No. 3" style numbers, shortened past a dozen.
    private static func list(_ numbers: [Int]) -> String {
        let shown = numbers.prefix(12).map { "No. \($0)" }.joined(separator: ", ")
        return numbers.count > 12 ? "\(shown) and \(numbers.count - 12) more" : shown
    }
}
