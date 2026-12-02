//
//  EncryptedArchive.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Passphrase encryption for the files that leave the Mac: backups and
//  evidence packages. Apple's own cryptography only (CryptoKit and
//  CommonCrypto), no third-party code.
//
//  Layout of an encrypted file:
//
//    magic        8 bytes   "CUSTENC1"
//    iterations   4 bytes   PBKDF2 rounds, big-endian
//    salt        16 bytes   random
//    noncePrefix  7 bytes   random
//    chunkSize    4 bytes   plaintext bytes per chunk, big-endian
//    chunks       each: AES-256-GCM ciphertext + 16-byte tag
//
//  The key is PBKDF2-HMAC-SHA256(passphrase, salt, iterations). Each chunk
//  is sealed with nonce = noncePrefix + 4-byte counter + 1-byte "last"
//  flag, and the header is bound to every chunk as authenticated data, so
//  a chunk can't be dropped, reordered or moved to another file, the file
//  can't be cut short, and no header field can be altered without the
//  first chunk failing to open. Files are streamed a chunk at a time:
//  memory stays flat for a multi-gigabyte backup.
//

import CommonCrypto
import CryptoKit
import Foundation

nonisolated enum EncryptedArchiveError: Error, LocalizedError, Equatable {
    case emptyPassphrase
    case notEncrypted
    case unsupportedVersion
    case wrongPassphraseOrDamaged
    case damaged
    case keyDerivationFailed
    case fileError(String)

    var errorDescription: String? {
        switch self {
        case .emptyPassphrase:
            "Enter a passphrase."
        case .notEncrypted:
            "This file isn't a Custodian encrypted file."
        case .unsupportedVersion:
            "This file was encrypted by a newer version of Custodian. Update Custodian to open it."
        case .wrongPassphraseOrDamaged:
            "The passphrase is wrong, or the file is damaged."
        case .damaged:
            "The file is damaged or incomplete: part of it could not be verified."
        case .keyDerivationFailed:
            "The passphrase could not be turned into a key."
        case .fileError(let message):
            "The file could not be read or written: \(message)"
        }
    }
}

/// What a new passphrase has to satisfy before a file is encrypted with
/// it. One rule, used by every screen that asks for a new passphrase.
nonisolated enum PassphraseRule {
    static let minimumLength = 8

    enum Problem: Equatable, Sendable {
        case tooShort
        case mismatch

        var message: String {
            switch self {
            case .tooShort: "Use at least \(PassphraseRule.minimumLength) characters."
            case .mismatch: "The two passphrases don’t match."
            }
        }
    }

    /// Nil when the passphrase can be used.
    static func problem(passphrase: String, confirmation: String) -> Problem? {
        if passphrase.count < minimumLength { return .tooShort }
        if passphrase != confirmation { return .mismatch }
        return nil
    }
}

