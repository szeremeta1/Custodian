//
//  ColorHex.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Models persist colors as hex strings so the model layer stays free of
//  UI frameworks; this is the single conversion point. Every color the
//  app ships with is an Apple system color, so those hex values resolve to
//  the adaptive system color (lighter in Dark Mode, deeper in Light Mode,
//  and honoring Increase Contrast). Only colors a person picked by hand
//  render as the literal value.
//

import AppKit
import SwiftUI

/// The Apple system colors Custodian's palettes are drawn from.
nonisolated enum SystemPaletteColor: String, CaseIterable, Sendable {
    case blue, indigo, purple, pink, red, orange, yellow, green, cyan, teal, mint, brown, gray

    /// Light- and dark-appearance values of each system color, as stored
    /// by earlier versions (which saved the Dark Mode value).
    private static let hexTable: [String: SystemPaletteColor] = [
        "0A84FF": .blue, "007AFF": .blue,
        "5E5CE6": .indigo, "5856D6": .indigo,
        "BF5AF2": .purple, "AF52DE": .purple,
        "FF375F": .pink, "FF2D55": .pink,
        "FF453A": .red, "FF3B30": .red,
        "FF9F0A": .orange, "FF9500": .orange,
        "FFD60A": .yellow, "FFCC00": .yellow,
        "30D158": .green, "34C759": .green,
        "64D2FF": .cyan, "32ADE6": .cyan,
        "40C8E0": .teal, "30B0C7": .teal,
        "66D4CF": .mint, "00C7BE": .mint,
        "AC8E68": .brown, "A2845E": .brown,
        "8E8E93": .gray, "98989D": .gray,
    ]

    /// The system color a stored hex value stands for, or nil for a
    /// custom color.
    init?(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if value.hasPrefix("#") { value.removeFirst() }
        guard let match = Self.hexTable[value] else { return nil }
        self = match
    }
}

extension Color {
    /// Parses "#RRGGBB" or "RRGGBB" (case-insensitive); system palette
    /// values become adaptive system colors. Falls back to gray.
    init(hex: String) {
        if let system = SystemPaletteColor(hex: hex) {
            self.init(nsColor: system.nsColor)
            return
        }
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }

        guard value.count == 6, let rgb = UInt64(value, radix: 16) else {
            self = .gray
            return
        }
        self.init(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }
}

private extension SystemPaletteColor {
    var nsColor: NSColor {
        switch self {
        case .blue: .systemBlue
        case .indigo: .systemIndigo
        case .purple: .systemPurple
        case .pink: .systemPink
        case .red: .systemRed
        case .orange: .systemOrange
        case .yellow: .systemYellow
        case .green: .systemGreen
        case .cyan: .systemCyan
        case .teal: .systemTeal
        case .mint: .systemMint
        case .brown: .systemBrown
        case .gray: .systemGray
        }
    }
}

/// Palette offered by color pickers for workspaces, tags, and statuses.
nonisolated enum CustodianPalette {
    static let hexValues: [String] = [
        "#0A84FF", "#5E5CE6", "#BF5AF2", "#FF375F", "#FF453A",
        "#FF9F0A", "#FFD60A", "#30D158", "#64D2FF", "#40C8E0",
        "#AC8E68", "#8E8E93",
    ]

    /// Spoken names for the palette swatches, so VoiceOver can tell them
    /// apart; nil for a color outside the palette.
    static func name(forHex hex: String) -> String? {
        switch hex.uppercased() {
        case "#0A84FF": "Blue"
        case "#5E5CE6": "Indigo"
        case "#BF5AF2": "Purple"
        case "#FF375F": "Pink"
        case "#FF453A": "Red"
        case "#FF9F0A": "Orange"
        case "#FFD60A": "Yellow"
        case "#30D158": "Green"
        case "#64D2FF": "Cyan"
        case "#40C8E0": "Teal"
        case "#AC8E68": "Brown"
        case "#8E8E93": "Gray"
        default: nil
        }
    }
}
