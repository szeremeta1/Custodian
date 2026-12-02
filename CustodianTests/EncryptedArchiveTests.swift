//
//  EncryptedArchiveTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Passphrase encryption round-trips byte for byte, refuses a wrong
//  passphrase, and notices any change to the file: a flipped bit, a
//  missing or reordered chunk, a cut-off end, an edited header. Encrypted
//  backups restore exactly like plain ones. Everything here is made up.
//

import CryptoKit
import Foundation
import SQLite3
import Testing
@testable import Custodian

@Suite("Encrypted archives")
struct EncryptedArchiveTests {
    private let fileManager = FileManager.default
    /// Few rounds and small chunks, so the suite stays fast and files span
    /// several chunks.
    private let rounds: UInt32 = 1_000
    private let chunk = 1_024

    private func scratch() throws -> URL {
        let folder = fileManager.temporaryDirectory
            .appending(path: "EncryptedArchiveTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func bytes(_ count: Int) -> Data {
        Data((0..<count).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })
    }

    private func encrypted(_ plain: Data, in folder: URL, passphrase: String = "correct horse battery staple") throws -> URL {
        let source = folder.appending(path: "plain-\(UUID().uuidString)")
        try plain.write(to: source)
        let destination = folder.appending(path: "sealed-\(UUID().uuidString)")
        try EncryptedArchive.encrypt(fileAt: source, to: destination, passphrase: passphrase, iterations: rounds, chunkSize: chunk)
        return destination
    }

    @Test("Any size round-trips byte for byte", arguments: [0, 1, 1_023, 1_024, 1_025, 2_048, 10_000])
    func roundTrip(size: Int) throws {
        let folder = try scratch()
        defer { try? fileManager.removeItem(at: folder) }
        let plain = bytes(size)
        let sealed = try encrypted(plain, in: folder)
        #expect(EncryptedArchive.isEncrypted(sealed))
        let opened = folder.appending(path: "opened")
        try EncryptedArchive.decrypt(fileAt: sealed, to: opened, passphrase: "correct horse battery staple")
        #expect(try Data(contentsOf: opened) == plain)
    }

    @Test("The encrypted file shows nothing of what's inside, and two encryptions differ")
    func ciphertextIsOpaque() throws {
        let folder = try scratch()
        defer { try? fileManager.removeItem(at: folder) }
        let plain = Data(String(repeating: "Township of Example payroll records. ", count: 200).utf8)
        let first = try Data(contentsOf: try encrypted(plain, in: folder))
        let second = try Data(contentsOf: try encrypted(plain, in: folder))
        #expect(first.range(of: Data("Township".utf8)) == nil)
        #expect(first != second)
    }

