//
//  PrintEngineTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The print engine: settings that persist and clamp, Bates numbering,
//  pagination (page counts, margins, repeated table headers), the page
//  furniture (banner, page X of Y, watermark, page IDs) read back out of
//  the finished PDF, stamping an existing PDF, and what each builder puts
//  in a case file. Every name, agency and number here is invented.
//

import AppKit
import Foundation
import PDFKit
import SwiftData
import Testing
@testable import Custodian

// MARK: - Settings

@Suite("Printing: settings")
@MainActor
struct PrintSettingsTests {
    @Test("Defaults hold nobody's personal details and add no markings")
    func defaults() {
        let profile = PrintProfile.standard
        #expect(profile.useRequesterIdentity)
        #expect([profile.senderName, profile.senderAddress, profile.senderPhone, profile.senderEmail].allSatisfy { $0.isEmpty })
        #expect(profile.logoData == nil)
        #expect(profile.bannerText == nil)
        #expect(!profile.watermarkEnabled)
        #expect(!profile.batesEnabled)
        #expect(profile.paper == .letter)
        #expect(profile.pageNumbers == .pageOfTotal)
        // Private by default: notes and tags stay off a printed case file, and notes are withheld if turned on.
        #expect(!profile.sections.notes)
        #expect(!profile.sections.internalTags)
        #expect(profile.redactPrivateNotes)
    }

    @Test("A profile survives a trip through JSON")
    func roundTrip() {
        var profile = PrintProfile()
        profile.headerText = "{{TITLE}}"
        profile.confidentiality = .privileged
        profile.watermarkEnabled = true
        profile.watermarkText = "COPY"
        profile.watermarkAngle = 30
        profile.batesEnabled = true
        profile.batesPrefix = "ABC-"
        profile.batesStart = 41
        profile.paper = .a4
        profile.fontFamily = .sans
        profile.sections.notes = true
        profile.logoData = Data([1, 2, 3])
        #expect(PrintProfile.decoded(from: profile.encoded()) == profile)
    }

