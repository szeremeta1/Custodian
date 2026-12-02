//
//  MetadataScrubber.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What a file says about the person who made it. A PDF carries its
//  author's name, the app and Mac it came from, and when; a photo can
//  carry where it was taken and on which device. Before a file goes to
//  an agency, a source or a publisher, Custodian can show what is in it
//  and write a clean copy. The original is never changed.
//
//  Clean copies:
//    PDF     the pages (with their annotations and links) are copied
//            into a new document, leaving the old one's information
//            dictionary and XMP packet behind. macOS stamps the copy
//            with its own name and the time of the copy; that is all.
//    Image   the pixels are decoded and written again with nothing but
//            orientation and resolution. JPEG and HEIC are re-encoded
//            at high quality; PNG and TIFF are lossless.
//
//  Other kinds (Word, Excel, mail) are refused, never passed through
//  with a false promise.
//

import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// One thing a file reveals.
nonisolated struct MetadataFinding: Sendable, Equatable, Identifiable {
    enum Kind: String, Sendable, CaseIterable {
        /// A person: author, artist, byline, last editor.
        case person
        /// Where a photo was taken.
        case location
        /// Camera, phone, scanner or lens.
        case device
        /// The app or system that made the file.
        case software
        /// When it was made or changed.
        case date
        /// Title, subject, keywords, captions and comments.
        case description
        /// A block of embedded metadata Custodian doesn't itemize.
        case embedded
    }

    var kind: Kind
    /// "Author", "Location", "Camera".
    var label: String
    var value: String

    var id: String { "\(label)\u{1F}\(value)" }
}

nonisolated enum MetadataScrubberError: Error, LocalizedError, Equatable {
    case unsupported
    case unreadable
    case locked
    case writeFailed
    case notClean

    var errorDescription: String? {
        switch self {
        case .unsupported:
            "Custodian can clean PDFs and images. For a Word or Excel file, save it as a PDF first, then clean the PDF."
        case .unreadable:
            "The file could not be read."
        case .locked:
            "This PDF is password-protected. Unlock it first, then clean it."
        case .writeFailed:
            "The clean copy could not be written."
        case .notClean:
            "The copy still carried identifying details, so it was not saved."
        }
    }
}