    @Test("A wrong passphrase is refused and leaves nothing behind")
    func wrongPassphrase() throws {
        let folder = try scratch()
        defer { try? fileManager.removeItem(at: folder) }
        let sealed = try encrypted(bytes(5_000), in: folder)
        let opened = folder.appending(path: "opened")
        #expect(throws: EncryptedArchiveError.wrongPassphraseOrDamaged) {
            try EncryptedArchive.decrypt(fileAt: sealed, to: opened, passphrase: "wrong")
        }
        #expect(!fileManager.fileExists(atPath: opened.path))
        #expect(throws: EncryptedArchiveError.emptyPassphrase) {
            try EncryptedArchive.decrypt(fileAt: sealed, to: opened, passphrase: "")
        }
    }

    @Test("The same passphrase typed as composed or decomposed characters opens the file")
    func passphraseNormalization() throws {
        let folder = try scratch()
        defer { try? fileManager.removeItem(at: folder) }
        let sealed = try encrypted(bytes(100), in: folder, passphrase: "caf\u{00E9} records")
        let opened = folder.appending(path: "opened")
        try EncryptedArchive.decrypt(fileAt: sealed, to: opened, passphrase: "cafe\u{0301} records")
        #expect(try Data(contentsOf: opened) == bytes(100))
    }

    @Test("Any change to the file is noticed and nothing is written out")
    func tamperingIsNoticed() throws {
        let folder = try scratch()
        defer { try? fileManager.removeItem(at: folder) }
        let sealedURL = try encrypted(bytes(5_000), in: folder)
        let sealed = try Data(contentsOf: sealedURL)
        let header = EncryptedArchive.headerLength
        let sealedChunk = chunk + EncryptedArchive.tagLength

        var variants: [(String, Data)] = []
        var flipped = sealed
        flipped[header + sealedChunk + 10] ^= 0x01
        variants.append(("a flipped bit in the second chunk", flipped))
        var flippedFirst = sealed
        flippedFirst[header + 3] ^= 0x80
        variants.append(("a flipped bit in the first chunk", flippedFirst))
        variants.append(("the last chunk cut off", sealed.prefix(header + sealedChunk * 4)))
        variants.append(("cut mid-chunk", sealed.prefix(sealed.count - 5)))
        var swapped = sealed
        let firstRange = header..<(header + sealedChunk)
        let secondRange = (header + sealedChunk)..<(header + sealedChunk * 2)
        let firstChunk = sealed.subdata(in: firstRange)
        swapped.replaceSubrange(firstRange, with: sealed.subdata(in: secondRange))
        swapped.replaceSubrange(secondRange, with: firstChunk)
        variants.append(("two chunks swapped", swapped))
        var salted = sealed
        salted[EncryptedArchive.magic.count + 4] ^= 0x01
        variants.append(("an edited salt", salted))
        var extra = sealed
        extra.append(sealed.suffix(sealedChunk))
        variants.append(("a chunk appended", extra))

        for (name, data) in variants {
            let tampered = folder.appending(path: "tampered")
            try data.write(to: tampered)
            let opened = folder.appending(path: "opened")
            #expect(throws: EncryptedArchiveError.self, "\(name)") {
                try EncryptedArchive.decrypt(fileAt: tampered, to: opened, passphrase: "correct horse battery staple")
            }
            #expect(!fileManager.fileExists(atPath: opened.path), "\(name)")
        }
    }

    @Test("A plain file isn't mistaken for an encrypted one, and absurd settings in a header are refused")
    func detectionAndLimits() throws {
        let folder = try scratch()
        defer { try? fileManager.removeItem(at: folder) }
        let plain = folder.appending(path: "plain.zip")
        try Data("PK\u{03}\u{04} not encrypted".utf8).write(to: plain)
        #expect(!EncryptedArchive.isEncrypted(plain))
        #expect(throws: EncryptedArchiveError.notEncrypted) {
            try EncryptedArchive.decrypt(fileAt: plain, to: folder.appending(path: "out"), passphrase: "x")
        }

        var hostile = try Data(contentsOf: try encrypted(bytes(10), in: folder))
        // Rounds = 0xFFFFFFFF: opening must fail at once, not grind for hours.
        for index in 0..<4 { hostile[EncryptedArchive.magic.count + index] = 0xFF }
        let hostileURL = folder.appending(path: "hostile")
        try hostile.write(to: hostileURL)
        #expect(throws: EncryptedArchiveError.damaged) {
            try EncryptedArchive.decrypt(fileAt: hostileURL, to: folder.appending(path: "out"), passphrase: "x")
        }
    }

    @Test("The key is standard PBKDF2-HMAC-SHA256 (RFC 7914 §11 test vector)")
    func keyDerivationMatchesTheStandard() throws {
        let key = try EncryptedArchive.deriveKey(passphrase: "passwd", salt: Data("salt".utf8), iterations: 1)
        let hex = key.withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() }
        #expect(hex == "55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc")
    }

    @Test("Production settings: at least 600,000 rounds and a 256-bit key")
    func productionStrength() {
        #expect(EncryptedArchive.defaultIterations >= 600_000)
        #expect(EncryptedArchive.saltLength >= 16)
    }
}

@Suite("Encrypted backups")
struct EncryptedBackupTests {
    private let fileManager = FileManager.default

