//
//  SidebarMergeTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Contacts live on their agency's page and Generator and Templates are
//  one Letters section: where navigation lands, which template a letter
//  opens on, and how an agency lists its people.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@MainActor
@Suite("Sidebar merges")
struct SidebarMergeTests {
    private let container = PersistenceController.makeInMemoryContainer()
    private var context: ModelContext { container.mainContext }

    private func template(_ name: String, _ kind: TemplateKind, law: String) -> RequestTemplate {
        let template = RequestTemplate(name: name, kind: kind, lawID: law)
        context.insert(template)
        return template
    }

    // MARK: Contacts

    @Test("Opening a contact shows its agency's page with the contact's details")
    func openContactWithAgency() {
        let agency = Agency(name: "Maple Township")
        let contact = Contact(name: "Dana Clerk")
        context.insert(agency)
        context.insert(contact)
        contact.agency = agency

        let state = AppState()
        state.isCommandPalettePresented = true
        state.open(contact)

        #expect(state.sidebarSelection == .agencies)
        #expect(state.selectedAgency == agency)
        #expect(state.contactBeingEdited == contact)
        #expect(!state.isCommandPalettePresented)
    }

    @Test("A contact with no agency opens over the agency list, leaving its selection alone")
    func openContactWithoutAgency() {
        let agency = Agency(name: "Maple Township")
        let contact = Contact(name: "Outside Counsel")
        context.insert(agency)
        context.insert(contact)

        let state = AppState()
        state.selectedAgency = agency
        state.open(contact)

        #expect(state.sidebarSelection == .agencies)
        #expect(state.selectedAgency == agency)
        #expect(state.contactBeingEdited == contact)
    }

    @Test("A deleted contact's details sheet closes")
    func deletedContactClosesSheet() throws {
        let contact = Contact(name: "Dana Clerk")
        context.insert(contact)
        try context.save()

        let state = AppState()
        state.contactBeingEdited = contact
        context.delete(contact)
        try context.save()
        state.dropDeletedSelections()

        #expect(state.contactBeingEdited == nil)
    }

    @Test("An agency lists its contacts by name, unnamed ones last")
    func contactOrder() throws {
        let agency = Agency(name: "Maple Township")
        context.insert(agency)
        for name in ["Zed Attorney", "", "amy clerk", "Bob Liaison 10", "Bob Liaison 9"] {
            let contact = Contact(name: name)
            context.insert(contact)
            contact.agency = agency
        }
        try context.save()

        #expect(agency.contactList.map(\.name) == ["amy clerk", "Bob Liaison 9", "Bob Liaison 10", "Zed Attorney", ""])
        #expect(agency.contactNames.contains("Zed Attorney"))
    }

    @Test("A contact's row gives role and how to reach them")
    func reachSummary() {
        let contact = Contact(name: "Dana Clerk", role: "Municipal Clerk", organization: "Maple Township", email: "clerk@example.gov")
        #expect(contact.reachSummary == "Municipal Clerk · clerk@example.gov")
        #expect(Contact(name: "Nobody").reachSummary.isEmpty)
    }

    @Test("Deleting an agency says its requests and contacts are kept")
    func agencyDeleteMessage() {
        #expect(AgencyListView.deleteMessage(requestCount: 0, contactCount: 0) == "This removes the agency from your directory.")
        #expect(AgencyListView.deleteMessage(requestCount: 0, contactCount: 1)
            == "This removes the agency from your directory. Its 1 contact is kept, with no agency.")
        let both = AgencyListView.deleteMessage(requestCount: 2, contactCount: 3)
        #expect(both.hasPrefix("2 requests reference this agency"))
        #expect(both.hasSuffix("Its 3 contacts are kept, with no agency."))
    }

    // MARK: Letters

    @Test("Generate Letter opens Letters on the letter, for that request")
    func composeLetter() {
        let request = RecordsRequest(title: "Body camera footage")
        context.insert(request)

        let state = AppState()
        state.letterPane = .template
        state.composeLetter(for: request)

        #expect(state.sidebarSelection == .letters)
        #expect(state.selectedRequestForGeneration == request)
        #expect(state.letterPane == .letter)
    }

    @Test("Opening a template from search shows the letter it writes")
    func openTemplate() {
        let letter = template("OPRA Request", .requestLetter, law: NewJerseyOPRA.lawID)
        let state = AppState()
        state.letterPane = .template
        state.isCommandPalettePresented = true
        state.open(letter)

        #expect(state.sidebarSelection == .letters)
        #expect(state.selectedTemplate == letter)
        #expect(state.letterPane == .letter)
        #expect(!state.isCommandPalettePresented)
    }

    @Test("A letter for a request lands on that law's request letter")
    func templateForSubjectLaw() {
        let opra = template("OPRA Request", .requestLetter, law: NewJerseyOPRA.lawID)
        let foia = template("FOIA Request", .requestLetter, law: FederalFOIA.lawID)
        let foiaAppeal = template("FOIA Appeal", .appeal, law: FederalFOIA.lawID)
        let all = [foiaAppeal, opra, foia]

        // Nothing selected: the subject's own request letter.
        #expect(LetterTemplateChoice.template(current: nil, subjectLawID: FederalFOIA.lawID, among: all) == foia)
        // A template carried over from another law gives way.
        #expect(LetterTemplateChoice.template(current: opra, subjectLawID: FederalFOIA.lawID, among: all) == foia)
        // One that already fits the law is kept (the appeal hand-off).
        #expect(LetterTemplateChoice.template(current: foiaAppeal, subjectLawID: FederalFOIA.lawID, among: all) == foiaAppeal)
    }

    @Test("With no request, the selection is kept, or the first request letter is chosen")
    func templateWithoutSubject() {
        let appeal = template("FOIA Appeal", .appeal, law: FederalFOIA.lawID)
        let opra = template("OPRA Request", .requestLetter, law: NewJerseyOPRA.lawID)
        let all = [appeal, opra]

        #expect(LetterTemplateChoice.template(current: appeal, subjectLawID: nil, among: all) == appeal)
        #expect(LetterTemplateChoice.template(current: nil, subjectLawID: nil, among: all) == opra)
        #expect(LetterTemplateChoice.template(current: nil, subjectLawID: nil, among: []) == nil)
    }

    @Test("A law with no request letter of its own keeps the selection rather than clearing it")
    func templateForLawWithoutLetter() {
        let opra = template("OPRA Request", .requestLetter, law: NewJerseyOPRA.lawID)
        #expect(LetterTemplateChoice.template(current: opra, subjectLawID: "us-pa-rtkl", among: [opra]) == opra)
        #expect(LetterTemplateChoice.template(current: nil, subjectLawID: "us-pa-rtkl", among: [opra]) == opra)
    }
}
