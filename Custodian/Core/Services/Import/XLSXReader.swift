//
//  XLSXReader.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Reads the first worksheet of an Excel workbook (.xlsx) into rows of
//  text, with ZipReader and XMLParser only. An .xlsx is a ZIP of XML
//  parts: the workbook lists sheets, sharedStrings.xml holds the text,
//  styles.xml says which number cells are dates, and each sheet holds
//  cells by reference ("C7"). Dates come out as yyyy-MM-dd, which
//  `ImportService.parseDate` reads without ambiguity.
//

import Foundation

nonisolated enum XLSXReaderError: Error, LocalizedError {
    case notAWorkbook
    case noSheets

    var errorDescription: String? {
        switch self {
        case .notAWorkbook: "The file isn't an Excel workbook (.xlsx). Older .xls files need to be saved as .xlsx or CSV first."
        case .noSheets: "The workbook has no worksheets."
        }
    }
}

nonisolated enum XLSXReader {
    /// The first worksheet's cells, row by row. Blank rows are dropped and
    /// ragged rows are padded to the widest row.
    static func rows(of data: Data) throws -> [[String]] {
        let zip: ZipReader
        do { zip = try ZipReader(data: data) } catch { throw XLSXReaderError.notAWorkbook }
        guard zip.entry(named: "[Content_Types].xml") != nil else { throw XLSXReaderError.notAWorkbook }

        let sheetPath = try firstSheetPath(in: zip)
        let sharedStrings = try zip.entry(named: "xl/sharedStrings.xml").map {
            SharedStringsParser.parse(try zip.contents(of: $0))
        } ?? []
        let dateStyles = try zip.entry(named: "xl/styles.xml").map {
            StylesParser.dateStyleIndexes(try zip.contents(of: $0))
        } ?? []
        let date1904 = try zip.entry(named: "xl/workbook.xml").map {
            String(decoding: try zip.contents(of: $0), as: UTF8.self).contains("date1904=\"1\"")
                || String(decoding: try zip.contents(of: $0), as: UTF8.self).contains("date1904=\"true\"")
        } ?? false

        guard let sheet = zip.entry(named: sheetPath) else { throw XLSXReaderError.noSheets }
        let cells = SheetParser.parse(
            try zip.contents(of: sheet),
            sharedStrings: sharedStrings,
            dateStyles: dateStyles,
            date1904: date1904
        )
        return cells
    }

    /// The path of the workbook's first sheet, via workbook.xml and its
    /// relationships; falls back to the conventional sheet1.xml.
    private static func firstSheetPath(in zip: ZipReader) throws -> String {
        let fallback = "xl/worksheets/sheet1.xml"
        guard let workbook = zip.entry(named: "xl/workbook.xml"),
              let relationships = zip.entry(named: "xl/_rels/workbook.xml.rels") else {
            if zip.entry(named: fallback) != nil { return fallback }
            throw XLSXReaderError.noSheets
        }
        let firstSheetID = AttributeCollector.first(element: "sheet", attribute: "r:id", in: try zip.contents(of: workbook))
        let targets = AttributeCollector.all(element: "Relationship", attributes: ["Id", "Target"], in: try zip.contents(of: relationships))
        guard let firstSheetID,
              let target = targets.first(where: { $0["Id"] == firstSheetID })?["Target"] else {
            if zip.entry(named: fallback) != nil { return fallback }
            throw XLSXReaderError.noSheets
        }
        if target.hasPrefix("/") { return String(target.dropFirst()) }
        return "xl/" + target
    }

    /// Excel serial day number → yyyy-MM-dd (the 1900 system counts the
    /// fictional 29 Feb 1900, which the 1899-12-30 epoch absorbs).
    static func dateText(fromSerial serial: Double, date1904: Bool) -> String? {
        guard serial.isFinite, serial >= 0, serial < 2_958_466 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let epoch = date1904
            ? DateComponents(year: 1904, month: 1, day: 1)
            : DateComponents(year: 1899, month: 12, day: 30)
        guard let base = calendar.date(from: epoch),
              let date = calendar.date(byAdding: .day, value: Int(serial.rounded(.down)), to: base) else { return nil }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// "AB12" → 27 (zero-based column of a cell reference).
    static func columnIndex(ofReference reference: String) -> Int? {
        var index = 0
        var sawLetter = false
        for scalar in reference.unicodeScalars {
            let value = scalar.value
            guard (65...90).contains(value) || (97...122).contains(value) else { break }
            index = index * 26 + Int((value & ~0x20) - 64)
            sawLetter = true
        }
        return sawLetter ? index - 1 : nil
    }
}

// MARK: - Parsers

/// Collects attributes of matching elements.
private nonisolated final class AttributeCollector: NSObject, XMLParserDelegate {
    private let element: String
    private let attributes: [String]
    private var stopAfterFirst = false
    var found: [[String: String]] = []

    private init(element: String, attributes: [String]) {
        self.element = element
        self.attributes = attributes
    }

    static func first(element: String, attribute: String, in data: Data) -> String? {
        let collector = AttributeCollector(element: element, attributes: [attribute])
        collector.stopAfterFirst = true
        let parser = XMLParser(data: data)
        parser.delegate = collector
        parser.parse()
        return collector.found.first?[attribute]
    }

    static func all(element: String, attributes: [String], in data: Data) -> [[String: String]] {
        let collector = AttributeCollector(element: element, attributes: attributes)
        let parser = XMLParser(data: data)
        parser.delegate = collector
        parser.parse()
        return collector.found
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        guard elementName == element || elementName.hasSuffix(":" + element) else { return }
        var values: [String: String] = [:]
        for name in attributes {
            // Prefixed attributes ("r:id") may arrive under any prefix.
            let local = name.split(separator: ":").last.map(String.init) ?? name
            if let value = attributeDict[name] ?? attributeDict.first(where: { $0.key.hasSuffix(":" + local) })?.value {
                values[name] = value
            }
        }
        found.append(values)
        if stopAfterFirst { parser.abortParsing() }
    }
}

/// sharedStrings.xml: <si> items, each plain <t> or rich-text runs <r><t>.
private nonisolated final class SharedStringsParser: NSObject, XMLParserDelegate {
    private var strings: [String] = []
    private var current = ""
    private var inItem = false
    private var inText = false
    private var inPhonetic = false

    static func parse(_ data: Data) -> [String] {
        let delegate = SharedStringsParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.strings
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        switch elementName {
        case "si": inItem = true; current = ""
        case "t": inText = inItem && !inPhonetic
        case "rPh": inPhonetic = true
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inText { current += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName {
        case "si": strings.append(current); inItem = false
        case "t": inText = false
        case "rPh": inPhonetic = false
        default: break
        }
    }
}

/// styles.xml: which cellXfs indexes format their number as a date.
private nonisolated final class StylesParser: NSObject, XMLParserDelegate {
    /// Built-in number formats that are dates or times.
    private static let builtInDateFormats: Set<Int> = Set(14...22).union(45...47).union([27, 30, 36, 50, 57])
    private var customDateFormats = Set<Int>()
    private var inCellXfs = false
    private var xfIndex = 0
    private var dateIndexes = Set<Int>()

    static func dateStyleIndexes(_ data: Data) -> Set<Int> {
        let delegate = StylesParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.dateIndexes
    }

    /// A custom format code is a date when it has d/m/y outside quotes
    /// and brackets (so "[Red]0.00" and "\"days\" 0" aren't).
    static func isDateFormat(_ code: String) -> Bool {
        var inQuote = false
        var inBracket = false
        for character in code.lowercased() {
            switch character {
            case "\"": inQuote.toggle()
            case "[": inBracket = true
            case "]": inBracket = false
            case "d", "y", "m":
                if !inQuote && !inBracket { return true }
            default: continue
            }
        }
        return false
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        switch elementName {
        case "numFmt":
            if let id = attributeDict["numFmtId"].flatMap(Int.init), let code = attributeDict["formatCode"],
               Self.isDateFormat(code) {
                customDateFormats.insert(id)
            }
        case "cellXfs":
            inCellXfs = true
            xfIndex = 0
        case "xf" where inCellXfs:
            let format = attributeDict["numFmtId"].flatMap(Int.init) ?? 0
            if Self.builtInDateFormats.contains(format) || customDateFormats.contains(format) {
                dateIndexes.insert(xfIndex)
            }
            xfIndex += 1
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "cellXfs" { inCellXfs = false }
    }
}

/// A worksheet: <row><c r="B2" t="s" s="3"><v>4</v></c>…
private nonisolated final class SheetParser: NSObject, XMLParserDelegate {
    private let sharedStrings: [String]
    private let dateStyles: Set<Int>
    private let date1904: Bool

    private var rows: [[String]] = []
    private var row: [Int: String] = [:]
    private var nextColumn = 0
    private var cellColumn = 0
    private var cellType = ""
    private var cellStyle = 0
    private var value = ""
    private var capturing = false

    private init(sharedStrings: [String], dateStyles: Set<Int>, date1904: Bool) {
        self.sharedStrings = sharedStrings
        self.dateStyles = dateStyles
        self.date1904 = date1904
    }

    static func parse(_ data: Data, sharedStrings: [String], dateStyles: Set<Int>, date1904: Bool) -> [[String]] {
        let delegate = SheetParser(sharedStrings: sharedStrings, dateStyles: dateStyles, date1904: date1904)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        let width = delegate.rows.map(\.count).max() ?? 0
        return delegate.rows.map { $0 + Array(repeating: "", count: width - $0.count) }
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        switch elementName {
        case "row":
            row = [:]
            nextColumn = 0
        case "c":
            cellColumn = attributeDict["r"].flatMap(XLSXReader.columnIndex(ofReference:)) ?? nextColumn
            cellType = attributeDict["t"] ?? ""
            cellStyle = attributeDict["s"].flatMap(Int.init) ?? 0
            value = ""
        case "v", "t":
            capturing = true
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if capturing { value += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName {
        case "v", "t":
            capturing = false
        case "c":
            row[cellColumn] = text(of: value)
            nextColumn = cellColumn + 1
        case "row":
            let width = (row.keys.max() ?? -1) + 1
            let cells = (0..<width).map { row[$0] ?? "" }
            if cells.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                rows.append(cells)
            }
        default:
            break
        }
    }

    private func text(of raw: String) -> String {
        switch cellType {
        case "s":
            return Int(raw).flatMap { sharedStrings.indices.contains($0) ? sharedStrings[$0] : nil } ?? ""
        case "b":
            return raw == "1" ? "TRUE" : "FALSE"
        case "inlineStr", "str", "e":
            return raw
        default:
            guard let number = Double(raw) else { return raw }
            if dateStyles.contains(cellStyle), let date = XLSXReader.dateText(fromSerial: number, date1904: date1904) {
                return date
            }
            // Whole numbers without ".0"; others as written.
            if number == number.rounded(), abs(number) < 1e15 { return String(Int64(number)) }
            return raw
        }
    }
}
