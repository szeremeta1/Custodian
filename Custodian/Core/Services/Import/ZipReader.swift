//
//  ZipReader.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Reads ZIP archives (and the ZIP container inside .xlsx files) with
//  Apple's Compression framework: no third-party code and no child
//  process. Supports the two methods real archives use, stored (0) and
//  deflate (8); entries with anything else, or encrypted entries, are
//  listed but can't be read. Entries are inflated one at a time, so
//  memory stays bounded by the largest single entry.
//

import Compression
import Foundation

nonisolated struct ZipEntry: Sendable, Hashable {
    /// The path inside the archive, with "/" separators.
    var path: String
    var compressedSize: Int
    var uncompressedSize: Int
    var method: UInt16
    var isEncrypted: Bool
    var modifiedAt: Date?
    /// Offset of the entry's local header in the archive.
    var localHeaderOffset: Int

    var isDirectory: Bool { path.hasSuffix("/") }
    var fileName: String { (path as NSString).lastPathComponent }
}

nonisolated enum ZipReaderError: Error, LocalizedError, Equatable {
    case notAZip
    case unsupported(String)
    case corrupt(String)

    var errorDescription: String? {
        switch self {
        case .notAZip: "The file isn't a ZIP archive."
        case .unsupported(let name): "“\(name)” is compressed in a way Custodian can't read, or is password protected."
        case .corrupt(let name): "“\(name)” is damaged inside the archive."
        }
    }
}

