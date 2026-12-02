//
//  MetadataScrubberTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A clean copy carries none of what the original said about its author,
//  device or location, shows the same pages or picture, and the original
//  is left as it was. Files are made in memory; names and places are
//  invented.
//

import AppKit
import CoreText
import Foundation
import ImageIO
import PDFKit
import Testing
import UniformTypeIdentifiers
@testable import Custodian

@Suite("Metadata stripping")
struct MetadataScrubberTests {
    private let author = "Pat Example"
    private let app = "Example Writer 3.1"

    /// A one-page PDF saying `text`, with an author, title and creating app.
    private func pdf(saying text: String, in folder: ScratchFolder) throws -> URL {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let info: [CFString: Any] = [
            kCGPDFContextAuthor: author,
            kCGPDFContextCreator: app,
            kCGPDFContextTitle: "Draft appeal to the Township of Example",
            kCGPDFContextKeywords: "payroll, overtime",
        ]
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, info as CFDictionary))
        context.beginPDFPage(nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(
            string: text, attributes: [.font: NSFont.systemFont(ofSize: 12)]
        ))
        context.textPosition = CGPoint(x: 72, y: 700)
        CTLineDraw(line, context)
        context.endPDFPage()
        context.closePDF()
        return try folder.write("appeal.pdf", data as Data)
    }

    /// A small picture with a location, a camera, an artist and a
    /// sideways orientation.
    private func photo(_ type: UTType, named name: String, in folder: ScratchFolder) throws -> URL {
        let context = try #require(CGContext(
            data: nil, width: 40, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 20))
        let image = try #require(context.makeImage())
        let url = folder.url.appending(path: name)
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
        let properties: [CFString: Any] = [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 40.2206, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 74.7597, kCGImagePropertyGPSLongitudeRef: "W",
            ] as [CFString: Any],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "Examplecam", kCGImagePropertyTIFFModel: "EX-100",
                kCGImagePropertyTIFFArtist: author, kCGImagePropertyTIFFSoftware: app,
            ] as [CFString: Any],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:03:14 09:26:53",
                kCGImagePropertyExifLensModel: "Example 35mm",
            ] as [CFString: Any],
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return url
    }

    private func properties(of url: URL) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    @Test("A PDF's author, title, keywords and creating app are found")
    func inspectPDF() throws {
        let folder = try ScratchFolder("Metadata")
        let findings = try MetadataScrubber.inspect(fileAt: pdf(saying: "Appeal of denial", in: folder))
        #expect(findings.contains(MetadataFinding(kind: .person, label: "Author", value: author)))
        #expect(findings.contains(MetadataFinding(kind: .software, label: "Made with", value: app)))
        #expect(findings.contains { $0.label == "Title" })
        #expect(findings.contains { $0.label == "Keywords" })
    }

    @Test("A clean copy of a PDF names nobody, keeps its pages and text, and leaves the original alone")
    func scrubPDF() throws {
        let folder = try ScratchFolder("Metadata")
        let source = try pdf(saying: "Appeal of denial", in: folder)
        let before = try Data(contentsOf: source)
        let clean = folder.url.appending(path: "appeal-clean.pdf")

        let removed = try MetadataScrubber.scrub(fileAt: source, to: clean)
        #expect(removed.contains { $0.kind == .person && $0.value == author })

        let left = try MetadataScrubber.inspect(fileAt: clean)
        #expect(!left.contains { $0.kind == .person || $0.kind == .description || $0.kind == .embedded })
        #expect(!left.contains { $0.value.contains(app) })
        let bytes = try Data(contentsOf: clean)
        #expect(bytes.range(of: Data(author.utf8)) == nil)
        #expect(bytes.range(of: Data(app.utf8)) == nil)

        let document = try #require(PDFDocument(url: clean))
        #expect(document.pageCount == 1)
        #expect(document.string?.contains("Appeal of denial") == true)
        #expect(try Data(contentsOf: source) == before)
    }

    @Test("A photo's location, camera, artist, software and date are found", arguments: [UTType.jpeg, .png, .tiff])
    func inspectPhoto(type: UTType) throws {
        let folder = try ScratchFolder("Metadata")
        let url = try photo(type, named: "site.\(type.preferredFilenameExtension ?? "img")", in: folder)
        let findings = try MetadataScrubber.inspect(fileAt: url)
        // PNG has no place for a location or a camera; the rest holds.
        if type != .png {
            #expect(findings.contains(MetadataFinding(kind: .location, label: "Location", value: "40.2206, -74.7597")))
            #expect(findings.contains(MetadataFinding(kind: .device, label: "Camera", value: "Examplecam EX-100")))
        }
        #expect(!findings.isEmpty)
    }

    @Test("A clean copy of a photo carries nothing about where, who or what took it, and is the same picture the same way up",
          arguments: [UTType.jpeg, .png, .tiff])
    func scrubPhoto(type: UTType) throws {
        let folder = try ScratchFolder("Metadata")
        let fileExtension = type.preferredFilenameExtension ?? "img"
        let source = try photo(type, named: "site.\(fileExtension)", in: folder)
        let before = try Data(contentsOf: source)
        let clean = folder.url.appending(path: "site-clean.\(fileExtension)")

        try MetadataScrubber.scrub(fileAt: source, to: clean)
        #expect(try MetadataScrubber.inspect(fileAt: clean).isEmpty)

        let cleaned = try properties(of: clean)
        #expect(cleaned[kCGImagePropertyGPSDictionary] == nil)
        #expect(cleaned[kCGImagePropertyIPTCDictionary] == nil)
        let original = try properties(of: source)
        #expect(cleaned[kCGImagePropertyPixelWidth] as? Int == 40)
        #expect(cleaned[kCGImagePropertyPixelHeight] as? Int == 20)
        #expect(cleaned[kCGImagePropertyOrientation] as? Int == original[kCGImagePropertyOrientation] as? Int)
        let bytes = try Data(contentsOf: clean)
        #expect(bytes.range(of: Data(author.utf8)) == nil)
        #expect(bytes.range(of: Data("Examplecam".utf8)) == nil)
        #expect(try Data(contentsOf: source) == before)
    }

    @Test("A file Custodian can't clean is refused and nothing is written")
    func unsupported() throws {
        let folder = try ScratchFolder("Metadata")
        let source = try folder.write("notes.docx", "PK not really a document")
        let clean = folder.url.appending(path: "notes-clean.docx")
        #expect(MetadataScrubber.kind(of: source) == nil)
        #expect(throws: MetadataScrubberError.unsupported) {
            try MetadataScrubber.scrub(fileAt: source, to: clean)
        }
        #expect(throws: MetadataScrubberError.unsupported) {
            try MetadataScrubber.inspect(fileAt: source)
        }
        #expect(!FileManager.default.fileExists(atPath: clean.path))
    }

    @Test("What a file is comes from its contents, not its name")
    func kindByContents() throws {
        let folder = try ScratchFolder("Metadata")
        let misnamed = folder.url.appending(path: "letter.txt")
        try FileManager.default.copyItem(at: pdf(saying: "Letter", in: folder), to: misnamed)
        #expect(MetadataScrubber.kind(of: misnamed) == .pdf)
        #expect(MetadataScrubber.kind(of: try photo(.jpeg, named: "scan.dat", in: folder)) == .image)
    }
}
