//
//  AnyLawLetterTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The three built-in letters written for any law: what each law
//  contributes to them, which template a request starts from, and that
//  every registered law renders a complete letter.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

private func makeTestEnvironment() -> AppEnvironment {
    let store = UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)")!
    let settings = AppSettings(store: store)
    settings.notificationsEnabled = false
    settings.requesterName = "Jordan Rivera"
    settings.requesterAddress = "1 Main St"
    settings.requesterEmail = "jordan@example.org"
    settings.requesterPhone = "555-0100"
    settings.feeContactThreshold = "25"
    return AppEnvironment(
        settings: settings,
        modelContainer: PersistenceController.makeInMemoryContainer(),
        attachmentStore: .makeEphemeral(),
        defaults: store
    )
}

// MARK: - What a law contributes

@Suite("Law letter context")
struct LawLetterContextTests {
    private let registry = LawRegistry.standard()

    @Test("A fixed response period is named; a law without one claims no number of days")
    func responsePeriodWording() {
        let pennsylvania = LawLetterContext(law: PennsylvaniaRTKL())
        #expect(pennsylvania.responseDeadlineSentence == "I look forward to your response within the 5 business days the law allows.")
        #expect(pennsylvania.responsePeriodSentence == "The Pennsylvania Right-to-Know Law allows 5 business days for a response.")

        let maryland = LawLetterContext(law: MarylandPIA())
        #expect(maryland.responseDeadlineSentence.contains("30 calendar days"))

        let ohio = LawLetterContext(law: OhioPublicRecordsAct())
        #expect(ohio.responseDeadlineSentence == "I look forward to your prompt response.")
        #expect(ohio.responsePeriodSentence == "The Ohio Public Records Act sets no fixed number of days for a response.")
    }

    @Test("Every law's deadline wording matches its response period")
    func everyLawDeadlineWording() {
        for law in registry.all {
            let context = LawLetterContext(law: law)
            let namesDays = context.responseDeadlineSentence.contains(where: \.isNumber)
            switch law.responsePeriod {
            case .businessDays(let count):
                #expect(context.responseDeadlineSentence.contains("\(count) business day"), "\(law.id)")
                #expect(context.responsePeriodSentence.contains("\(count) business day"), "\(law.id)")
            case .calendarDays(let count):
                #expect(context.responseDeadlineSentence.contains("\(count) calendar day"), "\(law.id)")
                #expect(context.responsePeriodSentence.contains("\(count) calendar day"), "\(law.id)")
            case .noFixedDeadline:
                #expect(!namesDays, "\(law.id) has no fixed deadline but its letter names one")
            }
        }
    }

    @Test("A statute's name in a letter is its full name, without a variant label")
    func statuteNames() {
        #expect(NewJerseyOPRA().statuteName == "New Jersey Open Public Records Act")
        #expect(FederalFOIA().statuteName == "Freedom of Information Act")
        #expect(NewYorkFOIL().statuteName == "New York Freedom of Information Law")
        #expect(IdahoPRA.nonresident.statuteName == "Idaho Public Records Act")
        #expect(MinnesotaDataPractices(.dataSubject).statuteName == "Minnesota Government Data Practices Act")
        // A display name that is already the statute's name is used as is.
        #expect(CaliforniaCPRA().statuteName == "California Public Records Act")

        for law in registry.all {
            #expect(!law.statuteName.isEmpty, "\(law.id)")
            #expect(!law.statuteName.hasPrefix("the "), "\(law.id): letters add the article")
            for label in ["agencies)", "government)", "resident)", "about you)"] {
                #expect(!law.statuteName.hasSuffix(label), "\(law.id): \(law.statuteName)")
            }
        }
    }

    @Test("Courts are marked, so an appeal letter is never addressed to one by default")
    func courtsAreMarked() {
        let newJersey = NewJerseyOPRA().appealOptions
        #expect(newJersey.first { $0.id == "nj-grc" }?.isCourt == false)
        #expect(newJersey.first { $0.id == "nj-superior-court" }?.isCourt == true)
        #expect(FederalFOIA().appealOptions.first { $0.id == "foia-district-court" }?.isCourt == true)
        #expect(PennsylvaniaRTKL().appealOptions.first { $0.id == "pa-oor" }?.isCourt == false)
        #expect(PennsylvaniaRTKL().appealOptions.first { $0.id == "pa-court" }?.isCourt == true)

        for law in registry.all {
            for venue in law.appealOptions {
                // A venue that says it is a court must be marked as one.
                if venue.name.lowercased().contains("court") {
                    #expect(venue.isCourt, "\(law.id) \(venue.id): \(venue.name)")
                }
            }
        }
    }

