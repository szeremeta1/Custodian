//
//  CommandPaletteTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  ↑ and ↓ in the ⌘K palette move the highlight and stop at the ends.
//

import Testing
@testable import Custodian

@Suite("Command palette keyboard movement")
struct CommandPaletteTests {
    @Test("↓ and ↑ move one row and stop at the first and last hit")
    func movesAndClamps() {
        #expect(PaletteHighlight.moved(0, by: 1, count: 3) == 1)
        #expect(PaletteHighlight.moved(2, by: 1, count: 3) == 2)
        #expect(PaletteHighlight.moved(1, by: -1, count: 3) == 0)
        #expect(PaletteHighlight.moved(0, by: -1, count: 3) == 0)
    }

    @Test("With no hits the keys pass through")
    func noHits() {
        #expect(PaletteHighlight.moved(0, by: 1, count: 0) == nil)
    }

    @Test("A stale index past the end lands on the last hit")
    func staleIndex() {
        #expect(PaletteHighlight.moved(9, by: 1, count: 4) == 3)
    }
}
