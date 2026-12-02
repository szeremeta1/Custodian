//
//  TimelineSealTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Every timeline entry is sealed as it is saved, and checking the seals
//  notices an entry that was changed or removed afterwards. Names are
//  made up.
//

import CryptoKit
import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Timeline seals: the arithmetic")
struct TimelineSealArithmeticTests {
    private let requestID = UUID()
    private let start = Date(timeIntervalSince1970: 1_780_000_000)

    /// A correctly sealed chain of `count` entries.
    private func chain(_ count: Int) -> [TimelineSealEntry] {
        var entries: [TimelineSealEntry] = []
        for index in 0..<count {
            let written = start.addingTimeInterval(Double(index) * 3600)
            var entry = TimelineSealEntry(
                order: index + 1, seal: "", previousSeal: entries.last?.seal ?? "", supersededOrders: [],
                kindRaw: "custom", title: "Entry \(index + 1)", detail: "Detail \(index + 1)",
                occurredAt: written, createdAt: written, sealedAt: written
            )
            entry.seal = TimelineSeal.seal(requestID: requestID, entry: entry)
            entries.append(entry)
        }
        return entries
    }

    private func verify(_ entries: [TimelineSealEntry], count: Int? = nil, head: String? = nil) -> TimelineSealReport {
        TimelineSeal.verify(
            requestID: requestID, entries: entries,
            count: count ?? 4, headSeal: head ?? chain(4)[3].seal
        )
    }

    @Test("A seal is the SHA-256 of the length-prefixed fields the README describes")
    func recipe() {
        let entry = TimelineSealEntry(
            order: 2, seal: "", previousSeal: "abc", supersededOrders: [1],
            kindRaw: "submitted", title: "Submitted", detail: "Sent by email",
            occurredAt: Date(timeIntervalSince1970: 1_780_000_000.25),
            createdAt: Date(timeIntervalSince1970: 1_780_000_001),
            sealedAt: Date(timeIntervalSince1970: 1_780_000_002)
        )
        var bytes = Data()
        for field in [
            "custodian-timeline-seal-v1", requestID.uuidString.lowercased(), "2", "abc", "1",
            "submitted", "Submitted", "Sent by email", "1780000000250", "1780000001000", "1780000002000",
        ] {
            withUnsafeBytes(of: UInt64(field.utf8.count).bigEndian) { bytes.append(contentsOf: $0) }
            bytes.append(Data(field.utf8))
        }
        let expected = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        #expect(TimelineSeal.seal(requestID: requestID, entry: entry) == expected)
    }

    @Test("Any change to an entry changes its seal")
    func sensitivity() {
        let base = chain(1)[0]
        var variants: [TimelineSealEntry] = []
        var changed = base; changed.title = "Entry 1."; variants.append(changed)
        changed = base; changed.detail = ""; variants.append(changed)
        changed = base; changed.kindRaw = "denied"; variants.append(changed)
        changed = base; changed.occurredAt = base.occurredAt.addingTimeInterval(1); variants.append(changed)
        changed = base; changed.createdAt = base.createdAt.addingTimeInterval(1); variants.append(changed)
        changed = base; changed.sealedAt = base.sealedAt?.addingTimeInterval(1); variants.append(changed)
        changed = base; changed.order = 2; variants.append(changed)
        changed = base; changed.previousSeal = "ff"; variants.append(changed)
        changed = base; changed.supersededOrders = [3]; variants.append(changed)
        for variant in variants {
            #expect(TimelineSeal.seal(requestID: requestID, entry: variant) != base.seal)
        }
        #expect(TimelineSeal.seal(requestID: UUID(), entry: base) != base.seal)
        // Text can't slide from one field into the next.
        var slid = base
        slid.title = base.title + "D"
        slid.detail = String(base.detail.dropFirst())
        #expect(TimelineSeal.seal(requestID: requestID, entry: slid) != base.seal)
    }

    @Test("An untouched timeline is intact, with nothing removed")
    func intact() {
        let report = verify(chain(4))
        #expect(report.isIntact)
        #expect(report.sealedCount == 4)
        #expect(report.removed.isEmpty)
        #expect(report.altered.isEmpty)
        #expect(report.sealedLater == 0)
        #expect(report.sealedSince == start)
    }

    @Test("An entry edited after sealing is named")
    func altered() {
        var entries = chain(4)
        entries[1].detail = "Something else"
        let report = verify(entries)
        #expect(!report.isIntact)
        #expect(report.altered == [2])
        #expect(report.brokenLinks.isEmpty)
    }