    @Test("The review a letter asks for is the drafted appeal's venue, else the first that is not a court")
    func appealVenueName() {
        #expect(LawLetterContext(law: PennsylvaniaRTKL()).appealVenueName == "Office of Open Records")
        #expect(LawLetterContext(law: OhioPublicRecordsAct()).appealVenueName == "Complaint to the public office")
        // The appeal being drafted wins, even when it is a court.
        #expect(LawLetterContext(law: PennsylvaniaRTKL(), appealVenueID: "pa-court").appealVenueName
                == "Commonwealth Court or Court of Common Pleas")
        // An unknown venue falls back to the law's own first choice.
        #expect(LawLetterContext(law: PennsylvaniaRTKL(), appealVenueID: "nj-grc").appealVenueName == "Office of Open Records")

        for law in registry.all {
            let onlyCourts = law.appealOptions.allSatisfy(\.isCourt)
            #expect((LawLetterContext(law: law).appealVenueName == nil) == onlyCourts, "\(law.id)")
        }
    }
}

// MARK: - Seeding

@Suite("Any-law templates: seeding")
@MainActor
struct AnyLawTemplateSeedingTests {
    private static let identifiers = ["any-law-request", "any-law-follow-up", "any-law-appeal"]

    @Test("The three any-law letters are seeded once, as built-ins for any law")
    func seededOnce() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let templates = try context.fetch(FetchDescriptor<RequestTemplate>())

        for identifier in Self.identifiers {
            let matches = templates.filter { $0.builtInIdentifier == identifier }
            #expect(matches.count == 1, "\(identifier)")
            #expect(matches.first?.isBuiltIn == true)
            #expect(matches.first?.appliesToAnyLaw == true)
            #expect(matches.first?.lawID == "any-law")
        }
        #expect(templates.first { $0.builtInIdentifier == "any-law-request" }?.kind == .requestLetter)
        #expect(templates.first { $0.builtInIdentifier == "any-law-follow-up" }?.kind == .followUp)
        #expect(templates.first { $0.builtInIdentifier == "any-law-appeal" }?.kind == .appeal)
        // The letters written for one law keep that law.
        #expect(templates.first { $0.builtInIdentifier == "nj-opra-standard-request" }?.appliesToAnyLaw == false)
    }

    @Test("Seeding again adds nothing and leaves an edited any-law letter alone")
    func reseedingKeepsEdits() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let before = try context.fetch(FetchDescriptor<RequestTemplate>())
        let letter = try #require(before.first { $0.builtInIdentifier == "any-law-request" })
        letter.name = "My Standard Letter"
        letter.bodyText = "Under the {{LAW_NAME}}, please send me:\n\n{{RECORDS_DESCRIPTION}}"
        try context.save()

        SeedService.seedIfNeeded(context: context, defaults: UserDefaults(suiteName: "CustodianTests-\(UUID())")!)

        let after = try context.fetch(FetchDescriptor<RequestTemplate>())
        #expect(after.count == before.count)
        #expect(letter.name == "My Standard Letter")
        #expect(letter.bodyText.hasPrefix("Under the {{LAW_NAME}}, please send me:"))
    }

    @Test("A library from before the any-law letters gains them and keeps everything else")
    func gapFillsAnOlderLibrary() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let own = RequestTemplate(name: "My OPRA letter", kind: .requestLetter, bodyText: "Mine.")
        context.insert(own)
        for template in try context.fetch(FetchDescriptor<RequestTemplate>())
        where Self.identifiers.contains(template.builtInIdentifier) {
            context.delete(template)
        }
        try context.save()
        let older = try context.fetch(FetchDescriptor<RequestTemplate>())

        SeedService.seedIfNeeded(context: context, defaults: UserDefaults(suiteName: "CustodianTests-\(UUID())")!)

        let after = try context.fetch(FetchDescriptor<RequestTemplate>())
        #expect(after.count == older.count + 3)
        #expect(Set(after.map(\.builtInIdentifier)).isSuperset(of: Self.identifiers))
        #expect(after.contains { $0.name == "My OPRA letter" && $0.bodyText == "Mine." && !$0.isBuiltIn })
    }
}

// MARK: - Choosing a template

