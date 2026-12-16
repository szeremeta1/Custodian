//
//  PrintProfile.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Everything Settings → Printing can change, as one Codable value: the
//  letterhead, header and footer, page numbers, date stamp, confidentiality
//  banner, watermark, Bates-style page IDs, paper, margins, font and which
//  sections a printed case file includes. The print dialog edits a copy of
//  this value for one job; nothing here knows about SwiftUI or SwiftData.
//  No personal detail is built in: the identity comes from the user's
//  Requester settings unless they type another one.
//

import CoreGraphics
import Foundation

nonisolated enum PrintPaperSize: String, Codable, CaseIterable, Identifiable, Sendable {
    case letter
    case a4

    var id: String { rawValue }
    var displayName: String { self == .letter ? "US Letter" : "A4" }
    /// Portrait size in points.
    var size: CGSize { self == .letter ? CGSize(width: 612, height: 792) : CGSize(width: 595.28, height: 841.89) }
}

nonisolated enum PrintFontFamily: String, Codable, CaseIterable, Identifiable, Sendable {
    case serif
    case sans
    case mono

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .serif: "Serif (Times)"
        case .sans: "Sans (Helvetica Neue)"
        case .mono: "Monospaced (Menlo)"
        }
    }
    /// PostScript names, regular and bold.
    var regularName: String {
        switch self {
        case .serif: "TimesNewRomanPSMT"
        case .sans: "HelveticaNeue"
        case .mono: "Menlo-Regular"
        }
    }
    var boldName: String {
        switch self {
        case .serif: "TimesNewRomanPS-BoldMT"
        case .sans: "HelveticaNeue-Bold"
        case .mono: "Menlo-Bold"
        }
    }
}

nonisolated enum PageNumberStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case pageOfTotal
    case pageOnly

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .none: "None"
        case .pageOfTotal: "Page X of Y"
        case .pageOnly: "Page X"
        }
    }

    func text(page: Int, total: Int) -> String? {
        switch self {
        case .none: nil
        case .pageOfTotal: "Page \(page) of \(total)"
        case .pageOnly: "Page \(page)"
        }
    }
}

nonisolated enum PrintDateStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case long
    case short
    case iso

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .none: "None"
        case .long: "December 16, 2026"
        case .short: "12/16/2026"
        case .iso: "2026-12-16"
        }
    }

    func text(for date: Date, calendar: Calendar = .current, locale: Locale = Locale(identifier: "en_US")) -> String? {
        switch self {
        case .none: return nil
        case .long: return date.formatted(.dateTime.month(.wide).day().year().locale(locale))
        case .short: return date.formatted(.dateTime.month(.twoDigits).day(.twoDigits).year().locale(locale))
        case .iso:
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        }
    }
}

nonisolated enum ConfidentialityPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case confidential
    case privileged
    case workProduct
    case custom

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .none: "None"
        case .confidential: "Confidential"
        case .privileged: "Privileged & Confidential"
        case .workProduct: "Attorney Work Product"
        case .custom: "Custom…"
        }
    }

    /// The banner's words; nil for none (and for a custom banner left blank).
    func text(custom: String) -> String? {
        let words: String
        switch self {
        case .none: return nil
        case .confidential: words = "CONFIDENTIAL"
        case .privileged: words = "PRIVILEGED & CONFIDENTIAL"
        case .workProduct: words = "ATTORNEY WORK PRODUCT"
        case .custom: words = custom.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return words.isEmpty ? nil : words
    }
}

nonisolated enum BannerPlacement: String, Codable, CaseIterable, Identifiable, Sendable {
    case header
    case footer
    case both

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .header: "Top of page"
        case .footer: "Bottom of page"
        case .both: "Top and bottom"
        }
    }
    var inHeader: Bool { self != .footer }
    var inFooter: Bool { self != .header }
}

nonisolated enum LogoPlacement: String, Codable, CaseIterable, Identifiable, Sendable {
    case left
    case center
    case right

    var id: String { rawValue }
    var displayName: String { rawValue.capitalized }
}

/// The sections of a printed case file the user can leave out.
nonisolated struct PrintSections: Codable, Equatable, Sendable {
    var summary = true
    var deadlines = true
    var timeline = true
    var correspondence = true
    /// Each email's saved text, not only its subject line.
    var correspondenceBodies = false
    var attachmentsList = true
    var fees = true
    var exemptionsAndAppeals = true
    /// Notes written in Custodian: the user's own thinking, off by default.
    var notes = false
    /// Tags, workspace and who it's assigned to: filing aids, not part of the record.
    var internalTags = false
}

