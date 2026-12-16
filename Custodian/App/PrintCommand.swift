//
//  PrintCommand.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What File ▸ Print… (⌘P) and File ▸ Save as PDF… do on the screen in
//  front. Each printable screen publishes one as a focused scene value;
//  a screen with nothing to print publishes none, and the menu items are
//  dimmed rather than left to do nothing.
//

import SwiftUI

struct PrintCommand {
    /// "Case File", "Letter", "Report": names the menu item ("Print Case File…").
    var subject: String
    var print: () -> Void
    var saveAsPDF: () -> Void
}

extension FocusedValues {
    @Entry var printCommand: PrintCommand?
}