    @Test("Stored JSON from another version keeps defaults for keys it lacks, and unreadable JSON gives defaults")
    func lenientDecoding() {
        let partial = PrintProfile.decoded(from: #"{"watermarkEnabled":true,"watermarkText":"DRAFT","sections":{"notes":true}}"#)
        #expect(partial.watermarkEnabled)
        #expect(partial.sections.notes)
        #expect(partial.sections.timeline)
        #expect(partial.paper == .letter)
        #expect(PrintProfile.decoded(from: "not json") == .standard)
        #expect(PrintProfile.decoded(from: "") == .standard)
    }

    @Test("Out-of-range numbers are brought back into range")
    func clamping() {
        var profile = PrintProfile()
        profile.marginInches = 9
        profile.fontSize = 2
        profile.watermarkOpacity = 4
        profile.watermarkAngle = -20
        profile.batesDigits = 99
        profile.batesStart = -5
        let clamped = profile.clamped
        #expect(clamped.marginInches == PrintProfile.marginRange.upperBound)
        #expect(clamped.fontSize == PrintProfile.fontSizeRange.lowerBound)
        #expect(clamped.watermarkOpacity == PrintProfile.opacityRange.upperBound)
        #expect(clamped.watermarkAngle == 0)
        #expect(clamped.batesDigits == PrintProfile.batesDigitRange.upperBound)
        #expect(clamped.batesStart == 0)
    }

    @Test("AppSettings keeps the profile between launches")
    func persists() throws {
        let suite = "PrintSettingsTests-\(UUID().uuidString)"
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let settings = AppSettings(store: store)
        #expect(settings.printProfile == .standard)
        var profile = settings.printProfile
        profile.confidentiality = .workProduct
        profile.batesEnabled = true
        profile.batesStart = 250
        settings.printProfile = profile
        let reopened = AppSettings(store: store)
        #expect(reopened.printProfile.confidentiality == .workProduct)
        #expect(reopened.printProfile.batesStart == 250)
    }

    @Test("The sender block is the Requester settings unless the profile has its own")
    func identityResolution() {
        let requester = PrintIdentity(name: "Casey Sample", address: "1 Test Lane\nTown, ST 00000", phone: "555-0100", email: "casey@example.org")
        var profile = PrintProfile()
        #expect(PrintIdentity.resolved(profile: profile, requester: requester) == requester)
        profile.useRequesterIdentity = false
        profile.senderName = "Records Desk"
        let own = PrintIdentity.resolved(profile: profile, requester: requester)
        #expect(own.name == "Records Desk")
        #expect(own.address.isEmpty)
        #expect(requester.lines == ["Casey Sample", "1 Test Lane", "Town, ST 00000", "555-0100  ·  casey@example.org"])
        #expect(PrintIdentity().isEmpty)
    }

    @Test("Confidentiality presets and a custom banner")
    func confidentiality() {
        #expect(ConfidentialityPreset.none.text(custom: "x") == nil)
        #expect(ConfidentialityPreset.confidential.text(custom: "") == "CONFIDENTIAL")
        #expect(ConfidentialityPreset.privileged.text(custom: "") == "PRIVILEGED & CONFIDENTIAL")
        #expect(ConfidentialityPreset.workProduct.text(custom: "") == "ATTORNEY WORK PRODUCT")
        #expect(ConfidentialityPreset.custom.text(custom: "  FOR OFFICE USE  ") == "FOR OFFICE USE")
        #expect(ConfidentialityPreset.custom.text(custom: "   ") == nil)
    }

    @Test("Header and footer tokens fill in, in any case")
    func tokens() {
        let info = PrintJobInfo(title: "Council minutes", reference: "R-7", agency: "Township of Example", name: "Casey", date: Date(timeIntervalSince1970: 1_800_000_000))
        let text = PrintTokens.expand("{{title}} · {{Reference}} · {{AGENCY}} · {{NAME}} · {{PAGE}}/{{PAGES}}", info: info, page: 2, pageCount: 5)
        #expect(text == "Council minutes · R-7 · Township of Example · Casey · 2/5")
        #expect(PrintTokens.expand("no tokens", info: info, page: 1, pageCount: 1) == "no tokens")
        let blank = PrintJobInfo(title: "T", reference: "", agency: "", name: "Casey", date: .now)
        #expect(PrintTokens.expand("{{REFERENCE}} · {{NAME}}", info: blank, page: 1, pageCount: 1) == "Casey")
        #expect(PrintTokens.expand("{{REFERENCE}} · {{AGENCY}}", info: blank, page: 1, pageCount: 1) == "")
    }

    @Test("Date stamps in each style")
    func dateStyles() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 3, day: 9, hour: 12))!
        #expect(PrintDateStyle.iso.text(for: date, calendar: calendar) == "2026-03-09")
        #expect(PrintDateStyle.none.text(for: date) == nil)
        #expect(PrintDateStyle.long.text(for: date)?.contains("2026") == true)
    }

    @Test("Page numbers in each style")
    func pageNumberStyles() {
        #expect(PageNumberStyle.pageOfTotal.text(page: 2, total: 9) == "Page 2 of 9")
        #expect(PageNumberStyle.pageOnly.text(page: 2, total: 9) == "Page 2")
        #expect(PageNumberStyle.none.text(page: 2, total: 9) == nil)
    }

    @Test("Paper sizes, orientation and margins")
    func paper() {
        var profile = PrintProfile()
        #expect(profile.pageSize(landscape: false) == CGSize(width: 612, height: 792))
        #expect(profile.pageSize(landscape: true) == CGSize(width: 792, height: 612))
        profile.paper = .a4
        #expect(abs(profile.pageSize(landscape: false).width - 595.28) < 0.01)
        profile.marginInches = 1.25
        #expect(profile.margin == 90)
    }
}

// MARK: - Bates

@Suite("Printing: Bates numbering")
struct BatesNumberingTests {
    @Test("Numbers are the prefix and a zero-padded count")
    func format() {
        let bates = BatesNumbering(prefix: "REQ-", start: 1, digits: 6)
        #expect(bates.id(forPage: 0) == "REQ-000001")
        #expect(bates.id(forPage: 41) == "REQ-000042")
    }

    @Test("A start number other than one, and a number wider than the digits")
    func startAndOverflow() {
        let bates = BatesNumbering(prefix: "X", start: 998, digits: 3)
        #expect(bates.id(forPage: 0) == "X998")
        #expect(bates.id(forPage: 2) == "X1000")
    }

    @Test("A range, and where the next job starts")
    func range() {
        let bates = BatesNumbering(prefix: "A-", start: 10, digits: 4)
        #expect(bates.rangeText(pageCount: 3) == "A-0010 – A-0012")
        #expect(bates.rangeText(pageCount: 1) == "A-0010")
        #expect(bates.rangeText(pageCount: 0) == nil)
        #expect(bates.nextStart(afterPages: 3) == 13)
    }

