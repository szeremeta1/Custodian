//
//  DocumentLibraryLayoutTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Documents screen must never ask the window for more height than
//  it has. The portfolio banner is pinned above the gallery, outside any
//  scroll view, so its smallest height becomes part of the window's
//  minimum height: if it grows without bound at narrow widths, the whole
//  window's content overflows and is pushed up under the title bar.
//

import AppKit
import SwiftUI
import Testing
@testable import Custodian

@Suite("Document library layout")
@MainActor
struct DocumentLibraryLayoutTests {
    @Test("The portfolio banner stays a banner at any width", arguments: [0.0, 50.0, 300.0, 700.0])
    func portfolioBannerHeightIsBounded(width: Double) {
        let host = NSHostingController(rootView: PortfolioBanner(count: 3, isUnpacking: false, unpack: {}))
        let size = host.sizeThatFits(in: CGSize(width: width, height: 0))
        #expect(size.height < 120, "Banner wants \(size.height) pt at \(width) pt wide")
    }
}
