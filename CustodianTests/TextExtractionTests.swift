//
//  TextExtractionTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Plain-text attachments are indexed whatever encoding they were saved in.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Text extraction")
struct TextExtractionTests {
    @Test("A Windows-encoded text file is read, not marked failed")
    func legacyEncodedTextIsRead() async throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "TextExtraction-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: url) }
        // "Café permit – fees" as an agency's Windows export would save it:
        // é and the en dash are single bytes that are invalid UTF-8.
        let text = "Café permit – fees"
        try #require(text.data(using: .windowsCP1252)).write(to: url)

        let extracted = try await VisionOCRProvider().extractText(from: url, category: .text)
        #expect(extracted == text)
    }

    @Test("UTF-8 text is read unchanged")
    func utf8TextIsRead() async throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "TextExtraction-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: url) }
        let text = "Ocean County – Résumé of fees ✓"
        try Data(text.utf8).write(to: url)

        let extracted = try await VisionOCRProvider().extractText(from: url, category: .text)
        #expect(extracted == text)
    }
}