nonisolated enum EncryptedArchive {
    static let magic = Data("CUSTENC1".utf8)
    /// OWASP's 2023 floor for PBKDF2-HMAC-SHA256.
    static let defaultIterations: UInt32 = 600_000
    /// Refuse absurd round counts in a file someone else made: opening it
    /// must not hang the app.
    static let maximumIterations: UInt32 = 10_000_000
    static let defaultChunkSize = 1 << 20
    static let maximumChunkSize = 1 << 26
    static let saltLength = 16
    static let noncePrefixLength = 7
    static let tagLength = 16
    static var headerLength: Int { magic.count + 4 + saltLength + noncePrefixLength + 4 }

    // MARK: Detection

    /// Whether the file starts with the encrypted-file signature.
    static func isEncrypted(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: magic.count)) == magic
    }

    // MARK: Encrypt

    /// Encrypts `source` into a new file at `destination` (replacing one
    /// that is there). `iterations` and `chunkSize` are parameters so tests
    /// run fast; callers use the defaults.
    static func encrypt(
        fileAt source: URL,
        to destination: URL,
        passphrase: String,
        iterations: UInt32 = defaultIterations,
        chunkSize: Int = defaultChunkSize
    ) throws {
        guard !passphrase.isEmpty else { throw EncryptedArchiveError.emptyPassphrase }
        guard chunkSize > 0, chunkSize <= maximumChunkSize, iterations > 0, iterations <= maximumIterations else {
            throw EncryptedArchiveError.fileError("the encryption settings are out of range")
        }

        let salt = randomBytes(saltLength)
        let noncePrefix = randomBytes(noncePrefixLength)
        var header = magic
        header.append(bigEndian(iterations))
        header.append(salt)
        header.append(noncePrefix)
        header.append(bigEndian(UInt32(chunkSize)))
        let key = try deriveKey(passphrase: passphrase, salt: salt, iterations: iterations)

        do {
            let input = try FileHandle(forReadingFrom: source)
            defer { try? input.close() }
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            guard FileManager.default.createFile(atPath: destination.path, contents: nil) else {
                throw EncryptedArchiveError.fileError("the encrypted file could not be created")
            }
            let output = try FileHandle(forWritingTo: destination)
            defer { try? output.close() }
            try output.write(contentsOf: header)

            // Read one chunk ahead, so the last chunk is known when sealed.
            var counter: UInt32 = 0
            var current = try input.read(upToCount: chunkSize) ?? Data()
            while true {
                let next = try input.read(upToCount: chunkSize) ?? Data()
                let isLast = next.isEmpty
                let nonce = try AES.GCM.Nonce(data: nonceBytes(prefix: noncePrefix, counter: counter, isLast: isLast))
                let sealed = try AES.GCM.seal(current, using: key, nonce: nonce, authenticating: header)
                try output.write(contentsOf: sealed.ciphertext)
                try output.write(contentsOf: sealed.tag)
                if isLast { break }
                guard counter < UInt32.max else {
                    throw EncryptedArchiveError.fileError("the file is too large to encrypt")
                }
                counter += 1
                current = next
            }
        } catch let error as EncryptedArchiveError {
            try? FileManager.default.removeItem(at: destination)
            throw error
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw EncryptedArchiveError.fileError(error.localizedDescription)
        }
    }

    // MARK: Decrypt

    /// Decrypts `source` into a new file at `destination`. Nothing is left
    /// at `destination` unless every chunk verified.
    static func decrypt(fileAt source: URL, to destination: URL, passphrase: String) throws {
        guard !passphrase.isEmpty else { throw EncryptedArchiveError.emptyPassphrase }
        do {
            let input = try FileHandle(forReadingFrom: source)
            defer { try? input.close() }
            let header = try input.read(upToCount: headerLength) ?? Data()
            guard header.count >= magic.count, header.prefix(magic.count).dropLast() == magic.dropLast() else {
                throw EncryptedArchiveError.notEncrypted
            }
            guard header.prefix(magic.count) == magic else { throw EncryptedArchiveError.unsupportedVersion }
            guard header.count == headerLength else { throw EncryptedArchiveError.damaged }

            var offset = magic.count
            let iterations = readUInt32(header, at: offset); offset += 4
            let salt = header.subdata(in: (header.startIndex + offset)..<(header.startIndex + offset + saltLength)); offset += saltLength
            let noncePrefix = header.subdata(in: (header.startIndex + offset)..<(header.startIndex + offset + noncePrefixLength)); offset += noncePrefixLength
            let chunkSize = Int(readUInt32(header, at: offset))
            guard iterations > 0, iterations <= maximumIterations, chunkSize > 0, chunkSize <= maximumChunkSize else {
                throw EncryptedArchiveError.damaged
            }
            let key = try deriveKey(passphrase: passphrase, salt: salt, iterations: iterations)

            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            guard FileManager.default.createFile(atPath: destination.path, contents: nil) else {
                throw EncryptedArchiveError.fileError("the decrypted file could not be created")
            }
            let output = try FileHandle(forWritingTo: destination)
            defer { try? output.close() }

            let sealedSize = chunkSize + tagLength
            var counter: UInt32 = 0
            var current = try input.read(upToCount: sealedSize) ?? Data()
            while true {
                let next = try input.read(upToCount: sealedSize) ?? Data()
                let isLast = next.isEmpty
                guard current.count >= tagLength else {
                    throw counter == 0 ? EncryptedArchiveError.wrongPassphraseOrDamaged : EncryptedArchiveError.damaged
                }
                let nonce = try AES.GCM.Nonce(data: nonceBytes(prefix: noncePrefix, counter: counter, isLast: isLast))
                let box = try AES.GCM.SealedBox(
                    nonce: nonce,
                    ciphertext: current.dropLast(tagLength),
                    tag: current.suffix(tagLength)
                )
                let plain: Data
                do {
                    plain = try AES.GCM.open(box, using: key, authenticating: header)
                } catch {
                    // The first chunk failing is almost always the passphrase.
                    throw counter == 0 ? EncryptedArchiveError.wrongPassphraseOrDamaged : EncryptedArchiveError.damaged
                }
                try output.write(contentsOf: plain)
                if isLast { break }
                guard counter < UInt32.max else { throw EncryptedArchiveError.damaged }
                counter += 1
                current = next
            }
        } catch let error as EncryptedArchiveError {
            try? FileManager.default.removeItem(at: destination)
            throw error
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw EncryptedArchiveError.fileError(error.localizedDescription)
        }
    }

    // MARK: Pieces

    /// PBKDF2-HMAC-SHA256, 32-byte key.
    static func deriveKey(passphrase: String, salt: Data, iterations: UInt32) throws -> SymmetricKey {
        // NFC, so the same passphrase typed on another keyboard or Mac
        // gives the same bytes.
        let password = Array(passphrase.precomposedStringWithCanonicalMapping.utf8)
        var derived = [UInt8](repeating: 0, count: 32)
        let status = salt.withUnsafeBytes { (saltBytes: UnsafeRawBufferPointer) -> Int32 in
            password.withUnsafeBufferPointer { passwordBytes in
                passwordBytes.withMemoryRebound(to: CChar.self) { passwordChars in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordChars.baseAddress, passwordChars.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        iterations,
                        &derived, derived.count
                    )
                }
            }
        }
        guard status == kCCSuccess else { throw EncryptedArchiveError.keyDerivationFailed }
        return SymmetricKey(data: derived)
    }

    static func nonceBytes(prefix: Data, counter: UInt32, isLast: Bool) -> Data {
        var nonce = prefix
        nonce.append(bigEndian(counter))
        nonce.append(isLast ? 1 : 0)
        return nonce
    }

    private static func randomBytes(_ count: Int) -> Data {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
    }

    private static func bigEndian(_ value: UInt32) -> Data {
        Data([UInt8(value >> 24), UInt8((value >> 16) & 0xFF), UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF)])
    }

    private static func readUInt32(_ data: Data, at offset: Int) -> UInt32 {
        let start = data.startIndex + offset
        return UInt32(data[start]) << 24 | UInt32(data[start + 1]) << 16 | UInt32(data[start + 2]) << 8 | UInt32(data[start + 3])
    }
}
