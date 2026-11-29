//
//  SystemColorTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Every color Custodian ships with resolves to an adaptive Apple system
//  color, so Light and Dark Mode both get the right shade.
//

import Testing
@testable import Custodian

@Suite("System colors")
struct SystemColorTests {
    @Test("Built-in status colors are system colors")
    func statuses() {
        for status in BuiltInStatus.allCases {
            #expect(SystemPaletteColor(hex: status.colorHex) != nil, "\(status) uses a custom color")
        }
    }

    @Test("Picker palette, appeal and timeline colors are system colors")
    func palettes() {
        for hex in CustodianPalette.hexValues {
            #expect(SystemPaletteColor(hex: hex) != nil, "\(hex)")
        }
        for status in AppealStatus.allCases {
            #expect(SystemPaletteColor(hex: status.colorHex) != nil, "\(status)")
        }
        for outcome in AppealOutcome.allCases {
            #expect(SystemPaletteColor(hex: outcome.colorHex) != nil, "\(outcome)")
        }
        for kind in TimelineEventKind.allCases {
            #expect(SystemPaletteColor(hex: kind.colorHex) != nil, "\(kind)")
        }
    }

    @Test("Hex matching ignores case and the leading #; custom colors stay custom")
    func matching() {
        #expect(SystemPaletteColor(hex: "#0a84ff") == .blue)
        #expect(SystemPaletteColor(hex: "007AFF") == .blue)
        #expect(SystemPaletteColor(hex: " #98989D ") == .gray)
        #expect(SystemPaletteColor(hex: "#123456") == nil)
        #expect(SystemPaletteColor(hex: "nonsense") == nil)
    }
}
