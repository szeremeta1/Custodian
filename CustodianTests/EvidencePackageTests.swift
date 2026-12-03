//
//  EvidencePackageTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  An evidence package holds the files byte for byte, says truthfully
//  which match the fingerprint recorded at intake, and can be checked
//  with nothing but shasum. Every name and document is invented.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Evidence packages")
struct EvidencePackageTests {
    private let made = Date(timeIntervalSince1970: 1_796_250_000)

    private var record: RequestExportRecord {
        RequestExportRecord(
            uid: "6F1E0C0A-0000-4000-8000-000000000001", title: "Payroll records", status: "Awaiting Response",
            workspace: "", agency: "Township of Example", municipality: "", county: "", custodian: "",
            requestText: "All overtime records for 2025.", submittedAt: "2026-11-02", dueAt: "2026-11-12",
            completedAt: "", submissionMethod: "Email", confirmationNumber: "", assignedTo: "", tags: "",
            feesPaid: "0", feeCategory: "", expeditedRequested: "No", isCommercialUse: "No", recordsReceived: "",
            referenceURL: "", createdAt: "2026-11-02", appealVenue: "", appealFiled: "", appealOutcome: "",
            archivedAt: "", pagesReleasedInFull: "", pagesReleasedInPart: "", pagesWithheld: "", linkedRequests: ""
        )
    }

    private func input(files: [EvidencePackageInput.File]) -> EvidencePackageInput {
        EvidencePackageInput(
            title: "Payroll records", record: record,
            timeline: [.init(
                occurredAt: made, recordedAt: made, kind: "submitted", title: "Submitted", detail: "Sent by email",
                seal: .init(
                    number: 1, seal: sealed.seal, previousSeal: "", earlierNumbers: [],
                    occurredAtMilliseconds: TimelineSeal.milliseconds(made),
                    recordedAtMilliseconds: TimelineSeal.milliseconds(made),
                    sealedAtMilliseconds: TimelineSeal.milliseconds(made)
                )
            )],
            timelineSeal: .init(newestSeal: sealed.seal, sealedEntries: 1, intact: true, altered: [], removed: []),
            files: files, createdAt: made, appVersion: "9.9"
        )
    }

    /// The one timeline entry, sealed as Custodian would seal it.
    private var sealed: TimelineSealEntry {
        var entry = TimelineSealEntry(
            order: 1, seal: "", previousSeal: "", supersededOrders: [],
            kindRaw: "submitted", title: "Submitted", detail: "Sent by email",
            occurredAt: made, createdAt: made, sealedAt: made
        )
        entry.seal = TimelineSeal.seal(requestID: UUID(uuidString: record.uid) ?? UUID(), entry: entry)
        return entry
    }

    private func file(
        _ name: String, _ text: String, in folder: ScratchFolder,
        kind: EvidencePackageInput.File.Kind = .document, recorded: String? = nil
    ) throws -> EvidencePackageInput.File {
        let url = try folder.write("source/\(UUID().uuidString)/\(name)", text)
        return EvidencePackageInput.File(
            kind: kind, name: name, url: url,
            recordedSHA256: recorded ?? FileHasher.sha256(of: Data(text.utf8)),
            addedAt: made, isLinked: false
        )
    }

    /// path (below the package's top folder) → contents
    private func unpack(_ zip: URL) throws -> [String: Data] {
        let reader = try ZipReader(url: zip)
        var files: [String: Data] = [:]
        for entry in reader.entries where !entry.isDirectory {
            let parts = entry.path.split(separator: "/", maxSplits: 1).map(String.init)
            guard parts.count == 2, !entry.path.contains("__MACOSX") else { continue }
            #expect(parts[0] == "Payroll records Evidence")
            files[parts[1]] = try reader.contents(of: entry)
        }
        return files
    }