nonisolated struct PrintProfile: Codable, Equatable, Sendable {
    // Letterhead
    var showLetterhead = true
    /// PNG data of the logo, already scaled down (see `PrintLogo`).
    var logoData: Data?
    var logoPlacement: LogoPlacement = .left
    var logoHeight: Double = 44
    /// A small logo at the left of every page's header, not only the first page's letterhead.
    var logoOnEveryPage = false
    /// Use the Requester settings for the sender block.
    var useRequesterIdentity = true
    var senderName = ""
    var senderAddress = ""
    var senderPhone = ""
    var senderEmail = ""

    // Page furniture
    var headerText = ""
    var footerText = ""
    var pageNumbers: PageNumberStyle = .pageOfTotal
    /// A one-page printout carries no "Page 1 of 1".
    var hidePageNumberOnSinglePage = true
    var dateStamp: PrintDateStyle = .none

    // Confidentiality
    var confidentiality: ConfidentialityPreset = .none
    var customConfidentiality = ""
    var confidentialityPlacement: BannerPlacement = .both

    // Watermark
    var watermarkEnabled = false
    var watermarkText = "DRAFT"
    /// 0.02 ... 0.6
    var watermarkOpacity: Double = 0.12
    /// Degrees counter-clockwise from horizontal.
    var watermarkAngle: Double = 45

    // Bates-style page IDs
    var batesEnabled = false
    var batesPrefix = "REQ-"
    var batesStart = 1
    var batesDigits = 6
    /// After a job, the next one starts where this one ended.
    var batesContinues = false

    // Page
    var paper: PrintPaperSize = .letter
    /// Inches, all four sides.
    var marginInches: Double = 1.0
    var fontFamily: PrintFontFamily = .serif
    var fontSize: Double = 11

    var sections = PrintSections()
    /// Replace every note's text with "[Private note withheld]".
    var redactPrivateNotes = true

    static let standard = PrintProfile()

    static let marginRange: ClosedRange<Double> = 0.6...1.5
    static let fontSizeRange: ClosedRange<Double> = 9...14
    static let opacityRange: ClosedRange<Double> = 0.02...0.6
    static let angleRange: ClosedRange<Double> = 0...90
    static let batesDigitRange: ClosedRange<Int> = 3...9

    /// The profile with every number inside its range, so a hand-edited
    /// preference or an old file can't produce an unreadable page.
    var clamped: PrintProfile {
        var copy = self
        copy.marginInches = marginInches.clamped(to: Self.marginRange)
        copy.fontSize = fontSize.clamped(to: Self.fontSizeRange)
        copy.watermarkOpacity = watermarkOpacity.clamped(to: Self.opacityRange)
        copy.watermarkAngle = watermarkAngle.clamped(to: Self.angleRange)
        copy.batesDigits = min(max(batesDigits, Self.batesDigitRange.lowerBound), Self.batesDigitRange.upperBound)
        copy.batesStart = max(batesStart, 0)
        copy.logoHeight = logoHeight.clamped(to: 16...90)
        return copy
    }

    var margin: CGFloat { CGFloat(marginInches * 72) }
    var bannerText: String? { confidentiality.text(custom: customConfidentiality) }

    func pageSize(landscape: Bool) -> CGSize {
        let portrait = paper.size
        return landscape ? CGSize(width: portrait.height, height: portrait.width) : portrait
    }

    // MARK: Storage

    func encoded() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    /// The profile in `json`; anything unreadable gives the defaults, and
    /// a key a newer or older build didn't write keeps its default.
    static func decoded(from json: String) -> PrintProfile {
        guard let data = json.data(using: .utf8), !data.isEmpty,
              let profile = try? JSONDecoder().decode(PrintProfile.self, from: data) else { return .standard }
        return profile.clamped
    }

    init() {}

    /// Lenient decoding: a key missing from older stored JSON keeps its default.
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        showLetterhead = try c.decodeIfPresent(Bool.self, forKey: .showLetterhead) ?? showLetterhead
        logoData = try c.decodeIfPresent(Data.self, forKey: .logoData)
        logoPlacement = try c.decodeIfPresent(LogoPlacement.self, forKey: .logoPlacement) ?? logoPlacement
        logoHeight = try c.decodeIfPresent(Double.self, forKey: .logoHeight) ?? logoHeight
        logoOnEveryPage = try c.decodeIfPresent(Bool.self, forKey: .logoOnEveryPage) ?? logoOnEveryPage
        useRequesterIdentity = try c.decodeIfPresent(Bool.self, forKey: .useRequesterIdentity) ?? useRequesterIdentity
        senderName = try c.decodeIfPresent(String.self, forKey: .senderName) ?? senderName
        senderAddress = try c.decodeIfPresent(String.self, forKey: .senderAddress) ?? senderAddress
        senderPhone = try c.decodeIfPresent(String.self, forKey: .senderPhone) ?? senderPhone
        senderEmail = try c.decodeIfPresent(String.self, forKey: .senderEmail) ?? senderEmail
        headerText = try c.decodeIfPresent(String.self, forKey: .headerText) ?? headerText
        footerText = try c.decodeIfPresent(String.self, forKey: .footerText) ?? footerText
        pageNumbers = try c.decodeIfPresent(PageNumberStyle.self, forKey: .pageNumbers) ?? pageNumbers
        hidePageNumberOnSinglePage = try c.decodeIfPresent(Bool.self, forKey: .hidePageNumberOnSinglePage) ?? hidePageNumberOnSinglePage
        dateStamp = try c.decodeIfPresent(PrintDateStyle.self, forKey: .dateStamp) ?? dateStamp
        confidentiality = try c.decodeIfPresent(ConfidentialityPreset.self, forKey: .confidentiality) ?? confidentiality
        customConfidentiality = try c.decodeIfPresent(String.self, forKey: .customConfidentiality) ?? customConfidentiality
        confidentialityPlacement = try c.decodeIfPresent(BannerPlacement.self, forKey: .confidentialityPlacement) ?? confidentialityPlacement
        watermarkEnabled = try c.decodeIfPresent(Bool.self, forKey: .watermarkEnabled) ?? watermarkEnabled
        watermarkText = try c.decodeIfPresent(String.self, forKey: .watermarkText) ?? watermarkText
        watermarkOpacity = try c.decodeIfPresent(Double.self, forKey: .watermarkOpacity) ?? watermarkOpacity
        watermarkAngle = try c.decodeIfPresent(Double.self, forKey: .watermarkAngle) ?? watermarkAngle
        batesEnabled = try c.decodeIfPresent(Bool.self, forKey: .batesEnabled) ?? batesEnabled
        batesPrefix = try c.decodeIfPresent(String.self, forKey: .batesPrefix) ?? batesPrefix
        batesStart = try c.decodeIfPresent(Int.self, forKey: .batesStart) ?? batesStart
        batesDigits = try c.decodeIfPresent(Int.self, forKey: .batesDigits) ?? batesDigits
        batesContinues = try c.decodeIfPresent(Bool.self, forKey: .batesContinues) ?? batesContinues
        paper = try c.decodeIfPresent(PrintPaperSize.self, forKey: .paper) ?? paper
        marginInches = try c.decodeIfPresent(Double.self, forKey: .marginInches) ?? marginInches
        fontFamily = try c.decodeIfPresent(PrintFontFamily.self, forKey: .fontFamily) ?? fontFamily
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? fontSize
        sections = try c.decodeIfPresent(PrintSections.self, forKey: .sections) ?? sections
        redactPrivateNotes = try c.decodeIfPresent(Bool.self, forKey: .redactPrivateNotes) ?? redactPrivateNotes
    }
}

