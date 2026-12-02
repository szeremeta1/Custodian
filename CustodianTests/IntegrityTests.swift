//
//  IntegrityTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Every file gets a fingerprint when it is filed, and verifying notices
//  a file that was changed or removed afterwards, without touching it.
//  Names and contents are made up.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("File integrity")
@MainActor
struct IntegrityTests {
    private func attach(
        _ name: String, _ text: String, in environment: AppEnvironment, folder: ScratchFolder
    ) async throws -> (request: RecordsRequest, attachment: Custodian.Attachment) {
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: "Payroll records", in: nil, agency: nil, context: context)
        let file = try folder.write(name, Data(text.utf8))
        await environment.workflow.attachFiles([file], to: request, context: context)
        let attachment = try #require(request.attachments?.first)
        return (request, attachment)
    }

    @Test("A file dragged onto a request is fingerprinted as it arrives")
    func fingerprintAtIntake() async throws {
        let environment = makeImportEnvironment()
        let folder = try ScratchFolder()
        let (_, attachment) = try await attach("response.txt", "Responsive records attached.", in: environment, folder: folder)
        #expect(attachment.sha256 == FileHasher.sha256(of: Data("Responsive records attached.".utf8)))
    }

    @Test("A linked file is fingerprinted too")
    func linkedFingerprint() async throws {
        let environment = makeImportEnvironment()
        environment.settings.attachmentStorageMode = .referenced
        let folder = try ScratchFolder()
        let (_, attachment) = try await attach("linked.txt", "Linked letter.", in: environment, folder: folder)
        #expect(attachment.storageMode == .referenced)
        #expect(attachment.sha256 == FileHasher.sha256(of: Data("Linked letter.".utf8)))
    }

    @Test("An untouched library verifies clean")
    func untouched() async throws {
        let environment = makeImportEnvironment()
        let folder = try ScratchFolder()
        _ = try await attach("response.txt", "Responsive records attached.", in: environment, folder: folder)
        let report = await environment.integrity.verify(context: environment.modelContainer.mainContext)
        #expect(report.findings.count == 1)
        #expect(report.count(.verified) == 1)
        #expect(report.isClean)
    }

    @Test("A file changed after it was filed is reported as changed, and left exactly as found")
    func changedFile() async throws {
        let environment = makeImportEnvironment()
        let folder = try ScratchFolder()
        let (_, attachment) = try await attach("response.txt", "Responsive records attached.", in: environment, folder: folder)
        let recorded = attachment.sha256
        let stored = environment.attachmentStore.url(forRelativePath: attachment.relativePath)
        try Data("Responsive records attached. (edited)".utf8).write(to: stored)

        let report = await environment.integrity.verify(context: environment.modelContainer.mainContext)
        let finding = try #require(report.problems.first)
        #expect(finding.status == .changed)
        #expect(finding.recordedSHA256 == recorded)
        #expect(finding.currentSHA256 == FileHasher.sha256(of: Data("Responsive records attached. (edited)".utf8)))
        #expect(!report.isClean)
        // Reported, not repaired: the record and the file are as they were.
        #expect(attachment.sha256 == recorded)
        #expect(try Data(contentsOf: stored) == Data("Responsive records attached. (edited)".utf8))
    }

    @Test("A file that has gone is reported as missing, and its record is kept")
    func missingFile() async throws {
        let environment = makeImportEnvironment()
        let folder = try ScratchFolder()
        let (request, attachment) = try await attach("response.txt", "Responsive records attached.", in: environment, folder: folder)
        try FileManager.default.removeItem(at: environment.attachmentStore.url(forRelativePath: attachment.relativePath))

        let report = await environment.integrity.verify(context: environment.modelContainer.mainContext)
        #expect(report.problems.map(\.status) == [.missing])
        #expect(request.attachments?.count == 1)
    }

    @Test("A file filed before fingerprints were kept gets one on the first check, and is compared from then on")
    func olderFileIsRecorded() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let folder = try ScratchFolder()
        let (_, attachment) = try await attach("old.txt", "Older letter.", in: environment, folder: folder)
        attachment.sha256 = ""
        try context.save()

        let first = await environment.integrity.verify(context: context)
        #expect(first.count(.recorded) == 1)
        #expect(first.isClean)
        #expect(attachment.sha256 == FileHasher.sha256(of: Data("Older letter.".utf8)))

        let second = await environment.integrity.verify(context: context)
        #expect(second.count(.verified) == 1)
    }

    @Test("A check that may not write reports a file with no fingerprint and leaves it without one")
    func readOnlyCheck() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let folder = try ScratchFolder()
        let (_, attachment) = try await attach("old.txt", "Older letter.", in: environment, folder: folder)
        attachment.sha256 = ""
        try context.save()

        let report = await environment.integrity.verify(context: context, recordMissing: false)
        #expect(report.count(.recorded) == 1)
        #expect(attachment.sha256.isEmpty)
    }

    @Test("Assistants can verify a request's files, even read-only, without changing anything")
    func assistantTool() async throws {
        let fixture = AssistantFixture(mode: .readOnly)
        await fixture.environment.workflow.attachData(
            Data("Responsive records attached.".utf8), fileName: "response.txt", to: fixture.overdue, context: fixture.context
        )
        let attachment = try #require(fixture.overdue.attachments?.first)
        let recorded = attachment.sha256
        #expect(!recorded.isEmpty)

        let clean = await fixture.call("verify_integrity", ["request": .string(fixture.overdue.uid.uuidString)])
        #expect(clean.isError == false)
        #expect(clean["verified"] == .int(1))
        #expect(clean["changed"] == .int(0))

        let stored = fixture.environment.attachmentStore.url(forRelativePath: attachment.relativePath)
        try Data("Responsive records attached. (edited)".utf8).write(to: stored)
        let changed = await fixture.call("verify_integrity", ["request": .string(fixture.overdue.uid.uuidString)])
        #expect(changed["changed"] == .int(1))
        #expect(changed["problems"]?.arrayValue?.first?["sha256_when_filed"]?.stringValue == recorded)
        #expect(attachment.sha256 == recorded)
    }

    @Test("Exporting an evidence package writes the request's files and notes the package's fingerprint on the timeline")
    func evidenceExport() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let folder = try ScratchFolder()
        let (request, attachment) = try await attach("response.txt", "Responsive records attached.", in: environment, folder: folder)
        let stored = environment.attachmentStore.url(forRelativePath: attachment.relativePath)
        let before = try Data(contentsOf: stored)
        let eventsBefore = request.eventList.count

        let destination = folder.url.appending(path: "package.zip")
        let result = try await environment.evidence.export(request, to: destination, passphrase: nil, context: context)
        #expect(result.count(.verified) == 1)
        #expect(result.manifest.title == "Payroll records")

        let reader = try ZipReader(url: destination)
        let entry = try #require(reader.entries.first { $0.path.hasSuffix("Documents/response.txt") })
        #expect(try reader.contents(of: entry) == before)

        #expect(request.eventList.count == eventsBefore + 1)
        let event = try #require(request.eventList.first { $0.title == "Evidence Package Exported" })
        #expect(event.detail.contains(result.fingerprint))
        #expect(try Data(contentsOf: stored) == before)
        #expect(attachment.sha256 == FileHasher.sha256(of: before))
    }

    @Test("Checking one request leaves the others out")
    func oneRequest() async throws {
        let environment = makeImportEnvironment()
        let folder = try ScratchFolder()
        let (request, _) = try await attach("a.txt", "First.", in: environment, folder: folder)
        _ = try await attach("b.txt", "Second.", in: environment, folder: folder)
        let context = environment.modelContainer.mainContext
        #expect(await environment.integrity.verify(context: context).findings.count == 2)
        #expect(await environment.integrity.verify(request: request, context: context).findings.count == 1)
    }

    @Test("The comparison is by content: same bytes verify, one changed byte does not, a missing file is missing")
    func checker() throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let attachment = Attachment(fileName: "x.txt")
        context.insert(attachment)
        let folder = try ScratchFolder()
        let file = try folder.write("x.txt", Data("abc".utf8))
        let digest = FileHasher.sha256(of: Data("abc".utf8))

        func status(recorded: String, url: URL?) -> IntegrityFinding.Status? {
            IntegrityChecker.check([IntegrityItem(
                id: attachment.persistentModelID, kind: .document, name: "x.txt", requestTitle: "",
                recordedSHA256: recorded, url: url, isLinked: false
            )]).first?.status
        }
        #expect(status(recorded: digest, url: file) == .verified)
        #expect(status(recorded: digest.uppercased(), url: file) == .verified)
        #expect(status(recorded: String(repeating: "0", count: 64), url: file) == .changed)
        #expect(status(recorded: "", url: file) == .recorded)
        #expect(status(recorded: digest, url: nil) == .missing)
        #expect(status(recorded: digest, url: folder.url.appending(path: "gone.txt")) == .missing)
    }
}