@Suite("Any-law templates: which template a request starts from")
@MainActor
struct TemplateChoiceTests {
    @Test("A law with its own letter keeps it; every other law gets the any-law letter")
    func lawSpecificBeforeAnyLaw() throws {
        let environment = makeTestEnvironment()
        let templates = try environment.modelContainer.mainContext.fetch(FetchDescriptor<RequestTemplate>())
        let generator = environment.generator

        func choice(_ kind: TemplateKind, _ lawID: String) -> String? {
            generator.preferredTemplate(kind: kind, lawID: lawID, from: templates)?.builtInIdentifier
        }
        #expect(choice(.requestLetter, NewJerseyOPRA.lawID) == "nj-opra-standard-request")
        #expect(choice(.requestLetter, FederalFOIA.lawID) == "us-foia-standard-request")
        #expect(choice(.requestLetter, PennsylvaniaRTKL.lawID) == "any-law-request")
        #expect(choice(.requestLetter, OhioPublicRecordsAct.lawID) == "any-law-request")
        #expect(choice(.followUp, NewJerseyOPRA.lawID) == "nj-opra-follow-up")
        #expect(choice(.followUp, NewYorkFOIL.lawID) == "any-law-follow-up")
        #expect(choice(.appeal, NewYorkFOIL.lawID) == "any-law-appeal")
        // No certification is written for any law.
        #expect(choice(.certification, PennsylvaniaRTKL.lawID) == nil)
    }

    @Test("Your own letter for a law beats the any-law letter, and one tailored to the agency beats both")
    func ownAndTailoredTemplates() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let generator = environment.generator

        let borough = Agency(name: "Borough of Example")
        let county = Agency(name: "Example County")
        context.insert(borough)
        context.insert(county)

        let ownPennsylvania = RequestTemplate(name: "My RTKL letter", kind: .requestLetter, lawID: PennsylvaniaRTKL.lawID)
        let ownNewJersey = RequestTemplate(name: "A my OPRA letter", kind: .requestLetter, lawID: NewJerseyOPRA.lawID)
        let tailored = RequestTemplate(name: "Borough form letter", kind: .requestLetter, lawID: NewJerseyOPRA.lawID)
        tailored.agency = borough
        for template in [ownPennsylvania, ownNewJersey, tailored] { context.insert(template) }
        try context.save()
        let templates = try context.fetch(FetchDescriptor<RequestTemplate>())

        #expect(generator.preferredTemplate(kind: .requestLetter, lawID: PennsylvaniaRTKL.lawID, from: templates) === ownPennsylvania)
        // The built-in for a law comes before your own untailored one.
        #expect(generator.preferredTemplate(kind: .requestLetter, lawID: NewJerseyOPRA.lawID, from: templates)?
            .builtInIdentifier == "nj-opra-standard-request")
        #expect(generator.preferredTemplate(kind: .requestLetter, lawID: NewJerseyOPRA.lawID, agency: borough, from: templates) === tailored)
        // A letter tailored to another agency is the last choice, not the first.
        #expect(generator.preferredTemplate(kind: .requestLetter, lawID: NewJerseyOPRA.lawID, agency: county, from: templates)?
            .builtInIdentifier == "nj-opra-standard-request")
    }

    @Test("An appeal drafts from its venue's letter, from the any-law letter, or not at all for a court")
    func appealTemplates() throws {
        let environment = makeTestEnvironment()
        let templates = try environment.modelContainer.mainContext.fetch(FetchDescriptor<RequestTemplate>())
        let generator = environment.generator

        func choice(_ venueID: String, _ lawID: String) -> String? {
            generator.appealTemplate(venueID: venueID, lawID: lawID, from: templates)?.builtInIdentifier
        }
        #expect(choice("nj-grc", NewJerseyOPRA.lawID) == "nj-grc-complaint")
        #expect(choice("foia-agency-appeal", FederalFOIA.lawID) == "us-foia-admin-appeal")
        #expect(choice("pa-oor", PennsylvaniaRTKL.lawID) == "any-law-appeal")
        #expect(choice("foia-ogis", FederalFOIA.lawID) == "any-law-appeal")
        #expect(choice("nj-superior-court", NewJerseyOPRA.lawID) == nil)
        #expect(choice("pa-court", PennsylvaniaRTKL.lawID) == nil)
        #expect(choice("foia-district-court", FederalFOIA.lawID) == nil)
        // A venue the law doesn't list gets no draft.
        #expect(choice("pa-oor", NewJerseyOPRA.lawID) == nil)
        #expect(choice("", PennsylvaniaRTKL.lawID) == nil)
    }
}

// MARK: - Generated letters