    @Test("Nothing is numbered unless the profile turns it on")
    func offByDefault() {
        #expect(BatesNumbering(profile: PrintProfile()) == nil)
        var profile = PrintProfile()
        profile.batesEnabled = true
        profile.batesPrefix = "Q"
        profile.batesStart = 5
        #expect(BatesNumbering(profile: profile)?.id(forPage: 1) == "Q000006")
    }
}

// MARK: - Pagination and rendering

@Suite("Printing: pagination and drawing")
@MainActor
struct PrintRenderingTests {
    static let paragraph = "This request seeks all correspondence, reports and records concerning the matter, including emails, memoranda and meeting minutes. "
    static let identity = PrintIdentity(name: "Casey Sample", address: "1 Test Lane\nTown, ST 00000", phone: "555-0100", email: "casey@example.org")

    static func longLetter(_ paragraphs: Int = 40) -> PrintDocument {
        let body = (1...paragraphs).map { "Paragraph \($0). " + paragraph }.joined(separator: "\n\n")
        return LetterPrintBuilder.document(title: "Long letter", body: body)
    }

    static func pdf(_ output: PrintOutput?) throws -> PDFDocument {
        let output = try #require(output)
        return try #require(PDFDocument(data: output.data))
    }

    @Test("A short letter is one page, a long one is many, and the PDF has what the layout has")
    func pageCounts() throws {
        let short = LetterPrintBuilder.document(title: "Short", body: "Dear Custodian,\n\nPlease send the records.\n\nThank you.")
        let one = PrintPaginator.layout(short, profile: .standard, identity: Self.identity)
        #expect(one.pages.count == 1)
        let long = PrintPaginator.layout(Self.longLetter(), profile: .standard, identity: Self.identity)
        #expect(long.pages.count > 2)
        let pdf = try Self.pdf(PrintEngine.render(Self.longLetter(), profile: .standard, identity: Self.identity))
        #expect(pdf.pageCount == long.pages.count)
        #expect(pdf.string?.contains("Paragraph 40.") == true)
    }

    @Test("Nothing is set below the bottom margin or outside the side margins")
    func marginsHold() {
        for margin in [0.6, 1.0, 1.5] {
            var profile = PrintProfile()
            profile.marginInches = margin
            let layout = PrintPaginator.layout(Self.longLetter(), profile: profile, identity: Self.identity)
            let limit = layout.pageSize.height - layout.margin + 0.5
            for page in layout.pages {
                #expect(page.contentBottom <= limit, "margin \(margin)")
                for case .text(_, let rect) in page.ops {
                    #expect(rect.minX >= layout.margin - 0.5 && rect.maxX <= layout.pageSize.width - layout.margin + 0.5)
                }
            }
        }
    }

    @Test("Bigger margins and bigger type make more pages")
    func marginsAndFontChangePageCount() {
        let base = PrintPaginator.layout(Self.longLetter(), profile: .standard, identity: Self.identity).pages.count
        var wide = PrintProfile()
        wide.marginInches = 1.5
        wide.fontSize = 13
        #expect(PrintPaginator.layout(Self.longLetter(), profile: wide, identity: Self.identity).pages.count > base)
    }

    @Test("A4 and landscape change the page, not the text")
    func paperSizes() throws {
        var profile = PrintProfile()
        profile.paper = .a4
        let a4 = try Self.pdf(PrintEngine.render(Self.longLetter(10), profile: profile, identity: Self.identity))
        let size = try #require(a4.page(at: 0)).bounds(for: .mediaBox).size
        #expect(abs(size.width - 595.28) < 0.5 && abs(size.height - 841.89) < 0.5)
        var landscape = Self.longLetter(3)
        landscape.landscape = true
        let wide = try Self.pdf(PrintEngine.render(landscape, profile: .standard, identity: Self.identity))
        let wideSize = try #require(wide.page(at: 0)).bounds(for: .mediaBox).size
        #expect(wideSize.width > wideSize.height)
    }

    @Test("A table's header row repeats on every page it runs onto")
    func tableHeaderRepeats() throws {
        let rows = (1...120).map { ["Row \($0)", "Detail for row \($0)"] }
        let table = PrintTable(columns: [.init(title: "Number", weight: 1), .init(title: "Description", weight: 3)], rows: rows)
        let document = PrintDocument(kind: .caseFile, title: "Table", blocks: [.heading("Rows", level: 1), .table(table)], usesLetterhead: false)
        let pdf = try Self.pdf(PrintEngine.render(document, profile: .standard, identity: PrintIdentity()))
        #expect(pdf.pageCount > 2)
        for index in 0..<pdf.pageCount {
            #expect((pdf.page(at: index)?.string ?? "").contains("Description"), "page \(index + 1)")
        }
        #expect(pdf.string?.contains("Row 120") == true)
    }

