//
//  AppEnvironment+Corrections.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Where corrections files are applied from: File → Apply Corrections File…
//  and, at launch, an `apply-corrections.json` left in the app's Documents
//  folder (inside the sandbox container). Either way the work is done by
//  `CorrectionsService` on the main context, and a report goes next to the
//  file: `apply-corrections-report-<timestamp>.txt` and `.json`.
//

import Foundation
import OSLog
import SwiftData

nonisolated enum CorrectionsFileLocation {
    static let launchFileName = "apply-corrections.json"

    /// The app's Documents folder (the sandbox container's, when sandboxed).
    static var documentsURL: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
    }
}

extension AppEnvironment {
    private static let correctionsLogger = Logger(subsystem: "aszeremeta.CustodianApp", category: "Corrections")

    private var correctionsService: CorrectionsService {
        CorrectionsService(workflow: workflow, statusCatalog: statusCatalog)
    }

    /// Applies a corrections file the user chose (File → Apply Corrections
    /// File…) and writes its report to `reportDirectory`.
    @discardableResult
    func applyCorrectionsFile(
        data: Data,
        fileName: String,
        reportDirectory: URL? = CorrectionsFileLocation.documentsURL,
        now: Date = .now
    ) -> CorrectionsReport {
        let report = correctionsService.apply(data: data, fileName: fileName, context: modelContainer.mainContext, now: now)
        if report.wasApplied, !settings.appliedCorrectionsSHAs.contains(report.sha256) {
            settings.appliedCorrectionsSHAs.append(report.sha256)
        }
        Self.writeCorrectionsReport(report, to: reportDirectory)
        Self.correctionsLogger.info("Corrections \(fileName, privacy: .public): \(report.summary, privacy: .public)")
        return report
    }

    /// Launch-time hook: applies `apply-corrections.json` from `directory`
    /// once. A file is applied when its SHA-256 isn't already recorded in
    /// the settings; afterwards it is renamed `apply-corrections.json.applied`.
    /// A refused file is left where it is (and retried next launch).
    @discardableResult
    func applyPendingCorrectionsFileIfNeeded(
        in directory: URL? = CorrectionsFileLocation.documentsURL,
        now: Date = .now
    ) -> CorrectionsReport? {
        guard let directory else { return nil }
        let fileURL = directory.appending(path: CorrectionsFileLocation.launchFileName)
        guard FileManager.default.fileExists(atPath: fileURL.path), let data = try? Data(contentsOf: fileURL) else {
            return nil
        }
        let sha = CorrectionsService.sha256Hex(of: data)
        if settings.appliedCorrectionsSHAs.contains(sha) {
            // Applied before, but the file is still here (the rename failed
            // or the file was put back): never apply it twice.
            Self.markCorrectionsFileApplied(fileURL, now: now)
            return nil
        }
        let report = applyCorrectionsFile(data: data, fileName: CorrectionsFileLocation.launchFileName, reportDirectory: directory, now: now)
        if report.wasApplied { Self.markCorrectionsFileApplied(fileURL, now: now) }
        return report
    }

    /// Everything that used to run on its own at launch (register sync,
    /// then a corrections file left in Documents). Does nothing, and
    /// touches nothing, unless the `VesperPlumbing` flag is on.
    @discardableResult
    func runLaunchPlumbingIfEnabled(
        in directory: URL? = CorrectionsFileLocation.documentsURL,
        now: Date = .now
    ) -> CorrectionsReport? {
        guard settings.vesperPlumbing else { return nil }
        autoSyncRecordsRegisterIfNeeded()
        return applyPendingCorrectionsFileIfNeeded(in: directory, now: now)
    }

    // MARK: Files

    private static func markCorrectionsFileApplied(_ fileURL: URL, now: Date) {
        var target = fileURL.appendingPathExtension("applied")
        if FileManager.default.fileExists(atPath: target.path) {
            target = fileURL.appendingPathExtension("applied-\(Int(now.timeIntervalSince1970))")
        }
        do {
            try FileManager.default.moveItem(at: fileURL, to: target)
        } catch {
            correctionsLogger.error("Couldn't rename \(fileURL.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    @discardableResult
    static func writeCorrectionsReport(_ report: CorrectionsReport, to directory: URL?) -> URL? {
        guard let directory else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stem = "apply-corrections-report-" + formatter.string(from: report.startedAt)
        let textURL = directory.appending(path: stem + ".txt")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try report.text().write(to: textURL, atomically: true, encoding: .utf8)
            try report.jsonData()?.write(to: directory.appending(path: stem + ".json"), options: .atomic)
            return textURL
        } catch {
            correctionsLogger.error("Couldn't write the corrections report: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