nonisolated enum MetadataScrubber {
    enum FileKind: Sendable, Equatable {
        case pdf
        case image
    }

    // MARK: Kind

    /// What the file is, by what is in it rather than by its name.
    static func kind(of url: URL) -> FileKind? {
        if let handle = try? FileHandle(forReadingFrom: url) {
            defer { try? handle.close() }
            if let head = try? handle.read(upToCount: 5), head == Data("%PDF-".utf8) { return .pdf }
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(source) > 0,
              let identifier = CGImageSourceGetType(source) as String?,
              let type = UTType(identifier), type.conforms(to: .image), !type.conforms(to: .pdf) else {
            return nil
        }
        return .image
    }

    // MARK: Inspect

    /// Everything identifying the file carries. Empty when it is clean.
    static func inspect(fileAt url: URL) throws -> [MetadataFinding] {
        switch kind(of: url) {
        case .pdf: return try inspectPDF(at: url)
        case .image: return try inspectImage(at: url)
        case nil: throw MetadataScrubberError.unsupported
        }
    }

    // MARK: Scrub

    /// Writes a clean copy of `source` at `destination` (replacing a file
    /// that is there) and returns what was left out of it. The copy is
    /// inspected before it is kept: one that still identifies anyone is
    /// deleted and `notClean` is thrown.
    @discardableResult
    static func scrub(fileAt source: URL, to destination: URL) throws -> [MetadataFinding] {
        guard let kind = kind(of: source) else { throw MetadataScrubberError.unsupported }
        let removed = try inspect(fileAt: source)
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: destination.path) {
            try? fileManager.removeItem(at: destination)
        }
        do {
            switch kind {
            case .pdf: try writeCleanPDF(from: source, to: destination)
            case .image: try writeCleanImage(from: source, to: destination)
            }
            let left = try inspect(fileAt: destination)
            guard left.allSatisfy({ kind == .pdf && isStampOfTheCopy($0) }) else {
                throw MetadataScrubberError.notClean
            }
        } catch {
            try? fileManager.removeItem(at: destination)
            throw error
        }
        return removed
    }

    /// What macOS writes into any PDF it makes: its own name and the
    /// time of the copy. Not about the person, and not removable.
    private static func isStampOfTheCopy(_ finding: MetadataFinding) -> Bool {
        switch finding.kind {
        case .date: true
        case .software: finding.value.hasPrefix("macOS") || finding.value.contains("Quartz")
        default: false
        }
    }

    // MARK: PDF

    private static func openPDF(at url: URL) throws -> PDFDocument {
        guard let document = PDFDocument(url: url) else { throw MetadataScrubberError.unreadable }
        guard !document.isLocked else { throw MetadataScrubberError.locked }
        return document
    }

    private static func inspectPDF(at url: URL) throws -> [MetadataFinding] {
        let document = try openPDF(at: url)
        let attributes = document.documentAttributes ?? [:]
        let known: [(PDFDocumentAttribute, MetadataFinding.Kind, String)] = [
            (.authorAttribute, .person, "Author"),
            (.titleAttribute, .description, "Title"),
            (.subjectAttribute, .description, "Subject"),
            (.keywordsAttribute, .description, "Keywords"),
            (.creatorAttribute, .software, "Made with"),
            (.producerAttribute, .software, "PDF software"),
            (.creationDateAttribute, .date, "Created"),
            (.modificationDateAttribute, .date, "Changed"),
        ]
        var findings: [MetadataFinding] = []
        for (key, kind, label) in known {
            guard let value = attributes[key] else { continue }
            let text = describe(value)
            if !text.isEmpty {
                findings.append(MetadataFinding(kind: kind, label: label, value: text))
            }
        }
        if hasXMPPacket(document) {
            findings.append(MetadataFinding(
                kind: .embedded, label: "Embedded metadata",
                value: "An XMP packet, which can repeat the author, software and edit history"
            ))
        }
        return findings
    }

    /// Whether the document catalog points at a metadata stream.
    private static func hasXMPPacket(_ document: PDFDocument) -> Bool {
        guard let catalog = document.documentRef?.catalog else { return false }
        var stream: CGPDFStreamRef?
        return CGPDFDictionaryGetStream(catalog, "Metadata", &stream)
    }

    private static func writeCleanPDF(from source: URL, to destination: URL) throws {
        let original = try openPDF(at: source)
        let clean = PDFDocument()
        for index in 0..<original.pageCount {
            guard let page = original.page(at: index)?.copy() as? PDFPage else {
                throw MetadataScrubberError.unreadable
            }
            clean.insert(page, at: clean.pageCount)
        }
        guard clean.pageCount > 0, clean.write(to: destination) else {
            throw MetadataScrubberError.writeFailed
        }
    }

    // MARK: Image

    private static func inspectImage(at url: URL) throws -> [MetadataFinding] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            throw MetadataScrubberError.unreadable
        }
        var findings: [MetadataFinding] = []
        func add(_ kind: MetadataFinding.Kind, _ label: String, _ value: Any?) {
            guard let value else { return }
            let text = describe(value)
            if !text.isEmpty {
                findings.append(MetadataFinding(kind: kind, label: label, value: text))
            }
        }

        if let gps = properties[kCGImagePropertyGPSDictionary] as? [CFString: Any] {
            add(.location, "Location", coordinates(in: gps) ?? "GPS data")
        }
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let iptc = properties[kCGImagePropertyIPTCDictionary] as? [CFString: Any] ?? [:]
        let png = properties[kCGImagePropertyPNGDictionary] as? [CFString: Any] ?? [:]

        add(.person, "Artist", tiff[kCGImagePropertyTIFFArtist])
        add(.person, "Copyright", tiff[kCGImagePropertyTIFFCopyright])
        add(.person, "Byline", iptc[kCGImagePropertyIPTCByline])
        add(.person, "Credit", iptc[kCGImagePropertyIPTCCredit])
        add(.person, "Author", png[kCGImagePropertyPNGAuthor])
        add(.person, "Camera owner", exif[kCGImagePropertyExifCameraOwnerName])

        let camera = [tiff[kCGImagePropertyTIFFMake], tiff[kCGImagePropertyTIFFModel]]
            .compactMap { $0.map(describe) }.filter { !$0.isEmpty }.joined(separator: " ")
        add(.device, "Camera", camera.isEmpty ? nil : camera)
        add(.device, "Lens", exif[kCGImagePropertyExifLensModel])
        add(.device, "Camera serial number", exif[kCGImagePropertyExifBodySerialNumber])
        add(.device, "Lens serial number", exif[kCGImagePropertyExifLensSerialNumber])

        add(.software, "Software", tiff[kCGImagePropertyTIFFSoftware] ?? png[kCGImagePropertyPNGSoftware])
        add(.software, "Computer", tiff[kCGImagePropertyTIFFHostComputer])

        add(.date, "Taken", exif[kCGImagePropertyExifDateTimeOriginal] ?? tiff[kCGImagePropertyTIFFDateTime])

        add(.description, "Description", tiff[kCGImagePropertyTIFFImageDescription] ?? png[kCGImagePropertyPNGDescription])
        add(.description, "Caption", iptc[kCGImagePropertyIPTCCaptionAbstract])
        add(.description, "Keywords", iptc[kCGImagePropertyIPTCKeywords])
        add(.description, "Comment", exif[kCGImagePropertyExifUserComment])
        add(.description, "Title", png[kCGImagePropertyPNGTitle])
        return findings
    }

    /// "40.2206, -74.7597" from a GPS dictionary.
    private static func coordinates(in gps: [CFString: Any]) -> String? {
        guard let latitude = gps[kCGImagePropertyGPSLatitude] as? Double,
              let longitude = gps[kCGImagePropertyGPSLongitude] as? Double else { return nil }
        let south = (gps[kCGImagePropertyGPSLatitudeRef] as? String) == "S"
        let west = (gps[kCGImagePropertyGPSLongitudeRef] as? String) == "W"
        return String(
            format: "%.4f, %.4f",
            locale: Locale(identifier: "en_US_POSIX"),
            south ? -latitude : latitude, west ? -longitude : longitude
        )
    }

    private static func writeCleanImage(from source: URL, to destination: URL) throws {
        guard let input = CGImageSourceCreateWithURL(source as CFURL, nil),
              let type = CGImageSourceGetType(input) else {
            throw MetadataScrubberError.unreadable
        }
        let count = CGImageSourceGetCount(input)
        guard count > 0 else { throw MetadataScrubberError.unreadable }
        // A format ImageIO reads but can't write (camera raw, for one).
        guard let output = CGImageDestinationCreateWithURL(destination as CFURL, type, count, nil) else {
            throw MetadataScrubberError.unsupported
        }
        for index in 0..<count {
            guard let image = CGImageSourceCreateImageAtIndex(input, index, nil) else {
                throw MetadataScrubberError.unreadable
            }
            let properties = CGImageSourceCopyPropertiesAtIndex(input, index, nil) as? [CFString: Any] ?? [:]
            // Only what is needed to show the picture the right way up
            // and at the right size.
            var kept: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.95]
            for key in [kCGImagePropertyOrientation, kCGImagePropertyDPIWidth, kCGImagePropertyDPIHeight] {
                if let value = properties[key] {
                    kept[key] = value
                }
            }
            CGImageDestinationAddImage(output, image, kept as CFDictionary)
        }
        guard CGImageDestinationFinalize(output) else { throw MetadataScrubberError.writeFailed }
    }

    // MARK: Pieces

    private static func describe(_ value: Any) -> String {
        switch value {
        case let text as String:
            text.trimmingCharacters(in: .whitespacesAndNewlines)
        case let date as Date:
            date.formatted(date: .abbreviated, time: .shortened)
        case let list as [Any]:
            list.map(describe).filter { !$0.isEmpty }.joined(separator: ", ")
        default:
            String(describing: value)
        }
    }
}
