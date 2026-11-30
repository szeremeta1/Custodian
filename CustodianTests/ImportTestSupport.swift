//
//  ImportTestSupport.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Builders for import tests: an isolated environment, zip archives and
//  Excel workbooks made in memory, and scratch folders on disk. Every name
//  and number here is made up.
//

import Compression
import Foundation
import SwiftData
@testable import Custodian

@MainActor
func makeImportEnvironment() -> AppEnvironment {
    let store = UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)")!
    let settings = AppSettings(store: store)
    settings.notificationsEnabled = false
    return AppEnvironment(
        settings: settings,
        modelContainer: PersistenceController.makeInMemoryContainer(),
        attachmentStore: .makeEphemeral(),
        defaults: store
    )
}

enum TestZip {
    /// A zip archive of `entries`, deflated or stored. CRCs are left at
    /// zero: ZipReader doesn't check them (the bytes come from the user's
    /// own disk, and inflate fails loudly on corrupt data).
    static func make(_ entries: [(path: String, data: Data)], deflate: Bool = true) -> Data {
        var archive = Data()
        var directory = Data()
        for entry in entries {
            let name = Data(entry.path.utf8)
            let payload = deflate ? compress(entry.data) : entry.data
            let offset = UInt32(archive.count)
            var local = Data()
            local.append(le32: 0x0403_4B50)
            local.append(le16: 20); local.append(le16: 0x0800)
            local.append(le16: deflate ? 8 : 0)
            local.append(le16: 0); local.append(le16: 0x5A21)  // time, date (2025-01-01)
            local.append(le32: 0)
            local.append(le32: UInt32(payload.count)); local.append(le32: UInt32(entry.data.count))
            local.append(le16: UInt16(name.count)); local.append(le16: 0)
            local.append(name)
            archive.append(local)
            archive.append(payload)

            directory.append(le32: 0x0201_4B50)
            directory.append(le16: 20); directory.append(le16: 20); directory.append(le16: 0x0800)
            directory.append(le16: deflate ? 8 : 0)
            directory.append(le16: 0); directory.append(le16: 0x5A21)
            directory.append(le32: 0)
            directory.append(le32: UInt32(payload.count)); directory.append(le32: UInt32(entry.data.count))
            directory.append(le16: UInt16(name.count)); directory.append(le16: 0); directory.append(le16: 0)
            directory.append(le16: 0); directory.append(le16: 0); directory.append(le32: 0)
            directory.append(le32: offset)
            directory.append(name)
        }
        let directoryOffset = UInt32(archive.count)
        archive.append(directory)
        archive.append(le32: 0x0605_4B50)
        archive.append(le16: 0); archive.append(le16: 0)
        archive.append(le16: UInt16(entries.count)); archive.append(le16: UInt16(entries.count))
        archive.append(le32: UInt32(directory.count)); archive.append(le32: directoryOffset)
        archive.append(le16: 0)
        return archive
    }