    @Test("The letterhead prints on the first page only, with the sender's details")
    func letterheadFirstPageOnly() throws {
        let pdf = try Self.pdf(PrintEngine.render(Self.longLetter(), profile: .standard, identity: Self.identity))
        #expect(try #require(pdf.page(at: 0)).string?.contains("Casey Sample") == true)
        #expect(try #require(pdf.page(at: 0)).string?.contains("casey@example.org") == true)
        #expect(try #require(pdf.page(at: 1)).string?.contains("Casey Sample") != true)
        var off = PrintProfile()
        off.showLetterhead = false
        let plain = try Self.pdf(PrintEngine.render(Self.longLetter(), profile: off, identity: Self.identity))
        #expect(plain.page(at: 0)?.string?.contains("Casey Sample") != true)
    }

    @Test("A logo is drawn in the letterhead and scaled down to a letterhead's size")
    func logo() throws {
        let image = NSImage(size: NSSize(width: 1600, height: 800), flipped: false) { rect in
            NSColor.systemBlue.setFill(); rect.fill(); return true
        }
        let tiff = try #require(image.tiffRepresentation)
        let png = try #require(PrintLogo.normalized(tiff))
        let scaled = try #require(PrintLogo.cgImage(from: png))
        #expect(scaled.height <= Int(PrintLogo.maxPixelHeight))
        #expect(scaled.width == scaled.height * 2)
        #expect(PrintLogo.normalized(Data("not an image".utf8)) == nil)
        var profile = PrintProfile()
        profile.logoData = png
        let layout = PrintPaginator.layout(Self.longLetter(2), profile: profile, identity: Self.identity)
        let images = layout.pages[0].ops.filter { if case .image = $0 { true } else { false } }
        #expect(images.count == 1)
    }

    @Test("Page X of Y is the real page and the real total on every page")
    func pageNumbers() throws {
        let pdf = try Self.pdf(PrintEngine.render(Self.longLetter(), profile: .standard, identity: Self.identity))
        let total = pdf.pageCount
        for index in 0..<total {
            #expect(pdf.page(at: index)?.string?.contains("Page \(index + 1) of \(total)") == true)
        }
    }

    @Test("A one-page printout carries no page number unless asked")
    func singlePageNumber() throws {
        let doc = LetterPrintBuilder.document(title: "One", body: "Hello")
        #expect(try Self.pdf(PrintEngine.render(doc, profile: .standard, identity: Self.identity)).string?.contains("Page 1") != true)
        var profile = PrintProfile()
        profile.hidePageNumberOnSinglePage = false
        #expect(try Self.pdf(PrintEngine.render(doc, profile: profile, identity: Self.identity)).string?.contains("Page 1 of 1") == true)
    }

    @Test("The confidentiality banner prints where the profile puts it")
    func banner() throws {
        let doc = LetterPrintBuilder.document(title: "One", body: "Hello")
        var profile = PrintProfile()
        profile.confidentiality = .privileged
        profile.confidentialityPlacement = .both
        let both = try #require(try Self.pdf(PrintEngine.render(doc, profile: profile, identity: Self.identity)).string)
        #expect(both.components(separatedBy: "PRIVILEGED & CONFIDENTIAL").count - 1 == 2)
        profile.confidentialityPlacement = .header
        let header = try #require(try Self.pdf(PrintEngine.render(doc, profile: profile, identity: Self.identity)).string)
        #expect(header.components(separatedBy: "PRIVILEGED & CONFIDENTIAL").count - 1 == 1)
        profile.confidentiality = .none
        #expect(try Self.pdf(PrintEngine.render(doc, profile: profile, identity: Self.identity)).string?.contains("CONFIDENTIAL") != true)
    }

    @Test("Header and footer text, with tokens, and a date stamp")
    func headerFooter() throws {
        var profile = PrintProfile()
        profile.headerText = "{{TITLE}} for {{AGENCY}}"
        profile.footerText = "Ref {{REFERENCE}}"
        profile.dateStamp = .iso
        var doc = LetterPrintBuilder.document(title: "Council minutes", body: "Hello", agency: "Township of Example", reference: "R-7")
        doc.reference = "R-7"
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let text = try #require(try Self.pdf(PrintEngine.render(doc, profile: profile, identity: Self.identity, now: now)).string)
        #expect(text.contains("Council minutes for Township of Example"))
        #expect(text.contains("Ref R-7"))
        #expect(text.contains(PrintDateStyle.iso.text(for: now) ?? "?"))
    }

