//
//  EmailService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Native email integration: outgoing messages are composed through the
//  user's mail client (Apple Mail, Outlook, or the system default);
//  incoming correspondence arrives as .eml files dragged from any client
//  and parsed by `EMLParser`.
//

import AppKit
import Foundation
import OSLog

@MainActor
final class EmailService {
    private let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "Email")

    /// Opens a compose window in the preferred client using a mailto URL.
    /// Both Apple Mail and Outlook fully support mailto with subject/body.
    func compose(to recipient: String, subject: String, body: String, client: PreferredEmailClient) {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = recipient
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body),
        ]
        guard let url = components.url else { return }

        if let bundleID = client.bundleIdentifier,
           let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    /// Compose with file attachments via the system sharing service
    /// (handled by the default mail client).
    func composeWithAttachments(to recipient: String, subject: String, body: String, attachmentURLs: [URL]) {
        guard let service = NSSharingService(named: .composeEmail) else {
            logger.error("Compose-email sharing service unavailable")
            return
        }
        service.recipients = recipient.isEmpty ? nil : [recipient]
        service.subject = subject
        var items: [Any] = [body]
        items.append(contentsOf: attachmentURLs as [Any])
        service.perform(withItems: items)
    }
}

// MARK: - EML parsing

/// The interesting parts of an RFC 822 message file.
nonisolated struct ParsedEmail: Sendable {
    var subject: String = ""
    var from: String = ""
    var to: String = ""
    var date: Date?
    var bodyPreview: String = ""
    /// Message-ID, In-Reply-To and References, angle brackets removed;
    /// they thread replies to the request their first message is filed on.
    var messageID: String = ""
    var inReplyTo: String = ""
    var references: [String] = []
}

