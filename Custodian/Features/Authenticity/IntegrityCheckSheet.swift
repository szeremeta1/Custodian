//
//  IntegrityCheckSheet.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Verify Files: hashes every document and saved message (of one request
//  or of the whole library) and compares each with the fingerprint taken
//  when it was filed. Shows what no longer matches; changes nothing.
//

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
            Text(request == nil ? "Verify All Files" : "Verify Files")
                .font(.headline)
                .padding(.top, 18)
                .padding(.bottom, 12)

            Group {
                if let report {
                    IntegrityReportView(report: report)
                } else {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("Comparing each file with the fingerprint taken when it was filed…")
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
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: report.isClean ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.largeTitle)
                    .symbolRenderingMode(report.isClean ? .hierarchical : .multicolor)
                    .foregroundStyle(report.isClean ? Color.green : Color.primary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(IntegrityWording.headline(for: report))
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(IntegrityWording.counts(for: report))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !report.problems.isEmpty {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(report.problems) { finding in
                            IntegrityProblemRow(finding: finding)
                            Divider()
                        }
                    }
                }
                .frame(maxHeight: 260)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                Text("A changed file is not the file Custodian received: it was edited, replaced or damaged after it was filed. Linked files live outside Custodian, where any app can change them. Nothing has been repaired or removed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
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

/// The words Verify Files uses, in one place.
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
}