    @Test("The watermark prints its text on every page, and not when off")
    func watermark() throws {
        var profile = PrintProfile()
        profile.watermarkEnabled = true
        profile.watermarkText = "DRAFT"
        let pdf = try Self.pdf(PrintEngine.render(Self.longLetter(), profile: profile, identity: Self.identity))
        for index in 0..<pdf.pageCount {
            #expect(pdf.page(at: index)?.string?.contains("DRAFT") == true)
        }
        profile.watermarkEnabled = false
        #expect(try Self.pdf(PrintEngine.render(Self.longLetter(), profile: profile, identity: Self.identity)).string?.contains("DRAFT") != true)
    }

    @Test("Watermark text is sized to fit the page at any angle")
    func watermarkFits() {
        let page = CGSize(width: 612, height: 792)
        for angle in [0.0, 15, 30, 45, 60, 90] {
            let size = PrintStamper.watermarkFontSize(for: "CONFIDENTIAL COPY", angle: angle, pageSize: page, fontName: "TimesNewRomanPS-BoldMT")
            let font = NSFont(name: "TimesNewRomanPS-BoldMT", size: size)!
            let width = ("CONFIDENTIAL COPY" as NSString).size(withAttributes: [.font: font]).width
            let radians = angle * .pi / 180
            let boxWidth = width * abs(cos(radians)), boxHeight = width * abs(sin(radians))
            #expect(boxWidth <= page.width && boxHeight <= page.height, "angle \(angle)")
        }
        #expect(PrintStamper.watermarkFontSize(for: "A", angle: 45, pageSize: page, fontName: "Menlo-Bold") <= 170)
    }

    @Test("Bates IDs are on every page, in order, from the start number")
    func batesOnPages() throws {
        var profile = PrintProfile()
        profile.batesEnabled = true
        profile.batesPrefix = "CASE-"
        profile.batesStart = 98
        profile.batesDigits = 4
        let output = try #require(PrintEngine.render(Self.longLetter(), profile: profile, identity: Self.identity))
        let pdf = try #require(PDFDocument(data: output.data))
        for index in 0..<pdf.pageCount {
            #expect(pdf.page(at: index)?.string?.contains("CASE-" + String(format: "%04d", 98 + index)) == true, "page \(index + 1)")
        }
        #expect(output.batesRange == "CASE-0098 – CASE-" + String(format: "%04d", 98 + pdf.pageCount - 1))
        #expect(output.nextBatesStart == 98 + pdf.pageCount)
    }

    @Test("Stamping an existing PDF keeps its pages and text and numbers them")
    func stampExisting() throws {
        let source = try Self.pdf(PrintEngine.render(Self.longLetter(12), profile: PrintProfile.standard.withoutFurniture, identity: PrintIdentity()))
        var profile = PrintProfile()
        profile.batesEnabled = true
        profile.batesPrefix = "EX-"
        profile.watermarkEnabled = true
        profile.watermarkText = "COPY"
        profile.confidentiality = .confidential
        let stamped = try Self.pdf(PrintEngine.stamp(source, title: "Record", kind: .stampedDocument, profile: profile, identity: PrintIdentity()))
        #expect(stamped.pageCount == source.pageCount)
        for index in 0..<stamped.pageCount {
            let text = stamped.page(at: index)?.string ?? ""
            #expect(text.contains("EX-" + String(format: "%06d", index + 1)))
            #expect(text.contains("COPY") && text.contains("CONFIDENTIAL"))
            #expect(text.contains(source.page(at: index)?.string?.prefix(20).trimmingCharacters(in: .whitespacesAndNewlines) ?? "?"))
        }
        // The source is untouched.
        #expect(source.string?.contains("EX-") != true)
    }

    @Test("Stamping keeps each page's own size, landscape included")
    func stampKeepsPageSizes() throws {
        var landscape = Self.longLetter(2)
        landscape.landscape = true
        let source = try Self.pdf(PrintEngine.render(landscape, profile: .standard, identity: PrintIdentity()))
        let stamped = try Self.pdf(PrintEngine.stamp(source, title: "Wide", kind: .report, profile: .standard, identity: PrintIdentity()))
        let size = try #require(stamped.page(at: 0)).bounds(for: .mediaBox).size
        #expect(size.width > size.height)
    }

