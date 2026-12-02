//
//  EvidencePackage.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  One request, packaged for someone who has to rely on it: an editor, a
//  lawyer, the GRC, a court. The package is a zip (optionally encrypted
//  with a passphrase) holding the files exactly as Custodian holds them,
//  the request and its timeline, and a manifest of SHA-256 fingerprints
//  that anyone can check without Custodian:
//
//    README.txt       what this is and how to check it
//    request.json     the request, as Export writes it
//    timeline.json    every timeline entry, oldest first
//    manifest.json    each file: path, size, fingerprint now, fingerprint
//                     recorded when it was filed, and whether they match
//    SHA256SUMS       the same fingerprints for `shasum -a 256 -c`
//    Documents/…      the documents, byte for byte
//    Mail/…           the saved messages, byte for byte
//
//  The package's own fingerprint is the SHA-256 of SHA256SUMS. Kept
//  somewhere separate (an email to yourself, a printed page), it shows
//  later that no file in the package was changed, added or removed.
//  Nothing in the library is changed by making a package.
//

import Foundation

nonisolated struct EvidencePackageInput: Sendable {
    struct TimelineEntry: Codable, Sendable, Equatable {
        var occurredAt: Date
        var recordedAt: Date
        var kind: String
        var title: String
        var detail: String
        /// Nil for an entry that was not sealed.
        var seal: Seal?

        /// The entry's seal with everything it was computed from, so it
        /// can be worked out again without Custodian.
        struct Seal: Codable, Sendable, Equatable {
            var number: Int
            var seal: String
            var previousSeal: String
            var earlierNumbers: [Int]
            var occurredAtMilliseconds: Int64
            var recordedAtMilliseconds: Int64
            var sealedAtMilliseconds: Int64
        }
    }

    /// How the timeline stood against its seals when the package was made.
    struct TimelineSealSummary: Codable, Sendable, Equatable {
        /// The newest seal: one value that stands for the whole timeline.
        var newestSeal: String
        var sealedEntries: Int
        /// Every entry present matches its seal and follows the one before.
        var intact: Bool
        /// Numbers of entries that no longer match their seal or place.
        var altered: [Int]
        /// Numbers of entries removed after they were sealed.
        var removed: [Int]
    }

    struct File: Sendable {
        enum Kind: String, Codable, Sendable { case document, email }

        var kind: Kind
        /// The name to give the file in the package.
        var name: String
        /// Nil when the file can't be located.
        var url: URL?
        /// The fingerprint recorded when the file was filed; empty if none.
        var recordedSHA256: String
        var addedAt: Date
        /// A linked file lives outside the library.
        var isLinked: Bool
    }

    var title: String
    var record: RequestExportRecord
    var timeline: [TimelineEntry]
    var timelineSeal: TimelineSealSummary
    var files: [File]
    var createdAt: Date
    var appVersion: String
}

/// What `manifest.json` holds.
nonisolated struct EvidenceManifest: Codable, Sendable, Equatable {
    static let currentFormat = 1

    struct Entry: Codable, Sendable, Equatable {
        enum Status: String, Codable, Sendable {
            /// Matches the fingerprint recorded when it was filed.
            case verified
            /// Differs from the fingerprint recorded when it was filed.
            case changed
            /// No fingerprint was recorded at intake; this one was taken
            /// when the package was made.
            case unrecorded
            /// The file could not be found, so it is not in the package.
            case missing
        }

        var kind: EvidencePackageInput.File.Kind
        /// Path inside the package; empty for a missing file.
        var path: String
        var name: String
        var bytes: Int64
        /// The file's fingerprint as packaged; empty for a missing file.
        var sha256: String
        var sha256AtIntake: String
        var status: Status
        var addedAt: Date
        var linked: Bool
    }

    var format: Int
    var title: String
    var createdAt: Date
    var custodianVersion: String
    var timelineSeal: EvidencePackageInput.TimelineSealSummary
    var files: [Entry]
}