/// Small, dependency-free parser for .eml files dragged out of Apple Mail
/// or Outlook. Extracts headers and a plain-text body preview; the original
/// file is always preserved byte-for-byte in the attachment store.
nonisolated enum EMLParser {
    static func parse(data: Data) -> ParsedEmail {
        let text = String(decoding: data, as: UTF8.self)
        var email = ParsedEmail()

        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let sections = normalized.split(separator: "\n\n", maxSplits: 1, omittingEmptySubsequences: false)
        let headerBlock = sections.first.map(String.init) ?? ""
        let body = sections.count > 1 ? String(sections[1]) : ""

        // Unfold continuation lines (RFC 5322 §2.2.3).
        var headers: [String] = []
        for line in headerBlock.split(separator: "\n", omittingEmptySubsequences: false) {
            if let first = line.first, first == " " || first == "\t", !headers.isEmpty {
                headers[headers.count - 1] += " " + line.trimmingCharacters(in: .whitespaces)
            } else {
                headers.append(String(line))
            }
        }

        var contentType = ""
        var transferEncoding = ""
        for header in headers {
            guard let colon = header.firstIndex(of: ":") else { continue }
            let name = header[..<colon].lowercased()
            let value = header[header.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            switch name {
            case "subject": email.subject = decodeEncodedWords(value)
            case "from": email.from = decodeEncodedWords(value)
            case "to": email.to = decodeEncodedWords(value)
            case "date": email.date = parseDate(value)
            case "content-type": contentType = value
            case "content-transfer-encoding": transferEncoding = value
            case "message-id": email.messageID = messageIDs(in: value).first ?? ""
            case "in-reply-to": email.inReplyTo = messageIDs(in: value).first ?? ""
            case "references": email.references = messageIDs(in: value)
            default: break
            }
        }

        email.bodyPreview = String(
            decodedBody(from: body, contentType: contentType, transferEncoding: transferEncoding)
                .prefix(600)
        )
        return email
    }

    /// Everything search should index for an .eml file: decoded headers plus
    /// the full decoded body — never raw base64/quoted-printable bytes, and
    /// not just the 600-character preview.
    static func searchableText(data: Data) -> String {
        let email = parse(data: data)
        return [email.subject, email.from, email.to, bodyText(data: data)]
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// The whole decoded body of a message, as plain text: what a person
    /// reading the email sees, not the 600-character preview.
    static func bodyText(data: Data) -> String {
        let text = String(decoding: data, as: UTF8.self)
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let sections = normalized.split(separator: "\n\n", maxSplits: 1, omittingEmptySubsequences: false)
        let body = sections.count > 1 ? String(sections[1]) : ""

        var contentType = ""
        var transferEncoding = ""
        for line in (sections.first.map(String.init) ?? "").split(separator: "\n", omittingEmptySubsequences: false) {
            let lowered = line.lowercased()
            if lowered.hasPrefix("content-type:") {
                contentType = String(line.dropFirst("content-type:".count)).trimmingCharacters(in: .whitespaces)
            } else if lowered.hasPrefix("content-transfer-encoding:") {
                transferEncoding = String(line.dropFirst("content-transfer-encoding:".count)).trimmingCharacters(in: .whitespaces)
            }
        }
        return decodedBody(from: body, contentType: contentType, transferEncoding: transferEncoding)
    }

    /// "<a@b> <c@d>" → ["a@b", "c@d"]; a bare id without brackets too.
    static func messageIDs(in value: String) -> [String] {
        let bracketed = value.matches(of: /<([^<>\s]+)>/).map { String($0.1) }
        if !bracketed.isEmpty { return bracketed }
        let bare = value.trimmingCharacters(in: .whitespaces)
        return bare.contains("@") && !bare.contains(" ") ? [bare] : []
    }

    // MARK: Helpers

    /// The full decoded body (multipart, transfer encoding, and charset
    /// resolved, HTML stripped). `bodyPreview` is this text, shortened.
    private static func decodedBody(from body: String, contentType: String, transferEncoding: String) -> String {
        var text = body
        if let boundary = boundary(in: contentType),
           let part = firstPlainTextPart(in: body, boundary: boundary) {
            // Multipart: the first text/plain part, decoded per its own
            // transfer encoding and charset.
            text = part
        } else {
            text = decodeBody(body, transferEncoding: transferEncoding, charset: charset(in: contentType))
            // Strip a leading MIME part header block if present (fallback
            // for multipart messages whose boundary couldn't be resolved).
            if text.hasPrefix("--"), let range = text.range(of: "\n\n") {
                text = String(text[range.upperBound...])
            }
        }
        // Drop HTML tags for a readable preview.
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "[ \t]+", with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Walks the parts of a multipart body and returns the first text/plain
    /// part (a part with no Content-Type defaults to text/plain, RFC 2046
    /// §5.1), decoded. Returns nil when no such part can be parsed.
    private static func firstPlainTextPart(in body: String, boundary: String) -> String? {
        let pieces = body.components(separatedBy: "--" + boundary)
        // Everything before the first boundary is a preamble; skip it.
        for piece in pieces.dropFirst() {
            if piece.hasPrefix("--") { break } // closing delimiter
            guard let headerEnd = piece.range(of: "\n\n") else { continue }
            var partType = ""
            var partEncoding = ""
            for line in piece[..<headerEnd.lowerBound].split(separator: "\n") {
                guard let colon = line.firstIndex(of: ":") else { continue }
                let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                switch name {
                case "content-type": partType = value
                case "content-transfer-encoding": partEncoding = value
                default: break
                }
            }
            guard partType.isEmpty || partType.lowercased().hasPrefix("text/plain") else { continue }
            return decodeBody(
                String(piece[headerEnd.upperBound...]),
                transferEncoding: partEncoding,
                charset: charset(in: partType)
            )
        }
        return nil
    }

    /// Reverses a body's Content-Transfer-Encoding. Identity encodings
    /// (7bit, 8bit, binary) and anything unrecognized pass through unchanged.
    private static func decodeBody(_ body: String, transferEncoding: String, charset: String?) -> String {
        switch transferEncoding.trimmingCharacters(in: .whitespaces).lowercased() {
        case "base64":
            guard let data = Data(base64Encoded: body.filter { !$0.isWhitespace }) else { return body }
            return decodeText(data, charset: charset)
        case "quoted-printable":
            return decodeQuotedPrintable(body, charset: charset)
        default:
            return body
        }
    }

    /// Quoted-printable bodies: soft line breaks vanish, =XX is a
    /// hex-escaped byte in the declared charset (RFC 2045 §6.7).
    private static func decodeQuotedPrintable(_ body: String, charset: String?) -> String {
        let unfolded = body
            .replacingOccurrences(of: "=\r\n", with: "")
            .replacingOccurrences(of: "=\n", with: "")
        let input = Array(unfolded.utf8)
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
        return decodeText(Data(output), charset: charset)
    }

    /// Decodes raw bytes per the declared charset, falling back from UTF-8
    /// to Latin-1 so a wrong declaration never produces mojibake.
    private static func decodeText(_ data: Data, charset: String?) -> String {
        switch charset?.lowercased() {
        case "iso-8859-1", "latin1":
            return String(data: data, encoding: .isoLatin1) ?? String(decoding: data, as: UTF8.self)
        case "windows-1252":
            return String(data: data, encoding: .windowsCP1252) ?? String(decoding: data, as: UTF8.self)
        default:
            return String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .isoLatin1)
                ?? String(decoding: data, as: UTF8.self)
        }
    }

    /// The boundary parameter of a multipart Content-Type header.
    private static func boundary(in contentType: String) -> String? {
        contentType.firstMatch(of: /(?i)boundary\s*=\s*"?([^";]+)"?/)
            .map { String($0.1).trimmingCharacters(in: .whitespaces) }
    }

    /// The charset parameter of a Content-Type header.
    private static func charset(in contentType: String) -> String? {
        contentType.firstMatch(of: /(?i)charset\s*=\s*"?([^";\s]+)"?/).map { String($0.1) }
    }

    /// Decodes RFC 2047 encoded words: =?utf-8?B?…?= and =?utf-8?Q?…?=
    static func decodeEncodedWords(_ value: String) -> String {
        var result = value
        let pattern = /=\?([^?]+)\?([bBqQ])\?([^?]*)\?=/
        while let match = result.firstMatch(of: pattern) {
            let encoding = String(match.2).uppercased()
            let payload = String(match.3)
            let decoded: String
            if encoding == "B" {
                decoded = Data(base64Encoded: payload).map { String(decoding: $0, as: UTF8.self) } ?? payload
            } else {
                decoded = decodeQEncoded(payload)
            }
            result.replaceSubrange(match.range, with: decoded)
        }
        return result
    }

    /// Q-encoding: underscores are spaces, =XX is a hex-escaped byte.
    private static func decodeQEncoded(_ payload: String) -> String {
        let input = Array(payload.replacingOccurrences(of: "_", with: " ").utf8)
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
        return String(decoding: output, as: UTF8.self)
    }

    private static func parseDate(_ value: String) -> Date? {
        let formats = [
            "EEE, dd MMM yyyy HH:mm:ss Z",
            "dd MMM yyyy HH:mm:ss Z",
            "EEE, dd MMM yyyy HH:mm Z",
        ]
        // Strip trailing "(EST)"-style comments.
        let cleaned = value.replacingOccurrences(of: "\\s*\\(.*\\)$", with: "", options: .regularExpression)
        for format in formats {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = format
            if let date = formatter.date(from: cleaned) {
                return date
            }
        }
        return nil
    }
}