    private static func compress(_ data: Data) -> Data {
        guard !data.isEmpty else { return data }
        let capacity = data.count + 1024
        var output = Data(count: capacity)
        let written = output.withUnsafeMutableBytes { out in
            data.withUnsafeBytes { input in
                compression_encode_buffer(
                    out.bindMemory(to: UInt8.self).baseAddress!, capacity,
                    input.bindMemory(to: UInt8.self).baseAddress!, data.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        return output.prefix(written)
    }
}

enum TestWorkbook {
    /// A one-sheet .xlsx. Cells are strings (shared), numbers, or dates
    /// (a number styled with a date format).
    enum Cell {
        case text(String)
        case number(Double)
        case date(Double)
    }

    static func make(_ rows: [[Cell]], date1904: Bool = false) -> Data {
        var strings: [String] = []
        func reference(_ row: Int, _ column: Int) -> String {
            var name = ""
            var index = column + 1
            while index > 0 {
                let remainder = (index - 1) % 26
                name = String(UnicodeScalar(UInt8(65 + remainder))) + name
                index = (index - 1) / 26
            }
            return "\(name)\(row + 1)"
        }
        var sheetRows = ""
        for (r, row) in rows.enumerated() {
            sheetRows += "<row r=\"\(r + 1)\">"
            for (c, cell) in row.enumerated() {
                switch cell {
                case .text(let text):
                    strings.append(text)
                    sheetRows += "<c r=\"\(reference(r, c))\" t=\"s\"><v>\(strings.count - 1)</v></c>"
                case .number(let value):
                    sheetRows += "<c r=\"\(reference(r, c))\"><v>\(value)</v></c>"
                case .date(let serial):
                    sheetRows += "<c r=\"\(reference(r, c))\" s=\"1\"><v>\(serial)</v></c>"
                }
            }
            sheetRows += "</row>"
        }
        func escape(_ text: String) -> String {
            text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        }
        let shared = "<?xml version=\"1.0\"?><sst xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">"
            + strings.map { "<si><t>\(escape($0))</t></si>" }.joined() + "</sst>"
        let sheet = "<?xml version=\"1.0\"?><worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><sheetData>\(sheetRows)</sheetData></worksheet>"
        let workbook = "<?xml version=\"1.0\"?><workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\">"
            + (date1904 ? "<workbookPr date1904=\"1\"/>" : "")
            + "<sheets><sheet name=\"Requests\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>"
        let rels = "<?xml version=\"1.0\"?><Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>"
        let styles = "<?xml version=\"1.0\"?><styleSheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><cellXfs count=\"2\"><xf numFmtId=\"0\"/><xf numFmtId=\"14\"/></cellXfs></styleSheet>"
        let types = "<?xml version=\"1.0\"?><Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"/>"
        return TestZip.make([
            ("[Content_Types].xml", Data(types.utf8)),
            ("xl/workbook.xml", Data(workbook.utf8)),
            ("xl/_rels/workbook.xml.rels", Data(rels.utf8)),
            ("xl/sharedStrings.xml", Data(shared.utf8)),
            ("xl/styles.xml", Data(styles.utf8)),
            ("xl/worksheets/sheet1.xml", Data(sheet.utf8)),
        ])
    }
}

/// A scratch folder that removes itself.
final class ScratchFolder {
    let url: URL

    init(_ name: String = "Import") throws {
        url = FileManager.default.temporaryDirectory
            .appending(path: "CustodianTests-\(UUID().uuidString)", directoryHint: .isDirectory)
            .appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    @discardableResult
    func write(_ relativePath: String, _ contents: String) throws -> URL {
        try write(relativePath, Data(contents.utf8))
    }

    @discardableResult
    func write(_ relativePath: String, _ data: Data) throws -> URL {
        let file = url.appending(path: relativePath)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
        return file
    }
}

/// A minimal RFC 822 message.
func testEmail(
    subject: String,
    from: String = "Records Custodian <records@example.gov>",
    messageID: String,
    inReplyTo: String? = nil,
    date: String = "Mon, 6 Jan 2025 10:00:00 -0500",
    body: String = "Please see the attached."
) -> Data {
    var lines = [
        "From: \(from)",
        "To: Requester <me@example.com>",
        "Subject: \(subject)",
        "Date: \(date)",
        "Message-ID: <\(messageID)>",
    ]
    if let inReplyTo { lines.append("In-Reply-To: <\(inReplyTo)>") }
    lines += ["MIME-Version: 1.0", "Content-Type: text/plain; charset=utf-8", "", body, ""]
    return Data(lines.joined(separator: "\r\n").utf8)
}

extension Data {
    mutating func append(le16 value: UInt16) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }

    mutating func append(le32 value: UInt32) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}

/// What a request import did, in the terms the older import tests use:
/// rows created, rows matching a request already here (merged or
/// skipped), and rows without a title.
struct RequestImportOutcome {
    var created: Int
    var duplicates: Int
    var untitled: Int
    var skipped: Int { duplicates + untitled }
}

extension ImportService {
    /// Imports through ImportEngine exactly as the Import window does with
    /// no choices changed: header guesses (or `mapping`), suggested
    /// statuses and agencies, every planned row applied.
    @MainActor
    @discardableResult
    static func importThroughEngine(
        preview: ImportPreview,
        mapping: ImportMapping? = nil,
        workspace: Workspace? = nil,
        environment: AppEnvironment,
        context: ModelContext
    ) -> RequestImportOutcome {
        let engine = environment.importEngine
        var options = engine.automaticOptions(for: preview, context: context)
        if let mapping { options.mapping = mapping }
        let plan = engine.planRequests(preview: preview, options: options, context: context)
        let batch = engine.applyRequests(plan: plan, preview: preview, options: options, workspace: workspace,
                                         sourceSummary: "test", context: context)
        let untitled = plan.rows.count { $0.suggestion == .skip(.noTitle) }
        return RequestImportOutcome(created: batch.requestsAdded,
                                    duplicates: batch.requestsUpdated + batch.skipped - untitled, untitled: untitled)
    }

    /// The dry run's counts in the same terms.
    @MainActor
    static func planThroughEngine(
        preview: ImportPreview,
        mapping: ImportMapping,
        environment: AppEnvironment,
        context: ModelContext
    ) -> RequestImportOutcome {
        let engine = environment.importEngine
        var options = engine.automaticOptions(for: preview, context: context)
        options.mapping = mapping
        let plan = engine.planRequests(preview: preview, options: options, context: context)
        let counts = plan.counts()
        let untitled = plan.rows.count { $0.suggestion == .skip(.noTitle) }
        return RequestImportOutcome(created: counts.add,
                                    duplicates: counts.update + counts.skip + counts.needsReview - untitled, untitled: untitled)
    }
}