    @Test("The loader makes pages of text and images, and says why it can't for the rest")
    func sourceLoader() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "print-loader-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let text = folder.appending(path: "note.txt")
        try "Plain text of a record.".write(to: text, atomically: true, encoding: .utf8)
        guard case .success(let pages) = PrintSourceLoader.pages(from: text, profile: .standard) else { Issue.record("text"); return }
        #expect(pages.string?.contains("Plain text of a record.") == true)

        let png = folder.appending(path: "scan.png")
        let image = NSImage(size: NSSize(width: 300, height: 200), flipped: false) { rect in NSColor.gray.setFill(); rect.fill(); return true }
        let rep = NSBitmapImageRep(data: try #require(image.tiffRepresentation))
        try #require(rep?.representation(using: .png, properties: [:])).write(to: png)
        guard case .success(let imagePages) = PrintSourceLoader.pages(from: png, profile: .standard) else { Issue.record("image"); return }
        #expect(imagePages.pageCount == 1)

        let sheet = folder.appending(path: "data.xlsx")
        try Data([0, 1]).write(to: sheet)
        guard case .failure(let error) = PrintSourceLoader.pages(from: sheet, profile: .standard) else { Issue.record("xlsx"); return }
        #expect(error.message.contains("no pages to stamp"))
        guard case .failure(.unreadable) = PrintSourceLoader.pages(from: folder.appending(path: "missing.pdf"), profile: .standard) else { Issue.record("missing"); return }
    }

    @Test("Report pages shrink their row count as the margins grow")
    func reportChunks() {
        let tight = ReportPDF.pageChunks(rowCount: 100, landscape: false, hasChart: false, heightScale: 1)
        let wide = ReportPDF.pageChunks(rowCount: 100, landscape: false, hasChart: false, heightScale: 0.8)
        #expect(wide.count > tight.count)
        #expect(wide.last?.upperBound == 100)
        #expect(ReportPDF.pageChunks(rowCount: 0, landscape: true, hasChart: true) == [0..<0])
        #expect(ReportPDF.heightScale(for: CGSize(width: 612, height: 792), margin: 72) < 1)
    }
}

extension PrintProfile {
    /// The same page with none of the furniture, for building a source PDF to stamp.
    var withoutFurniture: PrintProfile {
        var copy = self
        copy.pageNumbers = .none
        copy.showLetterhead = false
        return copy
    }
}

// MARK: - Builders

@Suite("Printing: what the builders put on paper")
@MainActor
struct PrintBuilderTests {
    let environment = AppEnvironment.preview()
    var context: ModelContext { environment.modelContainer.mainContext }

    func makeRequest() -> RecordsRequest {
        let agency = Agency(name: "Township of Example")
        agency.custodianName = "Pat Clerk"
        agency.fax = "555-0111"
        agency.mailingAddress = "1 Municipal Way, Example City, EX 00000"
        let request = RecordsRequest(title: "Council minutes")
        request.registerID = "REQ-0042"
        request.agency = agency
        request.custodianName = "Pat Clerk"
        request.requestText = "All minutes from the October council meeting."
        request.submittedAt = Date(timeIntervalSince1970: 1_790_000_000)
        context.insert(agency)
        context.insert(request)
        let note = Note(text: "Clerk seemed evasive; call the ombudsman.")
        note.request = request
        context.insert(note)
        let email = EmailMessage(subject: "Re: Council minutes", sender: "clerk@example.gov", recipients: "me@example.org")
        email.bodyPreview = "We have received your request."
        email.request = request
        context.insert(email)
        let tag = Tag(name: "priority-private")
        context.insert(tag)
        request.addTag(tag)
        let file = Attachment(fileName: "response.pdf")
        file.byteCount = 2048
        file.sha256 = String(repeating: "ab", count: 32)
        file.request = request
        context.insert(file)
        return request
    }

    @Test("A case file leaves out notes, tags and email text until they are turned on")
    func caseFileSections() throws {
        let request = makeRequest()
        let defaults = CaseFilePrintBuilder.document(for: request, profile: .standard, statusName: "Awaiting response", lawName: "Example Act")
        let text = defaults.allText
        #expect(text.contains("Council minutes") && text.contains("REQ-0042") && text.contains("Pat Clerk"))
        #expect(text.contains("Re: Council minutes"))
        #expect(text.contains("response.pdf"))
        #expect(!text.contains("evasive"))
        #expect(!text.contains("priority-private"))
        #expect(!text.contains("We have received your request."))
        #expect(!text.contains("Notes"))

        var open = PrintProfile()
        open.sections.notes = true
        open.sections.internalTags = true
        open.sections.correspondenceBodies = true
        open.redactPrivateNotes = false
        let full = CaseFilePrintBuilder.document(for: request, profile: open, statusName: "Awaiting response", lawName: "Example Act").allText
        #expect(full.contains("evasive") && full.contains("priority-private") && full.contains("We have received your request."))
    }