nonisolated struct EvidencePackageResult: Sendable, Equatable {
    var manifest: EvidenceManifest
    /// SHA-256 of the package's SHA256SUMS file.
    var fingerprint: String
    var isEncrypted: Bool

    func count(_ status: EvidenceManifest.Entry.Status) -> Int {
        manifest.files.reduce(0) { $0 + ($1.status == status ? 1 : 0) }
    }
}

nonisolated enum EvidencePackageError: Error, LocalizedError, Equatable {
    case couldNotWrite(String)
    case encryption(EncryptedArchiveError)

    var errorDescription: String? {
        switch self {
        case .couldNotWrite(let detail):
            "The evidence package could not be written: \(detail)"
        case .encryption(let error):
            error.errorDescription ?? "The evidence package could not be encrypted."
        }
    }
}

nonisolated enum EvidencePackage {
    static let documentsFolder = "Documents"
    static let mailFolder = "Mail"
    static let manifestName = "manifest.json"
    static let sumsName = "SHA256SUMS"
    /// The extension of an encrypted package.
    static let encryptedFileExtension = "custodianevidence"

    /// "Payroll records Evidence 2026-12-02.zip"
    static func suggestedFileName(
        title: String, encrypted: Bool, now: Date = .now, timeZone: TimeZone = .current
    ) -> String {
        let day = BackupService.dayStamp(now, timeZone: timeZone)
        return "\(folderName(for: title)) \(day).\(encrypted ? encryptedFileExtension : "zip")"
    }

    /// The package's top folder: the request's title, safe as a file name.
    static func folderName(for title: String) -> String {
        let cleaned = title
            .map { "/:\\\0".contains($0) || $0.isNewline ? "-" : String($0) }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty || cleaned.hasPrefix(".") ? "Request" : String(cleaned.prefix(80))
        return "\(base) Evidence"
    }

    // MARK: Write

    /// Builds the package and writes it to `destination` (replacing a file
    /// that is there), encrypted when a passphrase is given.
    static func write(
        _ input: EvidencePackageInput,
        to destination: URL,
        passphrase: String? = nil
    ) throws -> EvidencePackageResult {
        let fileManager = FileManager.default
        let workspace = fileManager.temporaryDirectory
            .appending(path: "CustodianEvidence-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? fileManager.removeItem(at: workspace) }
        let root = workspace.appending(path: folderName(for: input.title), directoryHint: .isDirectory)

        do {
            try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
            let entries = try copyFiles(input.files, into: root)
            let manifest = EvidenceManifest(
                format: EvidenceManifest.currentFormat, title: input.title, createdAt: input.createdAt,
                custodianVersion: input.appVersion, timelineSeal: input.timelineSeal, files: entries
            )

            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(input.record).write(to: root.appending(path: "request.json"))
            try encoder.encode(input.timeline).write(to: root.appending(path: "timeline.json"))
            try encoder.encode(manifest).write(to: root.appending(path: manifestName))

            let sums = try checksums(
                of: ["request.json", "timeline.json", manifestName] + entries.map(\.path).filter { !$0.isEmpty },
                in: root
            )
            try Data(sums.utf8).write(to: root.appending(path: sumsName))
            let fingerprint = FileHasher.sha256(of: Data(sums.utf8))
            try Data(readme(for: manifest, fingerprint: fingerprint).utf8).write(to: root.appending(path: "README.txt"))

            let accessing = destination.startAccessingSecurityScopedResource()
            defer { if accessing { destination.stopAccessingSecurityScopedResource() } }
            if let passphrase {
                let plainZip = workspace.appending(path: "package.zip")
                try BackupService.zip(directory: root, to: plainZip)
                try EncryptedArchive.encrypt(fileAt: plainZip, to: destination, passphrase: passphrase)
            } else {
                try BackupService.zip(directory: root, to: destination)
            }
            return EvidencePackageResult(manifest: manifest, fingerprint: fingerprint, isEncrypted: passphrase != nil)
        } catch let error as EncryptedArchiveError {
            throw EvidencePackageError.encryption(error)
        } catch let error as EvidencePackageError {
            throw error
        } catch {
            throw EvidencePackageError.couldNotWrite(error.localizedDescription)
        }
    }

    /// Opens an encrypted package: writes the zip inside it to `destination`.
    static func decrypt(packageAt source: URL, to destination: URL, passphrase: String) throws {
        let accessingSource = source.startAccessingSecurityScopedResource()
        let accessingDestination = destination.startAccessingSecurityScopedResource()
        defer {
            if accessingSource { source.stopAccessingSecurityScopedResource() }
            if accessingDestination { destination.stopAccessingSecurityScopedResource() }
        }
        do {
            try EncryptedArchive.decrypt(fileAt: source, to: destination, passphrase: passphrase)
        } catch let error as EncryptedArchiveError {
            throw EvidencePackageError.encryption(error)
        }
    }

    // MARK: Pieces

    /// Copies each file in under a name of its own and fingerprints the
    /// copy, so the manifest describes exactly what is in the package.
    private static func copyFiles(
        _ files: [EvidencePackageInput.File], into root: URL
    ) throws -> [EvidenceManifest.Entry] {
        let fileManager = FileManager.default
        var taken: Set<String> = []
        var entries: [EvidenceManifest.Entry] = []
        for file in files {
            var entry = EvidenceManifest.Entry(
                kind: file.kind, path: "", name: file.name, bytes: 0, sha256: "",
                sha256AtIntake: file.recordedSHA256.lowercased(), status: .missing,
                addedAt: file.addedAt, linked: file.isLinked
            )
            guard let source = file.url else {
                entries.append(entry)
                continue
            }
            let accessing = source.startAccessingSecurityScopedResource()
            defer { if accessing { source.stopAccessingSecurityScopedResource() } }
            guard fileManager.fileExists(atPath: source.path) else {
                entries.append(entry)
                continue
            }
            let folder = file.kind == .document ? documentsFolder : mailFolder
            let path = "\(folder)/\(uniqueName(file.name, kind: file.kind, taken: &taken))"
            let copy = root.appending(path: path)
            try fileManager.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fileManager.copyItem(at: source, to: copy)

            entry.path = path
            entry.sha256 = try FileHasher.sha256(ofFileAt: copy)
            entry.bytes = Int64((try? copy.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            if entry.sha256AtIntake.isEmpty {
                entry.status = .unrecorded
            } else {
                entry.status = entry.sha256 == entry.sha256AtIntake ? .verified : .changed
            }
            entries.append(entry)
        }
        return entries
    }

    /// A file name no other file in its folder has: "letter.pdf",
    /// "letter 2.pdf". Mail without an extension becomes ".eml".
    static func uniqueName(_ name: String, kind: EvidencePackageInput.File.Kind, taken: inout Set<String>) -> String {
        var safe = AttachmentStore.containedFileName(name).replacingOccurrences(of: ":", with: "-")
        if safe.isEmpty || safe.hasPrefix(".") { safe = kind == .document ? "Document" : "Message" }
        var base = (safe as NSString).deletingPathExtension
        var pathExtension = (safe as NSString).pathExtension
        if kind == .email, !["eml", "emlx", "msg"].contains(pathExtension.lowercased()) {
            base = safe
            pathExtension = "eml"
        }
        base = String(base.prefix(120))
        func candidate(_ number: Int) -> String {
            let stem = number == 1 ? base : "\(base) \(number)"
            return pathExtension.isEmpty ? stem : "\(stem).\(pathExtension)"
        }
        var number = 1
        while taken.contains("\(kind.rawValue)/\(candidate(number).lowercased())") {
            number += 1
        }
        taken.insert("\(kind.rawValue)/\(candidate(number).lowercased())")
        return candidate(number)
    }

    /// `shasum -a 256` lines: fingerprint, two spaces, path.
    private static func checksums(of paths: [String], in root: URL) throws -> String {
        try paths.map { path in
            "\(try FileHasher.sha256(ofFileAt: root.appending(path: path)))  \(path)\n"
        }.joined()
    }

    private static func numbers(_ list: [Int]) -> String {
        list.map(String.init).joined(separator: ", ")
    }

    static func readme(for manifest: EvidenceManifest, fingerprint: String) -> String {
        let formatter = ISO8601DateFormatter()
        func count(_ status: EvidenceManifest.Entry.Status) -> Int {
            manifest.files.reduce(0) { $0 + ($1.status == status ? 1 : 0) }
        }
        var lines = [
            "EVIDENCE PACKAGE",
            "",
            "Request:  \(manifest.title)",
            "Made:     \(formatter.string(from: manifest.createdAt)) by Custodian \(manifest.custodianVersion)",
            "",
            "WHAT IS IN IT",
            "",
            "request.json    The request as Custodian records it.",
            "timeline.json   Every timeline entry, oldest first, with its seal.",
            "manifest.json   Each file with its size and SHA-256 fingerprint.",
            "SHA256SUMS      The same fingerprints, for checking.",
            "Documents/      The documents, byte for byte as Custodian holds them.",
            "Mail/           The saved messages, byte for byte.",
            "",
            "THE FILES",
            "",
            "\(count(.verified)) match the fingerprint Custodian recorded when they were filed.",
        ]
        if count(.changed) > 0 {
            lines.append("\(count(.changed)) DIFFER from the fingerprint recorded when they were filed (status \"changed\" in manifest.json).")
        }
        if count(.unrecorded) > 0 {
            lines.append("\(count(.unrecorded)) had no fingerprint recorded when they were filed; theirs was taken when this package was made.")
        }
        if count(.missing) > 0 {
            lines.append("\(count(.missing)) could not be found and are NOT in the package (status \"missing\" in manifest.json).")
        }
        lines += ["", "THE TIMELINE", ""]
        let timeline = manifest.timelineSeal
        if timeline.sealedEntries == 0 {
            lines.append("The timeline has no sealed entries.")
        } else {
            lines += [
                "Custodian seals each timeline entry when it is written: a SHA-256 over",
                "the entry and the seal of the entry before it. \(timeline.sealedEntries) entries are sealed.",
                timeline.intact
                    ? "Every one matched its seal when this package was made."
                    : "Entries \(numbers(timeline.altered)) DID NOT MATCH their seals when this package was made.",
            ]
            if !timeline.removed.isEmpty {
                lines.append("Entries \(numbers(timeline.removed)) were removed after they were sealed.")
            }
            lines += [
                "",
                "The newest seal stands for the whole timeline as it was that day:",
                "",
                "    \(timeline.newestSeal)",
                "",
                "To work a seal out yourself, take these eleven values as UTF-8 text,",
                "put each one's length in front of it as an 8-byte big-endian number,",
                "and SHA-256 the lot: \(TimelineSeal.recipe); the request's uid from",
                "request.json, lowercase; number; previousSeal; earlierNumbers joined",
                "by commas; kind; title; detail; occurredAtMilliseconds;",
                "recordedAtMilliseconds; sealedAtMilliseconds.",
            ]
        }
        lines += [
            "",
            "HOW TO CHECK IT",
            "",
            "In Terminal, from inside this folder:",
            "",
            "    shasum -a 256 -c SHA256SUMS",
            "",
            "Every line should end in OK. That shows each file is the one listed.",
            "To show the list itself is the one that was made, compare",
            "",
            "    shasum -a 256 SHA256SUMS",
            "",
            "with the package fingerprint, which the person who made the package",
            "should give you separately:",
            "",
            "    \(fingerprint)",
            "",
        ]
        return lines.joined(separator: "\n")
    }
}