    @Test("An entry edited and given a fresh seal no longer follows on to the next one")
    func resealedByHand() {
        var entries = chain(4)
        entries[1].detail = "Something else"
        entries[1].seal = TimelineSeal.seal(requestID: requestID, entry: entries[1])
        let report = verify(entries)
        #expect(!report.isIntact)
        #expect(report.altered.isEmpty)
        #expect(report.brokenLinks == [3])
    }

    @Test("A removed entry leaves its number behind, in the middle or at the end")
    func removed() {
        var entries = chain(4)
        entries.remove(at: 1)
        let middle = verify(entries)
        #expect(middle.isIntact)
        #expect(middle.removed == [2])

        let end = verify(Array(chain(4).prefix(3)))
        #expect(end.isIntact)
        #expect(end.removed == [4])

        let all = verify([])
        #expect(all.removed == [1, 2, 3, 4])
    }

    @Test("Rolling the total back to hide a removed last entry shows as a mismatch")
    func rolledBack() {
        let entries = Array(chain(4).prefix(3))
        #expect(!verify(entries, count: 3, head: chain(4)[3].seal).isIntact)
        #expect(verify(entries, count: 3, head: entries[2].seal).isIntact)
        #expect(verify(chain(4), count: 3, head: chain(4)[2].seal).headMismatch)
    }

    @Test("Numbers an entry gave up when Custodian resealed it are not counted as removed")
    func resealed() {
        var entries = chain(3)
        var moved = entries.removeFirst()
        moved.supersededOrders = [1]
        moved.order = 4
        moved.previousSeal = entries[1].seal
        moved.seal = TimelineSeal.seal(requestID: requestID, entry: moved)
        let report = verify(entries + [moved], count: 4, head: moved.seal)
        #expect(report.isIntact)
        #expect(report.removed.isEmpty)
        #expect(report.resealed == [1])
    }

    @Test("History sealed long after it was written is counted as sealed later")
    func sealedLater() {
        var entries: [TimelineSealEntry] = []
        for index in 0..<2 {
            var entry = TimelineSealEntry(
                order: index + 1, seal: "", previousSeal: entries.last?.seal ?? "", supersededOrders: [],
                kindRaw: "custom", title: "Old \(index)", detail: "",
                occurredAt: start, createdAt: start, sealedAt: start.addingTimeInterval(86_400 * 30)
            )
            entry.seal = TimelineSeal.seal(requestID: requestID, entry: entry)
            entries.append(entry)
        }
        let report = verify(entries, count: 2, head: entries[1].seal)
        #expect(report.isIntact)
        #expect(report.sealedLater == 2)
    }
}

@Suite("Timeline seals: in the library")
@MainActor
struct TimelineSealLibraryTests {
    private let environment = makeImportEnvironment()
    private var context: ModelContext { environment.modelContainer.mainContext }

    private func makeRequest() -> RecordsRequest {
        let request = environment.workflow.createRequest(title: "Body cameras", in: nil, agency: nil, context: context)
        environment.workflow.addNote("Called the clerk.", to: request, context: context)
        environment.workflow.addNote("Clerk called back.", to: request, context: context)
        return request
    }

    @Test("Each entry is sealed in the save that writes it, numbered in order")
    func sealedOnSave() {
        let request = makeRequest()
        let events = request.eventList.sorted { $0.sealOrder < $1.sealOrder }
        #expect(events.count >= 3)
        #expect(events.allSatisfy { !$0.seal.isEmpty && $0.sealedAt != nil })
        #expect(events.map(\.sealOrder) == Array(1...events.count))
        #expect(events.first?.previousSeal == "")
        #expect(request.timelineSealCount == events.count)
        #expect(request.timelineHeadSeal == events.last?.seal)

        let report = TimelineSealer.report(for: request)
        #expect(report.isIntact)
        #expect(report.removed.isEmpty)
        #expect(report.pendingCount == 0)
        #expect(report.sealedLater == 0)
    }

    @Test("An entry changed behind Custodian's back fails the check, and is left as found")
    func tampered() async throws {
        let request = makeRequest()
        let victim = try #require(request.eventList.first { $0.sealOrder == 2 })
        victim.detail = "Nothing happened."
        try context.save()

        let report = await environment.integrity.verify(request: request, context: context)
        #expect(!report.isClean)
        #expect(report.brokenTimelines.count == 1)
        #expect(report.brokenTimelines.first?.report.altered == [2])
        #expect(victim.detail == "Nothing happened.")
        #expect(IntegrityWording.timelineHeadline(for: report) == "The timeline doesn’t match its seals.")
    }

