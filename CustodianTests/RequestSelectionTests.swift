//
//  RequestSelectionTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The request list's multi-selection and the single-request view of it
//  that the detail column, restoration and navigation read.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@MainActor
@Suite("Request selection")
struct RequestSelectionTests {
    private let container = PersistenceController.makeInMemoryContainer()

    private func requests(_ count: Int) -> [RecordsRequest] {
        (0..<count).map { index in
            let request = RecordsRequest(title: "Request \(index)")
            container.mainContext.insert(request)
            return request
        }
    }

    @Test("One selected request is the selected request; several are not")
    func singleVersusSeveral() {
        let state = AppState()
        let all = requests(2)

        state.selectedRequests = [all[0]]
        #expect(state.selectedRequest == all[0])

        state.selectedRequests = Set(all)
        #expect(state.selectedRequest == nil)
        #expect(state.selectedRequests.count == 2)
    }

    @Test("Setting the selected request replaces the whole selection")
    func settingReplaces() {
        let state = AppState()
        let all = requests(3)
        state.selectedRequests = Set(all)

        state.selectedRequest = all[2]
        #expect(state.selectedRequests == [all[2]])

        state.selectedRequest = nil
        #expect(state.selectedRequests.isEmpty)
    }

    @Test("Opening a request from elsewhere selects only it")
    func openSelectsOne() {
        let state = AppState()
        let all = requests(2)
        state.selectedRequests = Set(all)

        state.open(all[1])
        #expect(state.selectedRequests == [all[1]])
        #expect(state.sidebarSelection == .allRequests)
    }

    @Test("Deselecting doomed requests keeps the rest and clears the Generator subject")
    func deselect() {
        let state = AppState()
        let all = requests(3)
        state.selectedRequests = Set(all)
        state.selectedRequestForGeneration = all[0]

        state.deselect { $0 == all[0] || $0 == all[1] }
        #expect(state.selectedRequests == [all[2]])
        #expect(state.selectedRequestForGeneration == nil)
    }
}
