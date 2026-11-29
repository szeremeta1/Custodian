//
//  SecurityScopedAccessTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Showing a linked file must not open sandbox access again every time,
//  and removing it must close what was opened.
//

import Foundation
import Synchronization
import SwiftData
import Testing
@testable import Custodian

/// Counts starts and stops instead of touching the sandbox.
private final class AccessCounter: Sendable {
    let starts = Mutex(0)
    let stops = Mutex(0)

    func makeAccess(granted: Bool = true) -> SecurityScopedAccess {
        SecurityScopedAccess(
            start: { _ in self.starts.withLock { $0 += 1 }; return granted },
            stop: { _ in self.stops.withLock { $0 += 1 } }
        )
    }
}

@Suite("Linked files: sandbox access")
@MainActor
struct SecurityScopedAccessTests {
    @Test("Opening the same file many times starts access once")
    func beginIsOncePerFile() {
        let counter = AccessCounter()
        let access = counter.makeAccess()
        let url = URL(filePath: "/tmp/custodian-scope/report.pdf")
        for _ in 0..<5 { access.begin(url) }
        access.begin(URL(filePath: "/tmp/custodian-scope/./report.pdf"))
        #expect(counter.starts.withLock { $0 } == 1)
        #expect(access.openCount == 1)

        access.end(url)
        access.end(url)
        #expect(counter.stops.withLock { $0 } == 1)
        #expect(access.openCount == 0)
    }

    @Test("A refused start is not recorded, so it is never stopped")
    func refusedStartIsNotKept() {
        let counter = AccessCounter()
        let access = counter.makeAccess(granted: false)
        let url = URL(filePath: "/tmp/custodian-scope/denied.pdf")
        access.begin(url)
        access.end(url)
        #expect(access.openCount == 0)
        #expect(counter.stops.withLock { $0 } == 0)
    }

    @Test("Showing a linked attachment repeatedly opens access once; removing it closes it")
    func linkedAttachmentLifecycle() async throws {
        let counter = AccessCounter()
        let defaults = UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)")!
        let settings = AppSettings(store: defaults)
        settings.notificationsEnabled = false
        settings.attachmentStorageMode = .referenced
        let base = FileManager.default.temporaryDirectory
            .appending(path: "CustodianScope-\(UUID().uuidString)", directoryHint: .isDirectory)
        let environment = AppEnvironment(
            settings: settings,
            modelContainer: PersistenceController.makeInMemoryContainer(),
            attachmentStore: AttachmentStore(baseURL: base, scopedAccess: counter.makeAccess()),
            defaults: defaults
        )
        let context = environment.modelContainer.mainContext

        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let file = base.appending(path: "linked.txt")
        try Data("linked".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: base) }

        let request = environment.workflow.createRequest(title: "Linked", in: nil, agency: nil, context: context)
        await environment.workflow.attachFiles([file], to: request, context: context)
        let attachment = try #require(request.attachmentList.first)
        #expect(attachment.storageMode == .referenced)
        let startsAfterImport = counter.starts.withLock { $0 }

        for _ in 0..<4 {
            #expect(environment.ocr.fileURL(for: attachment) != nil)
        }
        #expect(counter.starts.withLock { $0 } - startsAfterImport <= 1)
        #expect(environment.attachmentStore.scopedAccess.openCount == 1)

        await environment.workflow.removeAttachment(attachment, context: context)
        #expect(environment.attachmentStore.scopedAccess.openCount == 0)
        #expect(counter.stops.withLock { $0 } == 1)
    }

    @Test("Deleting a request closes access to its linked files")
    func deletingRequestReleases() async throws {
        let counter = AccessCounter()
        let defaults = UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)")!
        let settings = AppSettings(store: defaults)
        settings.notificationsEnabled = false
        settings.attachmentStorageMode = .referenced
        let base = FileManager.default.temporaryDirectory
            .appending(path: "CustodianScope-\(UUID().uuidString)", directoryHint: .isDirectory)
        let environment = AppEnvironment(
            settings: settings,
            modelContainer: PersistenceController.makeInMemoryContainer(),
            attachmentStore: AttachmentStore(baseURL: base, scopedAccess: counter.makeAccess()),
            defaults: defaults
        )
        let context = environment.modelContainer.mainContext

        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let file = base.appending(path: "linked.txt")
        try Data("linked".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: base) }

        let request = environment.workflow.createRequest(title: "Linked", in: nil, agency: nil, context: context)
        await environment.workflow.attachFiles([file], to: request, context: context)
        let attachment = try #require(request.attachmentList.first)
        _ = environment.ocr.fileURL(for: attachment)
        #expect(environment.attachmentStore.scopedAccess.openCount == 1)

        await environment.workflow.delete(request, context: context)
        #expect(environment.attachmentStore.scopedAccess.openCount == 0)
    }
}
