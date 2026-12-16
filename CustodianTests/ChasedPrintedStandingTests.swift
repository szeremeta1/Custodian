//
//  ChasedPrintedStandingTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The chased and no-legal-deadline standings reach paper: the case file's
//  Deadlines section and the Overdue report say where a request stands, in
//  the words the badges use. Scenarios are invented; dates are pinned.
//

import Foundation
import PDFKit
import SwiftData
import Testing
@testable import Custodian

@Suite("Printed standings: chased, overdue and no legal deadline")
@MainActor
struct ChasedPrintedStandingTests {
    private let environment: AppEnvironment
    private let now: Date

    init() throws {
        let store = UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)") ?? .standard
        let settings = AppSettings(store: store)
        settings.notificationsEnabled = false
        environment = AppEnvironment(settings: settings, modelContainer: PersistenceController.makeInMemoryContainer(), attachmentStore: .makeEphemeral(), defaults: store)
        now = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 15)))
    }

    private func day(_ month: Int, _ day: Int, hour: Int = 10) throws -> Date {
        try #require(Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour)))
    }

    private func submitted(_ title: String, on date: Date, lawID: String) -> RecordsRequest {
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: title, in: nil, agency: nil, context: context)
        request.lawID = lawID
        environment.workflow.markSubmitted(request, on: date, method: .email, context: context)
        return request
    }

    private func caseFileText(_ request: RecordsRequest) -> String {
        let assessment = environment.agenda.assessment(for: request, asOf: now)
        return CaseFilePrintBuilder.document(for: request, profile: .standard, statusName: "Awaiting response", lawName: "Example Act", deadline: assessment, now: now).allText
    }

    /// Federal request filed Aug 24 (due Sep 22), so well past due on Dec 16.
    private func lateFederal(_ title: String) throws -> RecordsRequest {
        submitted(title, on: try day(8, 24), lawID: FederalFOIA.lawID)
    }

    @Test("Case file: a request chased after its due date says so, with the follow-up date")
    func caseFileChased() throws {
        let request = try lateFederal("Visa records")
        let context = environment.modelContainer.mainContext
        environment.workflow.logFollowUp(request, channel: .email, on: try day(12, 15), nextFollowUp: try day(12, 22), context: context)
        let text = caseFileText(request)
        #expect(text.contains("Standing"))
        #expect(text.contains("chased Dec 15"))
        #expect(text.contains("waiting until Dec 22"))
    }

    @Test("Case file: a request nobody chased says it is overdue")
    func caseFileOverdue() throws {
        let text = caseFileText(try lateFederal("Visa records"))
        #expect(text.contains("Standing"))
        #expect(text.contains("business days overdue"))
        #expect(!text.contains("chased"))
    }

    @Test("Case file: no legal deadline says so instead of a due date")
    func caseFileNoLegalDeadline() throws {
        let request = submitted("Records, no statute", on: try day(11, 5), lawID: LawRegistry.otherLawID)
        environment.workflow.setAgencyStatedDueDate(request, to: try day(12, 18), context: environment.modelContainer.mainContext)
        let text = caseFileText(request)
        #expect(text.contains("No legal deadline"))
        #expect(text.contains("never overdue"))
        #expect(!text.contains("Statutory date"))
        #expect(!text.contains("business days overdue"))
    }

    @Test("Case file job reads the live standing through the agenda")
    func caseFileJobUsesAgenda() throws {
        let request = submitted("Records, no statute", on: Calendar.current.date(byAdding: .day, value: -40, to: .now) ?? .now, lawID: LawRegistry.otherLawID)
        let output = try #require(environment.printing.render(environment.printing.caseFileJob(for: request)))
        let text = PDFDocument(data: output.data)?.string ?? ""
        #expect(text.contains("No legal deadline"))
    }

    @Test("Overdue report: standings tell chased from your move, and a no-statute request never appears")
    func overdueReport() throws {
        let context = environment.modelContainer.mainContext
        let chased = try lateFederal("Chased request")
        environment.workflow.logFollowUp(chased, channel: .email, on: try day(12, 15), nextFollowUp: try day(12, 22), context: context)
        let mine = try lateFederal("Unchased request")
        let none = submitted("No statute request", on: try day(11, 5), lawID: LawRegistry.otherLawID)
        environment.workflow.setAgencyStatedDueDate(none, to: try day(11, 20), context: context)

        let definition = try #require(ReportLibrary.all.first { $0.name == "Overdue Requests" })
        let result = environment.reporting.run(definition, requests: [chased, mine, none], asOf: now)
        let standing = try #require(result.columns.firstIndex { $0.title == "Standing" })
        let title = try #require(result.columns.firstIndex { $0.title == "Request" || $0.id == "title" })
        let byTitle = Dictionary(uniqueKeysWithValues: result.displayRows.map { ($0[title], $0[standing]) })
        #expect(byTitle["Chased request"]?.hasPrefix("Chased, waiting to Dec 22") == true)
        #expect(byTitle["Unchased request"] == "Overdue, your move")
        #expect(byTitle["No statute request"] == nil)

        // The agency-stated date of a no-statute request is not a due date in any report.
        let register = try #require(ReportLibrary.all.first { $0.id.hasSuffix("register") })
        let all = environment.reporting.run(register, requests: [none], asOf: now)
        let due = try #require(all.columns.firstIndex { $0.title == "Due" })
        #expect(all.displayRows.first?[due].isEmpty != false || all.displayRows.first?[due] == "—")
    }
}