    @Test("Redacting private notes withholds their words but keeps the dates")
    func redactedNotes() {
        let request = makeRequest()
        var profile = PrintProfile()
        profile.sections.notes = true
        profile.redactPrivateNotes = true
        let text = CaseFilePrintBuilder.document(for: request, profile: profile, statusName: "Open", lawName: "Example Act").allText
        #expect(!text.contains("evasive"))
        #expect(text.contains(PrintFormat.withheldNote))
    }

    @Test("Turning a section off removes its heading")
    func sectionToggles() {
        let request = makeRequest()
        var profile = PrintProfile()
        profile.sections.timeline = false
        profile.sections.fees = false
        profile.sections.attachmentsList = false
        profile.sections.deadlines = false
        let text = CaseFilePrintBuilder.document(for: request, profile: profile, statusName: "Open", lawName: "Example Act").allText
        #expect(!text.contains("Timeline") && !text.contains("Fees") && !text.contains("Documents on file") && !text.contains("Deadlines"))
        #expect(text.contains("Summary") && text.contains("Correspondence"))
    }

    @Test("The document index lists files with their fingerprints")
    func documentIndex() {
        let request = makeRequest()
        let text = DocumentIndexPrintBuilder.document(for: request).allText
        #expect(text.contains("response.pdf"))
        #expect(text.contains(String(repeating: "ab", count: 8)))
    }

    @Test("A fax cover sheet names both sides, the page count and the request")
    func coverSheet() {
        let request = makeRequest()
        let facts = environment.printing.coverSheetFacts(for: request)
        #expect(facts.agencyFax == "555-0111")
        let sender = PrintIdentity(name: "Casey Sample", address: "1 Test Lane", phone: "555-0100", email: "casey@example.org")
        var options = CoverSheetOptions()
        options.pagesFollowing = 4
        options.message = "Please confirm receipt."
        let fax = CoverSheetPrintBuilder.document(facts: facts, options: options, identity: sender).allText
        #expect(fax.contains("Fax Cover Sheet") && fax.contains("555-0111") && fax.contains("5 including this cover sheet"))
        #expect(fax.contains("Casey Sample") && fax.contains("Council minutes") && fax.contains("REQ-0042") && fax.contains("Please confirm receipt."))
        options.style = .certifiedMail
        options.trackingNumber = "7000 0000 0000 0000 0000"
        let mail = CoverSheetPrintBuilder.document(facts: facts, options: options, identity: sender).allText
        #expect(mail.contains("Certified Mail Cover Sheet") && mail.contains("7000 0000 0000 0000 0000") && mail.contains("1 Municipal Way"))
        #expect(!mail.contains("including this cover sheet"))
    }

