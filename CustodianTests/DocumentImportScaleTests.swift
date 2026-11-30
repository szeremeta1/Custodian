//
//  DocumentImportScaleTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Imports at size: a ~500-file nested folder of mixed documents (always
//  run), and a 5,000-file run that reports time and peak memory (run with
//  CUSTODIAN_PERF=1; from xcodebuild, TEST_RUNNER_CUSTODIAN_PERF=1). The
//  library and every file are generated; nothing here is real.
//

import Darwin
import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Document import at scale")
@MainActor
struct DocumentImportScaleTests {
    /// Builds `count` files across nested folders for `requests`: a third
    /// named by confirmation number, a third under a folder named for the
    /// request, a sixth emails, the rest unmatched noise, plus one zip.
    private static func makeLibrary(files count: Int, requests: [RecordsRequest], in folder: ScratchFolder) throws {
        let pdf = Data("%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF\n".utf8)
        for index in 0..<count {
            let request = requests[index % requests.count]
            let year = 2020 + index % 6
            switch index % 6 {
            case 0, 1:
                try folder.write("\(year)/Responses/\(request.confirmationNumber) letter \(index).txt",
                                 "Response \(index) to your request.")
            case 2, 3:
                try folder.write("\(year)/\(request.title)/page \(index).pdf", pdf + Data("\(index)".utf8))
            case 4:
                try folder.write("\(year)/Mail/message \(index).eml", testEmail(
                    subject: "Records request \(request.confirmationNumber)", messageID: "m\(index)@example.gov"
                ))
            default:
                try folder.write("\(year)/Misc/IMG_\(index).jpg", Data("not really a photo \(index)".utf8))
            }
        }
        let zipped = (0..<20).map { ("Batch/\(requests[0].confirmationNumber) part \($0).txt", Data("Part \($0)".utf8)) }
        try folder.write("Archive.zip", TestZip.make(zipped))
    }

    private static func makeRequests(_ count: Int, in environment: AppEnvironment) -> [RecordsRequest] {
        let context = environment.modelContainer.mainContext
        let requests = (0..<count).map { index in
            let request = environment.workflow.createRequest(title: "Example Request \(index)", in: nil, agency: nil, context: context)
            request.confirmationNumber = "W\(100_000 + index)"
            return request
        }
        try? context.save()
        return requests
    }

    @Test("A ~500-file nested folder is matched, filed and reverted cleanly")
    func fiveHundredFiles() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let requests = Self.makeRequests(25, in: environment)
        let folder = try ScratchFolder("Records")
        try Self.makeLibrary(files: 480, requests: requests, in: folder)

        let progress = DocumentImportProgress()
        let plan = try #require(await environment.importEngine.planDocuments(
            [folder.url], options: DocumentImportOptions(readScans: false), progress: progress, context: context
        ))
        #expect(plan.items.count == 500)
        let counts = plan.counts(decisions: .init())
        #expect(counts.filed + counts.needsReview == 420)
        #expect(counts.inbox == 80)  // the photos
        let batch = await environment.importEngine.importDocuments(
            plan: plan, decisions: .init(), options: .init(readScans: false), progress: progress, context: context
        )
        #expect(batch.failures == 0)
        #expect(batch.documentsAdded + batch.emailsAdded == 500)
        #expect(requests.allSatisfy { !$0.attachmentList.isEmpty })

        await environment.importEngine.revert(batch, context: context)
        #expect(try context.fetchCount(FetchDescriptor<Custodian.Attachment>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<EmailMessage>()) == 0)
    }

    @Test("5,000 files: time and peak memory", .enabled(if: ProcessInfo.processInfo.environment["CUSTODIAN_PERF"] == "1"))
    func fiveThousandFiles() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let requests = Self.makeRequests(200, in: environment)
        let folder = try ScratchFolder("Records")
        try Self.makeLibrary(files: 4_980, requests: requests, in: folder)
        let baseline = Self.peakResidentBytes()

        let clock = ContinuousClock()
        let progress = DocumentImportProgress()
        let scanStart = clock.now
        let plan = try #require(await environment.importEngine.planDocuments(
            [folder.url], options: DocumentImportOptions(readScans: false), progress: progress, context: context
        ))
        let scanTime = clock.now - scanStart
        let fileStart = clock.now
        let batch = await environment.importEngine.importDocuments(
            plan: plan, decisions: .init(), options: .init(readScans: false), progress: progress, context: context
        )
        let fileTime = clock.now - fileStart
        let peak = Self.peakResidentBytes()

        #expect(plan.items.count == 5_000)
        #expect(batch.failures == 0)
        let report = """
        PERF 5000 files: scan \(scanTime.formatted(.units(allowed: [.seconds, .milliseconds]))), \
        file \(fileTime.formatted(.units(allowed: [.seconds, .milliseconds]))), \
        peak memory \(ByteCountFormatter.string(fromByteCount: Int64(peak), countStyle: .memory)) \
        (\(ByteCountFormatter.string(fromByteCount: Int64(peak - min(peak, baseline)), countStyle: .memory)) above start)
        """
        print(report)
        // Generous ceilings: they catch a regression to loading every file
        // into memory, not a slow machine.
        #expect(peak - min(peak, baseline) < 1_500_000_000)
    }

    private static func peakResidentBytes() -> UInt64 {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return UInt64(usage.ru_maxrss)  // bytes on macOS
    }
}

@Suite("File → Import has no size limit")
@MainActor
struct ImportSizeLimitTests {
    /// Assistants are held to 200 MB a file; the user's own File → Import
    /// is not. A 250 MB file (sparse on disk, so the test is quick) goes
    /// through the same plan and import the window uses and is filed.
    @Test("A 250 MB file imports through File → Import")
    func largeFileImports() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: "Body camera footage", in: nil, agency: nil, context: context)
        request.confirmationNumber = "W200001"
        try context.save()

        let folder = try ScratchFolder("Large")
        let file = try folder.write("W200001 footage.mov", Data())
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: 250_000_000)
        try handle.close()
        #expect(250_000_000 > Int64(CustodianAssistantToolbox.maximumFileBytes))

        let progress = DocumentImportProgress()
        let plan = try #require(await environment.importEngine.planDocuments(
            [file], options: DocumentImportOptions(readScans: false), progress: progress, context: context
        ))
        #expect(plan.items.count == 1)
        let batch = await environment.importEngine.importDocuments(
            plan: plan, decisions: .init(), options: .init(readScans: false), progress: progress, context: context
        )
        #expect(batch.failures == 0)
        let attachment = try #require(request.attachmentList.first)
        #expect(attachment.byteCount == 250_000_000)
    }
}