nonisolated struct ZipReader: Sendable {
    let data: Data
    let entries: [ZipEntry]

    /// Largest entry inflated in memory (1 GB): a guard against zip bombs.
    static let maximumEntrySize = 1 << 30

    init(data: Data) throws {
        self.data = data
        self.entries = try Self.readCentralDirectory(data)
    }

    init(url: URL) throws {
        try self.init(data: Data(contentsOf: url, options: .mappedIfSafe))
    }

    func entry(named path: String) -> ZipEntry? {
        entries.first { $0.path == path }
    }

    /// The entry's uncompressed bytes.
    func contents(of entry: ZipEntry) throws -> Data {
        guard !entry.isEncrypted, entry.method == 0 || entry.method == 8 else {
            throw ZipReaderError.unsupported(entry.path)
        }
        guard entry.uncompressedSize <= Self.maximumEntrySize else { throw ZipReaderError.unsupported(entry.path) }
        let offset = entry.localHeaderOffset
        guard offset >= 0, offset <= data.count - 30, data.uint32(at: offset) == 0x0403_4B50 else {
            throw ZipReaderError.corrupt(entry.path)
        }
        let nameLength = Int(data.uint16(at: offset + 26))
        let extraLength = Int(data.uint16(at: offset + 28))
        let start = offset + 30 + nameLength + extraLength
        // Subtract, never add: a crafted size near Int.max must not overflow.
        guard entry.compressedSize >= 0, start <= data.count,
              entry.compressedSize <= data.count - start else { throw ZipReaderError.corrupt(entry.path) }
        let compressed = data.subdata(in: start..<(start + entry.compressedSize))
        if entry.method == 0 { return compressed }
        return try Self.inflate(compressed, expectedSize: entry.uncompressedSize, name: entry.path)
    }

    // MARK: Central directory

    private static func readCentralDirectory(_ data: Data) throws -> [ZipEntry] {
        // The end-of-central-directory record sits in the last 64 KB + 22 bytes.
        guard data.count >= 22 else { throw ZipReaderError.notAZip }
        var eocd = -1
        let lowest = max(0, data.count - 65_557)
        var index = data.count - 22
        while index >= lowest {
            if data.uint32(at: index) == 0x0605_4B50 { eocd = index; break }
            index -= 1
        }
        guard eocd >= 0 else { throw ZipReaderError.notAZip }
        var count = Int(data.uint16(at: eocd + 10))
        var directoryOffset = Int(data.uint32(at: eocd + 16))

        // ZIP64: the counts and offset live in a second record.
        if count == 0xFFFF || directoryOffset == 0xFFFF_FFFF, eocd >= 20,
           data.uint32(at: eocd - 20) == 0x0706_4B50 {
            let zip64Offset = data.offset64(at: eocd - 12)
            if zip64Offset <= data.count - 56, data.uint32(at: zip64Offset) == 0x0606_4B50 {
                count = data.offset64(at: zip64Offset + 32)
                directoryOffset = data.offset64(at: zip64Offset + 48)
            }
        }

        // Every entry takes at least 46 bytes of directory, so a count the
        // file can't hold is a damaged or hostile archive.
        guard count <= data.count / 46 else { throw ZipReaderError.notAZip }
        var entries: [ZipEntry] = []
        var cursor = directoryOffset
        for _ in 0..<count {
            guard cursor >= 0, cursor <= data.count - 46, data.uint32(at: cursor) == 0x0201_4B50 else {
                throw ZipReaderError.notAZip
            }
            let flags = data.uint16(at: cursor + 8)
            let method = data.uint16(at: cursor + 10)
            let time = data.uint16(at: cursor + 12)
            let date = data.uint16(at: cursor + 14)
            var compressedSize = Int(data.uint32(at: cursor + 20))
            var uncompressedSize = Int(data.uint32(at: cursor + 24))
            let nameLength = Int(data.uint16(at: cursor + 28))
            let extraLength = Int(data.uint16(at: cursor + 30))
            let commentLength = Int(data.uint16(at: cursor + 32))
            var localOffset = Int(data.uint32(at: cursor + 42))
            let nameStart = cursor + 46
            guard nameStart + nameLength + extraLength <= data.count else { throw ZipReaderError.notAZip }
            let nameData = data.subdata(in: nameStart..<(nameStart + nameLength))
            // Bit 11: UTF-8 names. Older archives use the DOS code page;
            // Latin-1 is the closest Foundation decoding.
            let path = (flags & 0x0800 != 0 ? String(data: nameData, encoding: .utf8) : nil)
                ?? String(data: nameData, encoding: .utf8)
                ?? String(data: nameData, encoding: .isoLatin1) ?? ""

            // ZIP64 extended sizes, in the order the 32-bit fields overflowed.
            var extra = nameStart + nameLength
            let extraEnd = extra + extraLength
            while extra + 4 <= extraEnd {
                let id = data.uint16(at: extra)
                let size = Int(data.uint16(at: extra + 2))
                if id == 0x0001 {
                    var field = extra + 4
                    if uncompressedSize == 0xFFFF_FFFF, field + 8 <= extraEnd { uncompressedSize = data.offset64(at: field); field += 8 }
                    if compressedSize == 0xFFFF_FFFF, field + 8 <= extraEnd { compressedSize = data.offset64(at: field); field += 8 }
                    if localOffset == 0xFFFF_FFFF, field + 8 <= extraEnd { localOffset = data.offset64(at: field) }
                }
                extra += 4 + size
            }

            entries.append(ZipEntry(
                path: path,
                compressedSize: compressedSize,
                uncompressedSize: uncompressedSize,
                method: method,
                isEncrypted: flags & 0x0001 != 0,
                modifiedAt: dosDate(date: date, time: time),
                localHeaderOffset: localOffset
            ))
            cursor = nameStart + nameLength + extraLength + commentLength
        }
        return entries
    }

    private static func dosDate(date: UInt16, time: UInt16) -> Date? {
        var components = DateComponents()
        components.year = Int(date >> 9) + 1980
        components.month = Int((date >> 5) & 0x0F)
        components.day = Int(date & 0x1F)
        components.hour = Int(time >> 11)
        components.minute = Int((time >> 5) & 0x3F)
        components.second = Int(time & 0x1F) * 2
        guard let month = components.month, (1...12).contains(month),
              let day = components.day, (1...31).contains(day) else { return nil }
        return Calendar(identifier: .gregorian).date(from: components)
    }

    // MARK: Inflate

    /// Raw DEFLATE (what ZIP stores) through Compression's ZLIB decoder,
    /// which reads raw deflate streams without a zlib header.
    private static func inflate(_ compressed: Data, expectedSize: Int, name: String) throws -> Data {
        if expectedSize == 0 { return Data() }
        var output = Data(count: expectedSize)
        let written = output.withUnsafeMutableBytes { (destination: UnsafeMutableRawBufferPointer) -> Int in
            compressed.withUnsafeBytes { (source: UnsafeRawBufferPointer) -> Int in
                guard let destinationBase = destination.bindMemory(to: UInt8.self).baseAddress,
                      let sourceBase = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(
                    destinationBase, expectedSize,
                    sourceBase, compressed.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        guard written == expectedSize else { throw ZipReaderError.corrupt(name) }
        return output
    }
}

// MARK: - Little-endian reads

nonisolated extension Data {
    func uint16(at offset: Int) -> UInt16 {
        guard offset >= 0, offset + 2 <= count else { return 0 }
        let start = startIndex + offset
        return UInt16(self[start]) | UInt16(self[start + 1]) << 8
    }

    func uint32(at offset: Int) -> UInt32 {
        guard offset >= 0, offset + 4 <= count else { return 0 }
        return UInt32(uint16(at: offset)) | UInt32(uint16(at: offset + 2)) << 16
    }

    func uint64(at offset: Int) -> UInt64 {
        guard offset >= 0, offset + 8 <= count else { return 0 }
        return UInt64(uint32(at: offset)) | UInt64(uint32(at: offset + 4)) << 32
    }

    /// A 64-bit size or offset as an Int. A value too large for Int (no
    /// real archive has one) becomes Int.max, which every bounds check
    /// then rejects, instead of trapping the way `Int(_:)` does.
    func offset64(at offset: Int) -> Int {
        Int(clamping: uint64(at: offset))
    }
}
