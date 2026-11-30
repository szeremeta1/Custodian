//
//  FileHasher.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  SHA-256 of file contents (CryptoKit), the identity import dedupe uses:
//  the same bytes are never filed twice, whatever the file is called.
//  Files are read in 1 MB chunks, so hashing a video doesn't load it.
//

import CryptoKit
import Foundation

nonisolated enum FileHasher {
    static func sha256(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func sha256(ofFileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try autoreleasepool { try handle.read(upToCount: 1 << 20) }
            guard let chunk, !chunk.isEmpty else { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
