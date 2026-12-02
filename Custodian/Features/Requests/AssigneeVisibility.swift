//
//  AssigneeVisibility.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  "Assigned to" is a field for a library that shares its work out. Most
//  libraries are one person's, so the field stays out of the way until
//  some request has a value in it (typed earlier, imported, or set by an
//  assistant). The data is never touched; only the field is hidden.
//

import SwiftData
import SwiftUI

/// Shows its content only in a library that uses "Assigned to".
struct WhenAssigneeInUse<Content: View>: View {
    /// Also show while this is true: the value being edited isn't empty.
    var orWhen = false
    @ViewBuilder var content: Content

    @Query(RecordsRequest.assignedDescriptor) private var assigned: [RecordsRequest]
    /// Once shown, the field stays for the life of the screen, so clearing
    /// the library's last assignee doesn't pull it from under the cursor.
    @State private var wasShown = false

    var body: some View {
        if !assigned.isEmpty || orWhen || wasShown {
            content.onAppear { wasShown = true }
        }
    }
}
