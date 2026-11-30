//
//  MailFile.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Email files for import: .eml (RFC 5322) and Apple Mail's .emlx (a byte
//  count line, the message, then a property list). Pulls out the files
//  attached to a message so each can be filed as a document beside the
//  message itself. Parts are decoded from base64 or quoted-printable;
//  nothing in a message is ever executed or opened.
//

import Foundation

nonisolated struct MailAttachment: Sendable, Equatable {
    var fileName: String
    var contentType: String
    var data: Data
}

nonisolated enum MailFile {
    /// The RFC 5322 bytes of an .eml or .emlx file.
    static func messageData(from data: Data, fileExtension: String) -> Data {
        guard fileExtension.lowercased() == "emlx" else { return data }
        // First line: the message's length in bytes.
        guard let newline = data.firstIndex(of: UInt8(ascii: "\n")),
              let length = Int(String(decoding: data[data.startIndex..<newline], as: UTF8.self)
                .trimmingCharacters(in: .whitespaces)) else { return data }
        let start = data.index(after: newline)
        let end = min(data.endIndex, start + length)
        return data.subdata(in: start..<end)
    }

    /// Every attached file in the message, recursing into nested
    /// multiparts and forwarded messages. Inline images without a name are
    /// skipped (signatures and logos), as are the message's own text parts.
    static func attachments(in message: Data, limit: Int = 200) -> [MailAttachment] {
        let text = String(decoding: message, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n")
        var found: [MailAttachment] = []
        collect(entity: text, into: &found, limit: limit, depth: 0)
        return found
    }

    private static func collect(entity: String, into found: inout [MailAttachment], limit: Int, depth: Int) {
        guard depth < 8, found.count < limit else { return }
        let (headers, body) = split(entity)
        let contentType = headers["content-type"] ?? "text/plain"
        let lowerType = contentType.lowercased()

        if lowerType.hasPrefix("multipart/"), let boundary = parameter("boundary", in: contentType) {
            for part in parts(of: body, boundary: boundary) {
                collect(entity: part, into: &found, limit: limit, depth: depth + 1)
            }
            return
        }
        if lowerType.hasPrefix("message/rfc822") {
            collect(entity: body, into: &found, limit: limit, depth: depth + 1)
            return
        }

        let disposition = headers["content-disposition"] ?? ""
        let name = parameter("filename", in: disposition) ?? parameter("name", in: contentType)
        let isAttachment = disposition.lowercased().hasPrefix("attachment") || name != nil
        guard isAttachment, let name, !name.isEmpty else { return }
        if disposition.lowercased().hasPrefix("inline"), lowerType.hasPrefix("image/"), headers["content-id"] != nil {
            return
        }
        let encoding = (headers["content-transfer-encoding"] ?? "").lowercased().trimmingCharacters(in: .whitespaces)
        let data: Data
        switch encoding {
        case "base64":
            guard let decoded = Data(base64Encoded: body.filter { !$0.isWhitespace }) else { return }
            data = decoded
        case "quoted-printable":
            data = decodeQuotedPrintable(body)
        default:
            data = Data(body.utf8)
        }
        let safeName = sanitizedFileName(EMLParser.decodeEncodedWords(name))
        found.append(MailAttachment(
            fileName: safeName,
            contentType: String(contentType.split(separator: ";").first ?? "").trimmingCharacters(in: .whitespaces),
            data: data
        ))
    }

    /// Headers (lowercased names, unfolded) and the body of one entity.
    private static func split(_ entity: String) -> ([String: String], String) {
        let trimmed = entity.drop(while: { $0 == "\n" })
        guard let blank = trimmed.range(of: "\n\n") else { return ([:], String(trimmed)) }
        var headers: [String: String] = [:]
        var lines: [String] = []
        for line in trimmed[..<blank.lowerBound].split(separator: "\n", omittingEmptySubsequences: false) {
            if let first = line.first, first == " " || first == "\t", !lines.isEmpty {
                lines[lines.count - 1] += " " + line.trimmingCharacters(in: .whitespaces)
            } else {
                lines.append(String(line))
            }
        }
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            headers[name] = headers[name] ?? line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        return (headers, String(trimmed[blank.upperBound...]))
    }

    private static func parts(of body: String, boundary: String) -> [String] {
        let delimiter = "--" + boundary
        var result: [String] = []
        for piece in body.components(separatedBy: delimiter).dropFirst() {
            if piece.hasPrefix("--") { break }
            result.append(piece)
        }
        return result
    }

    /// A header parameter: quoted, bare, or RFC 2231 (filename*=UTF-8''…).
    static func parameter(_ name: String, in header: String) -> String? {
        let pattern = "(?i)(?:^|;)\\s*" + NSRegularExpression.escapedPattern(for: name) + "(\\*)?\\s*=\\s*(\"([^\"]*)\"|([^;\\s]+))"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: header, range: NSRange(header.startIndex..., in: header)) else { return nil }
        func group(_ i: Int) -> String? {
            Range(match.range(at: i), in: header).map { String(header[$0]) }
        }
        let value = group(3) ?? group(4) ?? ""
        if group(1) != nil, let quote = value.range(of: "''") {
            return String(value[quote.upperBound...]).removingPercentEncoding ?? value
        }
        return value
    }

    /// No path separators or leading dots: a name can't escape its folder.
    static func sanitizedFileName(_ name: String) -> String {
        let last = name.replacingOccurrences(of: "\\", with: "/").split(separator: "/").last.map(String.init) ?? ""
        let cleaned = last.replacingOccurrences(of: ":", with: "-").trimmingCharacters(in: CharacterSet(charactersIn: ". ").union(.whitespaces))
        return cleaned.isEmpty ? "Attachment" : cleaned
    }

    private static func decodeQuotedPrintable(_ body: String) -> Data {
        let input = Array(body.replacingOccurrences(of: "=\n", with: "").utf8)
        var output: [UInt8] = []
        var index = 0
        while index < input.count {
            if input[index] == UInt8(ascii: "="), index + 2 < input.count,
               let byte = UInt8(String(decoding: input[(index + 1)...(index + 2)], as: UTF8.self), radix: 16) {
                output.append(byte)
                index += 3
            } else {
                output.append(input[index])
                index += 1
            }
        }
        return Data(output)
    }
}