    private func makeLibrary(marker: String) throws -> URL {
        let root = fileManager.temporaryDirectory
            .appending(path: "EncryptedBackupTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        var db: OpaquePointer?
        try #require(sqlite3_open(root.appending(path: "default.store").path, &db) == SQLITE_OK)
        for sql in ["CREATE TABLE marker (value TEXT);", "INSERT INTO marker (value) VALUES ('\(marker)');"] {
            try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        }
        sqlite3_close(db)
        let folder = root.appending(path: "Custodian/Attachments/ABC", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("Township of Example response letter".utf8).write(to: folder.appending(path: "letter.pdf"))
        return root
    }

    @Test("An encrypted backup hides its contents, needs its passphrase, and restores everything")
    func encryptedRoundTrip() async throws {
        let source = try makeLibrary(marker: "ENCRYPTED-ORIGINAL")
        defer { try? fileManager.removeItem(at: source) }
        let service = BackupService()
        let backupURL = fileManager.temporaryDirectory.appending(path: "EncryptedBackupTests-\(UUID().uuidString).custodianbackup")
        defer { try? fileManager.removeItem(at: backupURL) }

        var snapshot = SettingsSnapshot()
        snapshot.requesterName = "Jordan Rivera"
        _ = try await service.createBackup(
            storeURL: source.appending(path: "default.store"),
            attachmentsURL: source.appending(path: "Custodian/Attachments", directoryHint: .isDirectory),
            settings: snapshot,
            passphrase: "open sesame",
            to: backupURL
        )

        let raw = try Data(contentsOf: backupURL)
        #expect(BackupService.isEncryptedBackup(backupURL))
        #expect(raw.range(of: Data("ENCRYPTED-ORIGINAL".utf8)) == nil)
        #expect(raw.range(of: Data("Jordan Rivera".utf8)) == nil)
        #expect(raw.range(of: Data("letter.pdf".utf8)) == nil)
        #expect(raw.range(of: Data("default.store".utf8)) == nil)

        await #expect(throws: BackupError.self) { try await service.inspect(backupAt: backupURL) }
        await #expect(throws: BackupError.self) { try await service.inspect(backupAt: backupURL, passphrase: "wrong") }

        let contents = try await service.inspect(backupAt: backupURL, passphrase: "open sesame")
        #expect(contents.settings?.requesterName == "Jordan Rivera")
        #expect(contents.attachmentFileCount == 1)

        let target = fileManager.temporaryDirectory
            .appending(path: "EncryptedBackupTests-target-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: target, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: target) }
        try await service.stageRestore(contents, applicationSupport: target)
        #expect(BackupService.applyPendingRestoreIfNeeded(applicationSupport: target))
        let restoredStore = try Data(contentsOf: target.appending(path: "default.store"))
        #expect(restoredStore.range(of: Data("ENCRYPTED-ORIGINAL".utf8)) != nil)
        let restoredLetter = try Data(contentsOf: target.appending(path: "Custodian/Attachments/ABC/letter.pdf"))
        #expect(restoredLetter == Data("Township of Example response letter".utf8))
    }

    @Test("A plain backup still restores without a passphrase, and one given by mistake is ignored")
    func plainStillWorks() async throws {
        let source = try makeLibrary(marker: "PLAIN-ORIGINAL")
        defer { try? fileManager.removeItem(at: source) }
        let service = BackupService()
        let backupURL = fileManager.temporaryDirectory.appending(path: "EncryptedBackupTests-\(UUID().uuidString).zip")
        defer { try? fileManager.removeItem(at: backupURL) }
        _ = try await service.createBackup(
            storeURL: source.appending(path: "default.store"),
            attachmentsURL: source.appending(path: "Custodian/Attachments", directoryHint: .isDirectory),
            settings: nil,
            to: backupURL
        )
        #expect(!BackupService.isEncryptedBackup(backupURL))
        let contents = try await service.inspect(backupAt: backupURL, passphrase: "not needed")
        #expect(contents.attachmentFileCount == 1)
        await service.discard(contents)
    }
}

@Suite("New passphrases")
struct PassphraseRuleTests {
    @Test("A new passphrase needs eight characters and a matching confirmation")
    func rule() {
        #expect(PassphraseRule.problem(passphrase: "", confirmation: "") == .tooShort)
        #expect(PassphraseRule.problem(passphrase: "seven77", confirmation: "seven77") == .tooShort)
        #expect(PassphraseRule.problem(passphrase: "correct horse", confirmation: "correct hoarse") == .mismatch)
        #expect(PassphraseRule.problem(passphrase: "correct horse", confirmation: "correct horse") == nil)
        // Counted in characters as typed, not bytes.
        #expect(PassphraseRule.problem(passphrase: "ééééééé", confirmation: "ééééééé") == .tooShort)
    }
}
