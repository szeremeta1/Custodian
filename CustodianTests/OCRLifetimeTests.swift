//
//  OCRLifetimeTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A recognition pass that is still running when the library it belongs
//  to is let go must finish quietly. Saving into a context whose
//  container has gone is a crash, which took the whole test run with it.
//

import Foundation
import SwiftData
import UniformTypeIdentifiers
import Testing
@testable import Custodian

@Suite("Text recognition and the library's lifetime")
@MainActor
struct OCRLifetimeTests {
    /// Recognition that takes long enough for the library to go first.
    private struct SlowProvider: OCRProviding {
        func extractText(from url: URL, category: AttachmentCategory) async throws -> String {
            try await Task.sleep(for: .milliseconds(150))
            return "recognized"
        }
    }

    @Test("A pass still running when its library is let go finishes without crashing")
    func passOutlivesLibrary() async throws {
        let store = AttachmentStore.makeEphemeral()
        let coordinator = OCRCoordinator(provider: SlowProvider(), store: store)
        do {
            let container = PersistenceController.makeInMemoryContainer()
            let stored = try await store.store(data: Data("Responsive records attached.".utf8), fileName: "letter.txt", contentType: .plainText)
            let attachment = Custodian.Attachment(fileName: stored.fileName)
            attachment.relativePath = stored.relativePath
            attachment.contentTypeIdentifier = stored.contentTypeIdentifier
            container.mainContext.insert(attachment)
            try container.mainContext.save()
            coordinator.enqueue(attachment)
            #expect(coordinator.pendingCount == 1)
        }
        // Nothing here holds the container any more; the pass is mid-flight.
        for _ in 0..<200 where coordinator.pendingCount > 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(coordinator.pendingCount == 0)
    }
}