nonisolated extension PrintSections {
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        summary = try c.decodeIfPresent(Bool.self, forKey: .summary) ?? summary
        deadlines = try c.decodeIfPresent(Bool.self, forKey: .deadlines) ?? deadlines
        timeline = try c.decodeIfPresent(Bool.self, forKey: .timeline) ?? timeline
        correspondence = try c.decodeIfPresent(Bool.self, forKey: .correspondence) ?? correspondence
        correspondenceBodies = try c.decodeIfPresent(Bool.self, forKey: .correspondenceBodies) ?? correspondenceBodies
        attachmentsList = try c.decodeIfPresent(Bool.self, forKey: .attachmentsList) ?? attachmentsList
        fees = try c.decodeIfPresent(Bool.self, forKey: .fees) ?? fees
        exemptionsAndAppeals = try c.decodeIfPresent(Bool.self, forKey: .exemptionsAndAppeals) ?? exemptionsAndAppeals
        notes = try c.decodeIfPresent(Bool.self, forKey: .notes) ?? notes
        internalTags = try c.decodeIfPresent(Bool.self, forKey: .internalTags) ?? internalTags
    }
}

/// The sender block as it prints.
nonisolated struct PrintIdentity: Equatable, Sendable {
    var name = ""
    var address = ""
    var phone = ""
    var email = ""

    var isEmpty: Bool { [name, address, phone, email].allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }

    /// Lines in print order, blanks dropped.
    var lines: [String] {
        let addressLines = address.split(whereSeparator: \.isNewline).map { String($0).trimmingCharacters(in: .whitespaces) }
        let contact = [phone, email].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "  ·  ")
        return ([name.trimmingCharacters(in: .whitespaces)] + addressLines + [contact]).filter { !$0.isEmpty }
    }

    /// The identity a profile prints, given the Requester settings.
    static func resolved(profile: PrintProfile, requester: PrintIdentity) -> PrintIdentity {
        profile.useRequesterIdentity
            ? requester
            : PrintIdentity(name: profile.senderName, address: profile.senderAddress, phone: profile.senderPhone, email: profile.senderEmail)
    }
}

extension Double {
    nonisolated func clamped(to range: ClosedRange<Double>) -> Double { min(max(self, range.lowerBound), range.upperBound) }
}