    @Test("Every job renders to a PDF under the saved profile")
    func jobsRender() throws {
        let request = makeRequest()
        let printing = environment.printing
        let jobs = [
            printing.caseFileJob(for: request),
            printing.documentIndexJob(for: request),
            printing.coverSheetJob(facts: printing.coverSheetFacts(for: request), options: CoverSheetOptions()),
            printing.letterJob(title: "Letter", body: "Dear Custodian,\n\nHello.", fileName: "Letter"),
            printing.agencyJob(for: try #require(request.agency), scorecard: environment.reporting.scorecard(for: try #require(request.agency))),
        ]
        for job in jobs {
            let output = try #require(printing.render(job), "\(job.title)")
            #expect(PDFDocument(data: output.data)?.pageCount == output.pageCount)
            #expect(output.pageCount >= 1)
        }
    }

    @Test("An agency summary lists its requests")
    func agencySummary() throws {
        let request = makeRequest()
        let agency = try #require(request.agency)
        let doc = AgencySummaryPrintBuilder.document(for: agency, scorecard: environment.reporting.scorecard(for: agency), requests: agency.requestList, statusName: { _ in "Open" })
        #expect(doc.allText.contains("Council minutes") && doc.allText.contains("Township of Example") && doc.allText.contains("555-0111"))
    }
}

// MARK: - The print system

@Suite("Printing: through the print system")
@MainActor
struct PrintOperationTests {
    @Test("An NSPrintOperation over the engine's pages saves a PDF with the same pages")
    func printToFile() throws {
        let output = try #require(PrintEngine.render(PrintRenderingTests.longLetter(), profile: .standard, identity: PrintRenderingTests.identity))
        #expect(output.pageCount > 2)
        let paper = CGSize(width: 612, height: 792)
        let view = PrintPagesView(provider: { output }, paper: { paper })

        let url = FileManager.default.temporaryDirectory.appending(path: "print-op-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        let info = NSPrintInfo(dictionary: [:])
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url
        info.paperSize = paper
        info.topMargin = 0; info.bottomMargin = 0; info.leftMargin = 0; info.rightMargin = 0
        info.horizontalPagination = .fit
        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        #expect(operation.run())

        let saved = try #require(PDFDocument(url: url))
        // Keep one for a look: the print system's own output, not the engine's.
        try? FileManager.default.createDirectory(at: PrintSamplesTests.folder, withIntermediateDirectories: true)
        try? saved.dataRepresentation()?.write(to: PrintSamplesTests.folder.appending(path: "07-printed-through-print-system.pdf"))
        #expect(saved.pageCount == output.pageCount)
        // Upright, not mirrored or upside down: each page looks like the engine's own page.
        let original = try #require(PDFDocument(data: output.data))
        for index in 0..<output.pageCount {
            let printed = Self.inkCenter(try #require(saved.page(at: index)))
            let engine = Self.inkCenter(try #require(original.page(at: index)))
            #expect(abs(printed - engine) < 0.03, "page \(index + 1): ink at \(printed), engine's \(engine)")
        }
        #expect(saved.string?.contains("Paragraph 40.") == true)
        #expect(saved.string?.contains("Page 1 of \(output.pageCount)") == true)
    }

    /// Where the ink on a page sits, as a fraction of its height from the top (0 top, 1 bottom).
    static func inkCenter(_ page: PDFPage) -> Double {
        let width = 120, height = 156
        var data = [UInt8](repeating: 255, count: width * height)
        data.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let box = page.bounds(for: .mediaBox)
            context.scaleBy(x: CGFloat(width) / box.width, y: CGFloat(height) / box.height)
            page.draw(with: .mediaBox, to: context)
        }
        var weight = 0.0, moment = 0.0
        for row in 0..<height {
            let ink = (0..<width).reduce(0.0) { $0 + Double(255 - data[row * width + $1]) }
            weight += ink
            moment += ink * Double(row)
        }
        return weight > 0 ? moment / weight / Double(height) : 0.5
    }

    @Test("A page printed through the print system is upright; a mirrored one would be caught")
    func upright() throws {
        let short = LetterPrintBuilder.document(title: "Short", body: "Dear Custodian,\n\nPlease send the records.\n\nThank you.")
        let output = try #require(PrintEngine.render(short, profile: .standard, identity: PrintRenderingTests.identity))
        let paper = CGSize(width: 612, height: 792)
        let url = FileManager.default.temporaryDirectory.appending(path: "print-up-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        let info = NSPrintInfo(dictionary: [:])
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url
        info.paperSize = paper
        info.topMargin = 0; info.bottomMargin = 0; info.leftMargin = 0; info.rightMargin = 0
        let operation = NSPrintOperation(view: PrintPagesView(provider: { output }, paper: { paper }), printInfo: info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        #expect(operation.run())
        let printed = try #require(PDFDocument(url: url)?.page(at: 0))
        let engine = try #require(PDFDocument(data: output.data)?.page(at: 0))
        let printedCenter = Self.inkCenter(printed)
        // A short letter's ink is in the top half. A page drawn upside down would have it in the bottom half.
        #expect(printedCenter < 0.4, "ink centered \(printedCenter) of the way down")
        #expect(abs(printedCenter - Self.inkCenter(engine)) < 0.03)
    }

    @Test("The view reports one print page per PDF page")
    func pageRange() throws {
        let output = try #require(PrintEngine.render(PrintRenderingTests.longLetter(), profile: .standard, identity: PrintIdentity()))
        let view = PrintPagesView(provider: { output }, paper: { CGSize(width: 612, height: 792) })
        var range = NSRange()
        #expect(view.knowsPageRange(&range))
        #expect(range == NSRange(location: 1, length: output.pageCount))
        #expect(view.rectForPage(2) == NSRect(x: 0, y: 792, width: 612, height: 792))
    }
}
