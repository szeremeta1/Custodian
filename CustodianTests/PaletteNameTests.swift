//
//  PaletteNameTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Every workspace color swatch has a distinct spoken name for VoiceOver.
//

import Testing
@testable import Custodian

@Suite("Palette names")
struct PaletteNameTests {
    @Test("Every swatch is named, and no two share a name")
    func everySwatchNamed() {
        let names = CustodianPalette.hexValues.compactMap(CustodianPalette.name(forHex:))
        #expect(names.count == CustodianPalette.hexValues.count)
        #expect(Set(names).count == names.count)
    }

    @Test("Lookup ignores hex letter case; unknown colors have no name")
    func lookup() {
        #expect(CustodianPalette.name(forHex: "#0a84ff") == "Blue")
        #expect(CustodianPalette.name(forHex: "#123456") == nil)
    }
}