    @Test("Removing an entry in the app is reported as a removal, not as tampering")
    func removedInApp() async throws {
        let request = makeRequest()
        let total = request.timelineSealCount
        let victim = try #require(request.eventList.first { $0.sealOrder == 2 })
        environment.workflow.deleteEvent(victim, context: context)

        let report = await environment.integrity.verify(request: request, context: context)
        #expect(report.isClean)
        #expect(report.thinnedTimelines.first?.report.removed == [2])
        #expect(request.timelineSealCount == total)
        #expect(IntegrityWording.timelineCounts(for: report).contains("1 removed after sealing (No. 2)"))
    }

    @Test("When Custodian moves Created ahead of a backdated filing, the entry is sealed again and nothing looks removed")
    func backdatedFiling() {
        let request = makeRequest()
        let lastMonth = Date.now.addingTimeInterval(-30 * 86_400)
        environment.workflow.markSubmitted(request, on: lastMonth, method: .email, context: context)

        let created = request.eventList.first { $0.kind == .created }
        #expect(created.map { $0.occurredAt < lastMonth } == true)
        let report = TimelineSealer.report(for: request)
        #expect(report.isIntact)
        #expect(report.removed.isEmpty)
        #expect(report.resealed == [1])
        #expect(report.pendingCount == 0)
    }

    @Test("History from before sealing is sealed on the next save and marked as sealed later")
    func backfill() throws {
        let request = RecordsRequest(title: "Old request")
        context.insert(request)
        let then = Date.now.addingTimeInterval(-90 * 86_400)
        for index in 0..<3 {
            let event = TimelineEvent(kind: .custom, title: "Old \(index)", occurredAt: then.addingTimeInterval(Double(index)))
            event.createdAt = then.addingTimeInterval(Double(index))
            event.request = request
            context.insert(event)
        }
        try context.save()
        #expect(request.eventList.allSatisfy { $0.seal.isEmpty })

        context.saveWithoutUndo()
        let report = TimelineSealer.report(for: request)
        #expect(report.isIntact)
        #expect(report.sealedCount == 3)
        #expect(report.sealedLater == 3)
        // Oldest first.
        #expect(request.eventList.sorted { $0.sealOrder < $1.sealOrder }.map(\.title) == ["Old 0", "Old 1", "Old 2"])
    }

    @Test("A read-only check seals nothing")
    func readOnly() async throws {
        let request = RecordsRequest(title: "Unsaved")
        context.insert(request)
        let event = TimelineEvent(kind: .custom, title: "Not sealed")
        event.request = request
        context.insert(event)
        try context.save()

        let report = await environment.integrity.verify(request: request, context: context, recordMissing: false)
        #expect(event.seal.isEmpty)
        #expect(report.timelines.first?.report.pendingCount == 1)
        #expect(report.isClean)
    }

    @Test("Undoing a step takes its entry and its seal number back together; redo leaves the timeline intact")
    func undo() async throws {
        let undoManager = UndoManager()
        context.undoManager = undoManager
        let request = makeRequest()
        await finishEvent()
        undoManager.removeAllActions()
        let total = request.timelineSealCount
        let head = request.timelineHeadSeal

        environment.workflow.addNote("One more call.", to: request, context: context)
        await finishEvent()
        #expect(request.timelineSealCount == total + 1)

        undoManager.undo()
        await finishEvent()
        #expect(request.timelineSealCount == total)
        #expect(request.timelineHeadSeal == head)
        var report = TimelineSealer.report(for: request)
        #expect(report.isIntact)
        #expect(report.removed.isEmpty)

        undoManager.redo()
        await finishEvent()
        context.saveWithoutUndo()
        report = TimelineSealer.report(for: request)
        #expect(report.isIntact)
        #expect(report.removed.isEmpty)
        #expect(report.pendingCount == 0)
    }

    @Test("The assistant tool reports the timeline alongside the files")
    func assistantTool() async {
        let fixture = AssistantFixture(mode: .readOnly)
        fixture.environment.workflow.addNote("Called the clerk.", to: fixture.overdue, context: fixture.context)
        let outcome = await fixture.call("verify_integrity", ["request": .string(fixture.overdue.uid.uuidString)])
        #expect(outcome["timeline"]?["intact"] == .bool(true))
        #expect(outcome["timeline"]?["newest_seal"] == .string(fixture.overdue.timelineHeadSeal))
        #expect(!fixture.overdue.timelineHeadSeal.isEmpty)
    }

    private func finishEvent() async {
        turnRunLoop()
        try? await Task.sleep(for: .milliseconds(20))
        turnRunLoop()
    }

    private nonisolated func turnRunLoop() {
        RunLoop.main.run(until: .now + 0.05)
    }
}