@Suite("Case file correspondence: Sent and Received follow the email's direction")
@MainActor
struct CaseFileDirectionTests {
    @Test("Mail from the requester's own address is Sent, mail from the agency is Received, in the table and the bodies")
    func labelsFollowDirection() throws {
        let store = UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)") ?? .standard
        let settings = AppSettings(store: store)
        settings.notificationsEnabled = false
        settings.requesterEmail = "jordan@example.org"
        let environment = AppEnvironment(settings: settings, modelContainer: PersistenceController.makeInMemoryContainer(), attachmentStore: .makeEphemeral(), defaults: store)
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: "Council minutes", in: nil, agency: nil, context: context)

        let out = EmailMessage(subject: "Please confirm receipt", sender: "Jordan Example <jordan@example.org>", recipients: "clerk@example.gov")
        out.direction = settings.direction(ofSender: out.sender)
        out.sentAt = Date(timeIntervalSince1970: 1_800_000_000)
        out.bodyPreview = "Outgoing body."
        out.request = request
        let back = EmailMessage(subject: "Your request", sender: "clerk@example.gov", recipients: "jordan@example.org")
        back.direction = settings.direction(ofSender: back.sender)
        back.sentAt = Date(timeIntervalSince1970: 1_800_100_000)
        back.bodyPreview = "Incoming body."
        back.request = request
        context.insert(out)
        context.insert(back)

        #expect(out.direction == .outgoing && back.direction == .incoming)
        var profile = PrintProfile()
        profile.sections.correspondenceBodies = true
        let document = CaseFilePrintBuilder.document(for: request, profile: profile, statusName: "Open", lawName: "Example Act")
        let tables = document.blocks.compactMap { block -> PrintTable? in if case .table(let table) = block { table } else { nil } }
        let mail = try #require(tables.first { $0.columns.map(\.title).contains("From → To") })
        #expect(mail.columns.allSatisfy { !$0.title.isEmpty }, "every printed column has a header")
        let sentRow = try #require(mail.rows.first { $0.contains { $0.contains("<jordan@example.org> →") } })
        let receivedRow = try #require(mail.rows.first { $0.contains { $0.hasPrefix("clerk@example.gov →") } })
        #expect(sentRow.contains("Sent") && !sentRow.contains("Received"))
        #expect(receivedRow.contains("Received") && !receivedRow.contains("Sent"))
        let text = document.allText
        #expect(text.contains("Sent ") && text.contains("Received "))
    }
}