@Suite("Any-law templates: generated letters")
@MainActor
struct AnyLawLetterGenerationTests {
    private func template(_ identifier: String, in context: ModelContext) throws -> RequestTemplate {
        try #require(try context.fetch(FetchDescriptor<RequestTemplate>()).first { $0.builtInIdentifier == identifier })
    }

    private func makeRequest(lawID: String, in environment: AppEnvironment) -> RecordsRequest {
        let context = environment.modelContainer.mainContext
        let agency = Agency(name: "Department of Examples")
        agency.mailingAddress = "100 State St\nCapital City"
        context.insert(agency)
        let request = environment.workflow.createRequest(title: "Overtime records", in: nil, agency: agency, context: context)
        request.lawID = lawID
        request.requestText = "Overtime payment records for 2025."
        request.submittedAt = Date(timeIntervalSince1970: 1_780_000_000)
        return request
    }

    @Test("A Pennsylvania request letter cites the Right-to-Know Law and its five business days")
    func pennsylvaniaRequestLetter() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = makeRequest(lawID: PennsylvaniaRTKL.lawID, in: environment)

        let document = environment.generator.generate(
            from: try template("any-law-request", in: context),
            request: request, agency: request.agency, settings: environment.settings
        )

        #expect(document.unresolvedTokens.isEmpty)
        #expect(document.body.contains("Agency Open Records Officer\nDepartment of Examples\n100 State St"))
        #expect(document.body.contains("Re: Right-to-Know Request: Overtime records"))
        #expect(document.body.contains("Dear Agency Open Records Officer:"))
        #expect(document.body.contains("Under the Pennsylvania Right-to-Know Law (65 P.S. § 67.101 et seq.), I request access to the following records:"))
        #expect(document.body.contains("Overtime payment records for 2025."))
        #expect(document.body.contains("will exceed $25,"))
        #expect(document.body.contains("I look forward to your response within the 5 business days the law allows."))
        #expect(document.body.contains("Jordan Rivera"))
    }

    @Test("An Ohio letter claims no deadline the law doesn't set")
    func ohioLettersNameNoDeadline() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = makeRequest(lawID: OhioPublicRecordsAct.lawID, in: environment)

        let letter = environment.generator.generate(
            from: try template("any-law-request", in: context),
            request: request, agency: request.agency, settings: environment.settings
        )
        #expect(letter.body.contains("Under the Ohio Public Records Act (R.C. 149.43), I request access"))
        #expect(letter.body.contains("I look forward to your prompt response."))
        #expect(!letter.body.contains("business days"))

        let followUp = environment.generator.generate(
            from: try template("any-law-follow-up", in: context),
            request: request, agency: request.agency, settings: environment.settings
        )
        #expect(followUp.unresolvedTokens.isEmpty)
        #expect(followUp.body.contains("The Ohio Public Records Act sets no fixed number of days for a response. As of today I have not received"))
    }

    @Test("Every registered law renders a complete request letter and follow-up")
    func everyLawRendersRequestAndFollowUp() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let requestLetter = try template("any-law-request", in: context)
        let followUp = try template("any-law-follow-up", in: context)

        for law in environment.lawRegistry.all {
            let request = makeRequest(lawID: law.id, in: environment)
            for letter in [requestLetter, followUp] {
                let document = environment.generator.generate(
                    from: letter, request: request, agency: request.agency, settings: environment.settings
                )
                #expect(document.unresolvedTokens.isEmpty, "\(law.id): \(document.unresolvedTokens)")
                #expect(!document.body.contains("{{"), "\(law.id)")
                #expect(document.body.contains("the \(law.statuteName) (\(law.citation))"), "\(law.id)")
                #expect(document.body.contains("Dear \(law.terminology.custodianTitle):"), "\(law.id)")
                #expect(document.body.contains(law.terminology.requestNoun), "\(law.id)")
            }
        }
    }

    @Test("Every law with a review by letter renders a complete appeal; a court-only law reports the missing venue")
    func everyLawRendersAppeal() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let appeal = try template("any-law-appeal", in: context)

        for law in environment.lawRegistry.all {
            let request = makeRequest(lawID: law.id, in: environment)
            request.statusKey = BuiltInStatus.denied.rawValue
            request.completedAt = Date(timeIntervalSince1970: 1_781_000_000)
            request.recordsReceivedSummary = "Claimed an investigatory exemption."

            let document = environment.generator.generate(
                from: appeal, request: request, agency: request.agency, settings: environment.settings
            )
            if let venue = law.appealOptions.first(where: { !$0.isCourt }) {
                #expect(document.unresolvedTokens.isEmpty, "\(law.id): \(document.unresolvedTokens)")
                #expect(document.body.contains("Re: \(venue.name): \(law.terminology.requestNoun) of "), "\(law.id)")
            } else {
                #expect(document.unresolvedTokens == ["APPEAL_VENUE"], "\(law.id): \(document.unresolvedTokens)")
            }
            #expect(document.body.contains("under the \(law.statuteName) (\(law.citation))"), "\(law.id)")
            #expect(document.body.contains("The stated basis was: Claimed an investigatory exemption."), "\(law.id)")
        }
    }

    @Test("An appeal letter names the venue of the appeal being drafted")
    func appealLetterNamesTheDraftedVenue() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = makeRequest(lawID: NewYorkFOIL.lawID, in: environment)
        request.recordsReceivedSummary = "Unwarranted invasion of personal privacy."
        let venue = try #require(NewYorkFOIL().appealOptions.first { !$0.isCourt })
        environment.workflow.startAppeal(
            for: request, venue: venue, deniedOn: Date(timeIntervalSince1970: 1_781_000_000), context: context
        )

        let chosen = try #require(environment.generator.appealTemplate(
            venueID: venue.id, lawID: request.lawID, from: try context.fetch(FetchDescriptor<RequestTemplate>())
        ))
        let document = environment.generator.generate(
            from: chosen, request: request, agency: request.agency, settings: environment.settings
        )

        #expect(chosen.builtInIdentifier == "any-law-appeal")
        #expect(document.unresolvedTokens.isEmpty)
        #expect(document.body.contains("Re: \(venue.name): FOIL Request of "))
        #expect(document.body.contains("under the New York Freedom of Information Law (N.Y. Pub. Off. Law § 84 et seq.)"))
    }

    @Test("Without a request, the law comes from the agency, then from Settings")
    func lawWithoutARequest() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let letter = try template("any-law-request", in: context)

        let agency = Agency(name: "City of Example")
        agency.defaultLawID = NewYorkFOIL.lawID
        context.insert(agency)
        let forAgency = environment.generator.generate(from: letter, request: nil, agency: agency, settings: environment.settings)
        #expect(forAgency.body.contains("Under the New York Freedom of Information Law"))
        #expect(forAgency.body.contains("Dear Records Access Officer:"))

        environment.settings.defaultLawID = FederalFOIA.lawID
        let bare = Agency(name: "Office of Examples")
        context.insert(bare)
        let fromSettings = environment.generator.generate(from: letter, request: nil, agency: bare, settings: environment.settings)
        #expect(fromSettings.body.contains("Under the Freedom of Information Act (5 U.S.C. § 552)"))
    }

    @Test("Law tokens work in any template, and a letter written for one law is unchanged")
    func lawTokensInOtherTemplates() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = makeRequest(lawID: NewJerseyOPRA.lawID, in: environment)

        let own = RequestTemplate(
            name: "Short note", kind: .other,
            bodyText: "{{LAW_SHORT_NAME}} | {{DENIAL_TERM}} | {{CUSTODIAN_TITLE}} | {{APPEAL_VENUE}}"
        )
        context.insert(own)
        let note = environment.generator.generate(from: own, request: request, agency: request.agency, settings: environment.settings)
        #expect(note.body == "OPRA | Denial of Access | Records Custodian | Government Records Council")

        let standard = try template("nj-opra-standard-request", in: context)
        request.custodianName = "Pat Clerk"
        let letter = environment.generator.generate(from: standard, request: request, agency: request.agency, settings: environment.settings)
        #expect(letter.unresolvedTokens.isEmpty)
        #expect(letter.body.contains("Pursuant to the New Jersey Open Public Records Act, N.J.S.A. 47:1A-1 et seq."))
    }

    @Test("The Filing Helper has a letter for a law without its own template")
    func filingHelperLetter() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = makeRequest(lawID: PennsylvaniaRTKL.lawID, in: environment)

        let letter = try #require(environment.generator.requestLetter(for: request, context: context, settings: environment.settings))
        #expect(letter.contains("Under the Pennsylvania Right-to-Know Law"))

        let newJersey = makeRequest(lawID: NewJerseyOPRA.lawID, in: environment)
        let opra = try #require(environment.generator.requestLetter(for: newJersey, context: context, settings: environment.settings))
        #expect(opra.contains("Pursuant to the New Jersey Open Public Records Act"))
    }
}