    @Test("The package holds every file byte for byte, with the request, the timeline and a manifest")
    func contents() throws {
        let folder = try ScratchFolder("Evidence")
        let destination = folder.url.appending(path: "package.zip")
        let result = try EvidencePackage.write(
            input(files: [
                try file("response.txt", "Responsive records attached.", in: folder),
                try file("denial.eml", "Subject: Denial\n\nDenied.", in: folder, kind: .email),
            ]),
            to: destination
        )
        #expect(!result.isEncrypted)
        #expect(result.count(.verified) == 2)

        let files = try unpack(destination)
        #expect(files["Documents/response.txt"] == Data("Responsive records attached.".utf8))
        #expect(files["Mail/denial.eml"] == Data("Subject: Denial\n\nDenied.".utf8))
        #expect(files["README.txt"] != nil)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let manifest = try decoder.decode(EvidenceManifest.self, from: try #require(files["manifest.json"]))
        #expect(manifest == result.manifest)
        #expect(manifest.files.map(\.path) == ["Documents/response.txt", "Mail/denial.eml"])
        #expect(manifest.files[0].sha256 == FileHasher.sha256(of: Data("Responsive records attached.".utf8)))
        #expect(manifest.files[0].bytes == 28)

        let request = try decoder.decode(RequestExportRecord.self, from: try #require(files["request.json"]))
        #expect(request.agency == "Township of Example")
        let timeline = try decoder.decode(
            [EvidencePackageInput.TimelineEntry].self, from: try #require(files["timeline.json"])
        )
        #expect(timeline.map(\.title) == ["Submitted"])
    }

    @Test("A seal can be worked out again from the package alone, following the README")
    func sealFromPackageAlone() throws {
        let folder = try ScratchFolder("Evidence")
        let destination = folder.url.appending(path: "package.zip")
        _ = try EvidencePackage.write(input(files: []), to: destination)
        let files = try unpack(destination)

        func json(_ name: String) throws -> Any {
            try JSONSerialization.jsonObject(with: files[name] ?? Data())
        }
        let request = try #require(try json("request.json") as? [String: Any])
        let timeline = try #require(try json("timeline.json") as? [[String: Any]])
        let entry = try #require(timeline.first)
        let seal = try #require(entry["seal"] as? [String: Any])
        let earlier = (seal["earlierNumbers"] as? [Int] ?? []).map(String.init).joined(separator: ",")
        let fields: [String] = [
            "custodian-timeline-seal-v1",
            (request["uid"] as? String ?? "").lowercased(),
            String(seal["number"] as? Int ?? 0),
            seal["previousSeal"] as? String ?? "",
            earlier,
            entry["kind"] as? String ?? "",
            entry["title"] as? String ?? "",
            entry["detail"] as? String ?? "",
            String(seal["occurredAtMilliseconds"] as? Int ?? 0),
            String(seal["recordedAtMilliseconds"] as? Int ?? 0),
            String(seal["sealedAtMilliseconds"] as? Int ?? 0),
        ]
        var bytes = Data()
        for field in fields {
            withUnsafeBytes(of: UInt64(field.utf8.count).bigEndian) { bytes.append(contentsOf: $0) }
            bytes.append(Data(field.utf8))
        }
        #expect(FileHasher.sha256(of: bytes) == seal["seal"] as? String)

        let manifest = try #require(try json("manifest.json") as? [String: Any])
        let summary = try #require(manifest["timelineSeal"] as? [String: Any])
        #expect(summary["newestSeal"] as? String == seal["seal"] as? String)
        let readme = String(decoding: try #require(files["README.txt"]), as: UTF8.self)
        #expect(readme.contains(seal["seal"] as? String ?? "missing"))
        #expect(readme.contains("Every one matched its seal"))
    }

    @Test("SHA256SUMS lists every file with its real fingerprint, and the package fingerprint is that list's")
    func checksums() throws {
        let folder = try ScratchFolder("Evidence")
        let destination = folder.url.appending(path: "package.zip")
        let result = try EvidencePackage.write(
            input(files: [try file("response.txt", "Responsive records attached.", in: folder)]), to: destination
        )
        let files = try unpack(destination)
        let sums = try #require(files["SHA256SUMS"])
        #expect(result.fingerprint == FileHasher.sha256(of: sums))

        let lines = String(decoding: sums, as: UTF8.self).split(separator: "\n").map(String.init)
        #expect(lines.count == 4)
        for line in lines {
            let parts = line.components(separatedBy: "  ")
            #expect(parts.count == 2)
            let data = try #require(files[parts[1]], "listed but not in the package: \(parts[1])")
            #expect(parts[0] == FileHasher.sha256(of: data))
        }
        // Everything in the package is either listed or is the list / the note about it.
        let listed = Set(lines.map { $0.components(separatedBy: "  ")[1] })
        #expect(Set(files.keys).subtracting(listed) == ["SHA256SUMS", "README.txt"])
    }

    @Test("A file changed since it was filed, one never fingerprinted and a missing one are each said to be so")
    func statuses() throws {
        let folder = try ScratchFolder("Evidence")
        let destination = folder.url.appending(path: "package.zip")
        var gone = try file("gone.pdf", "x", in: folder)
        gone.url = folder.url.appending(path: "nowhere/gone.pdf")
        var unlocated = try file("unlocated.pdf", "x", in: folder)
        unlocated.url = nil
        let result = try EvidencePackage.write(
            input(files: [
                try file("edited.txt", "Edited after filing.", in: folder, recorded: String(repeating: "ab", count: 32)),
                try file("old.txt", "Filed before fingerprints.", in: folder, recorded: ""),
                gone,
                unlocated,
            ]),
            to: destination
        )
        #expect(result.manifest.files.map(\.status) == [.changed, .unrecorded, .missing, .missing])
        #expect(result.manifest.files[2].path.isEmpty)
        #expect(result.manifest.files[2].sha256.isEmpty)

        let files = try unpack(destination)
        #expect(files["Documents/edited.txt"] != nil)
        #expect(files["Documents/gone.pdf"] == nil)
        let readme = String(decoding: try #require(files["README.txt"]), as: UTF8.self)
        #expect(readme.contains("1 DIFFER"))
        #expect(readme.contains("2 could not be found"))
        #expect(readme.contains(result.fingerprint))
    }

    @Test("Two files with the same name both go in, and a name can't climb out of the package")
    func names() throws {
        var taken: Set<String> = []
        #expect(EvidencePackage.uniqueName("letter.pdf", kind: .document, taken: &taken) == "letter.pdf")
        #expect(EvidencePackage.uniqueName("Letter.PDF", kind: .document, taken: &taken) == "Letter 2.PDF")
        #expect(EvidencePackage.uniqueName("letter.pdf", kind: .email, taken: &taken) == "letter.pdf.eml")
        #expect(EvidencePackage.uniqueName("../../escape.txt", kind: .document, taken: &taken) == "escape.txt")
        #expect(EvidencePackage.uniqueName("Re: your request", kind: .email, taken: &taken) == "Re- your request.eml")
        #expect(EvidencePackage.folderName(for: "Overtime 1/2: police") == "Overtime 1-2- police Evidence")
        #expect(EvidencePackage.folderName(for: "  ") == "Request Evidence")
        #expect(EvidencePackage.folderName(for: "..") == "Request Evidence")

        let folder = try ScratchFolder("Evidence")
        let destination = folder.url.appending(path: "package.zip")
        _ = try EvidencePackage.write(
            input(files: [
                try file("letter.pdf", "first", in: folder),
                try file("letter.pdf", "second", in: folder),
            ]),
            to: destination
        )
        let files = try unpack(destination)
        #expect(files["Documents/letter.pdf"] == Data("first".utf8))
        #expect(files["Documents/letter 2.pdf"] == Data("second".utf8))
    }

    @Test("With a passphrase the package shows nothing, and opens to the same zip")
    func encrypted() throws {
        let folder = try ScratchFolder("Evidence")
        let destination = folder.url.appending(path: "package.custodianevidence")
        let result = try EvidencePackage.write(
            input(files: [try file("response.txt", "Responsive records attached.", in: folder)]),
            to: destination, passphrase: "correct horse battery"
        )
        #expect(result.isEncrypted)
        #expect(EncryptedArchive.isEncrypted(destination))
        let sealed = try Data(contentsOf: destination)
        #expect(sealed.range(of: Data("Responsive records".utf8)) == nil)
        #expect(sealed.range(of: Data("response.txt".utf8)) == nil)

        let opened = folder.url.appending(path: "opened.zip")
        #expect(throws: EvidencePackageError.encryption(.wrongPassphraseOrDamaged)) {
            try EvidencePackage.decrypt(packageAt: destination, to: opened, passphrase: "wrong")
        }
        #expect(!FileManager.default.fileExists(atPath: opened.path))
        try EvidencePackage.decrypt(packageAt: destination, to: opened, passphrase: "correct horse battery")
        #expect(try unpack(opened)["Documents/response.txt"] == Data("Responsive records attached.".utf8))
    }

    @Test("The library's files are left exactly as they were")
    func sourcesUntouched() throws {
        let folder = try ScratchFolder("Evidence")
        let source = try file("response.txt", "Responsive records attached.", in: folder)
        let url = try #require(source.url)
        let before = try Data(contentsOf: url)
        _ = try EvidencePackage.write(input(files: [source]), to: folder.url.appending(path: "package.zip"))
        #expect(try Data(contentsOf: url) == before)
    }

    @Test("The file is named for the request and the day")
    func fileName() throws {
        let newJersey = try #require(TimeZone(identifier: "America/New_York"))
        let evening = try #require(Calendar(identifier: .gregorian).date(from: DateComponents(
            timeZone: .gmt, year: 2026, month: 12, day: 3, hour: 2
        )))
        #expect(EvidencePackage.suggestedFileName(title: "Payroll records", encrypted: false, now: evening, timeZone: newJersey)
            == "Payroll records Evidence 2026-12-02.zip")
        #expect(EvidencePackage.suggestedFileName(title: "Payroll records", encrypted: true, now: evening, timeZone: newJersey)
            == "Payroll records Evidence 2026-12-02.custodianevidence")
    }
}
