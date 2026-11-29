//
//  BadgeLayoutTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Request-row badges wrap as whole badges, never mid-word.
//

import CoreGraphics
import Testing
@testable import Custodian

@Suite("Badge flow layout")
struct BadgeLayoutTests {
    // Widths of "Partial Response", "93 days over", "Follow up" badges.
    private let sizes = [CGSize(width: 120, height: 20), CGSize(width: 96, height: 20), CGSize(width: 82, height: 20)]

    @Test("Badges share one line when they fit")
    func oneLine() {
        let result = BadgeFlowLayout.arrange(sizes: sizes, maxWidth: 400, horizontalSpacing: 6, verticalSpacing: 4)
        #expect(result.origins.map(\.y) == [0, 0, 0])
        #expect(result.origins.map(\.x) == [0, 126, 228])
        #expect(result.size == CGSize(width: 310, height: 20))
    }

    @Test("A badge that doesn't fit moves whole to the next line at full width")
    func wrapsWholeBadges() {
        let result = BadgeFlowLayout.arrange(sizes: sizes, maxWidth: 250, horizontalSpacing: 6, verticalSpacing: 4)
        #expect(result.origins == [CGPoint(x: 0, y: 0), CGPoint(x: 126, y: 0), CGPoint(x: 0, y: 24)])
        #expect(result.size == CGSize(width: 222, height: 44))
    }

    @Test("A badge wider than the row still gets its own line, unsquashed")
    func oversizeBadge() {
        let result = BadgeFlowLayout.arrange(sizes: [CGSize(width: 300, height: 20), CGSize(width: 50, height: 20)],
                                             maxWidth: 200, horizontalSpacing: 6, verticalSpacing: 4)
        #expect(result.origins == [CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 24)])
        #expect(result.size.width == 300)
    }

    @Test("No badges take no space")
    func empty() {
        let result = BadgeFlowLayout.arrange(sizes: [], maxWidth: 200, horizontalSpacing: 6, verticalSpacing: 4)
        #expect(result.size == .zero)
    }
}
