//
//  RecordsRegisterTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Hub records register (REGISTER.csv) as Custodian reads it: CSV
//  parsing with quoted fields, register dates, law / channel / status
//  classification, receipts, Hub links, and the follow-up policy. Rows are
//  fictional, written in the register's real wording so the rules are
//  pinned to the data they were written for.
//

import Foundation
import Testing
@testable import Custodian

private let calendar = Calendar(identifier: .gregorian)

private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

/// Header + rows in the exact column order of REGISTER.csv.
let registerFixtureCSV = """
id,date,channel,agency,recipient_or_portal,subject,records_sought,identifiers,receipt_no,status,reply_date,file_or_ea_id,type,topic,kind,links,agency_key,notes
R-004,2025-07-16,portal,"FAA (Airports Division, Flight Standards, Audit & Evaluation, Policy/Environment)","FOIA.gov web form (submission 1000001, request 1000002)","FOIA: Lakeview Municipal Airport (KXYZ), seven items since 2000","Accidents/incidents, movement logs, county/township dispute",KXYZ; since 2000,2025-01234,"Closed Aug 2025 (about 100 files, $81 paid; 6 incident records; items 2 and 5 produced by nobody)",2025-08-11,Investigations/Sample Story - KXYZ/Records/FAA FOIA 2025-01234 (released Aug 2025)/; Investigations/Sample Story - KXYZ/Requests received/FAA (FOIA 2025-01234)/,statutory,KXYZ,original,,faa,
R-019,2026-07-04,email,Harbor Point Police Department,records@harborpointnj.us,"OPRA: Harbor Point Police Department records, 3 Jul 2026",ALPR / police records,,none,"Replies 7, 14, 28 Jul 2026",2026-07-28,"mail 20001, 20002, 20003, 20004",statutory,Other,original,,harborpointnj.us,
R-087,2026-11-19T07:01,email,Maple Township Clerk / Tax Collector,clerk@mapletwpnj.gov,"OPRA: tax agreements, Tax Court settlement, consultant contracts, tax ledger",Tax agreements 2013 and 2015,917/13,653-2026,Answered 20 Nov (Clerk's records by link),2026-11-20,ea 20261119-070101-aa11,statutory,KXYZ,original,,maple,
R-089,2026-11-19T07:02,email,FAA Flight Standards / Hotline / noise,foia@faa.example.gov,"FOIA: Lakeview Municipal Airport (XYZ), safety complaints",Files behind the six incident records,KXYZ,FAA-2027-00001 or -00002,Open (acknowledged),2026-11-19,ea 20261119-070202-bb22,statutory,KXYZ,follow-up,R-004,faa,
R-101,2026-11-19T11:20,email,UK Records Commission,foi@records-commission.example.uk,FOI: licensing regulator records,Licensing files 1990-2000,,202600001 (ack ref REF-1),Open: due 17 Dec 2026,2026-11-20,ea 1a1f00aa00bb00cc,statutory,Project Lantern,original,,ukrc,
R-151,2026-11-20T17:12,email,NJ State Licensing Board,OPRA@licensing.nj.example.gov,OPRA: licensing file of a sample applicant,Licensing records 1996-2005,,none,"Withdrawn (duplicate of R-109; agency told 21 Nov)",,ea 20261120-171243-k5zn,statutory,Project Lantern,duplicate-resend,R-109,nj-licensing,Duplicate of R-109
R-191,2026-11-25T10:41,email,Pennsylvania State Archives,reference@archives.example.org,State Racing Commission minutes 1988-1994,Commission minutes 1988-89,1943-2007,pending,pending,,1a2135ec66823fc9,archive-enquiry,Project Lantern,follow-up,R-099,pa-archives,Duplicate-Override: referral to a different agency (R-099)
R-201,2026-11-28,portal,"U.S. General Services Administration (FOIA, Federal Acquisition Service)",securefoia.gsa.gov,"FOIA: historical vendor registration records, Sample Vendor LLC (DUNS 000000000)",SAM/CCR registration records 2001-2010,DUNS,2027-FOI-00001,Acknowledged,,GSA PAL account; ea 400001,statutory,Sample Story,original,,gsa,
"""

@Suite("Records register — parsing")
struct RecordsRegisterParsingTests {
    @Test("Every fixture row parses, keyed by R-number, quoted commas intact")
    func parsesRows() throws {
        let entries = try RecordsRegister.parse(csv: registerFixtureCSV, calendar: calendar)
        #expect(entries.map(\.id) == ["R-004", "R-019", "R-087", "R-089", "R-101", "R-151", "R-191", "R-201"])
        let faa = try #require(entries.first)
        #expect(faa.agency == "FAA (Airports Division, Flight Standards, Audit & Evaluation, Policy/Environment)")
        #expect(faa.receiptNumber == "2025-01234")
        #expect(faa.type == "statutory")
        #expect(faa.topic == "KXYZ")
        #expect(faa.number == 4)
    }

    @Test("Rows without an R-number are skipped; a duplicated R-number keeps the last row")
    func skipsAndDeduplicates() throws {
        let csv = registerFixtureCSV
            + ",2026-11-01,email,Nobody,,No id,,,,,,,statutory,Other,original,,,\n"
            + "R-019,2026-07-04,email,Harbor Point Police Department,records@harborpointnj.us,Updated subject,,,none,Closed 28 Jul 2026,2026-07-28,,statutory,Other,original,,,\n"
        let entries = try RecordsRegister.parse(csv: csv, calendar: calendar)
        #expect(entries.count == 8)
        #expect(entries.first { $0.id == "R-019" }?.subject == "Updated subject")
    }

    @Test("A file that is not the register is rejected")
    func rejectsForeignCSV() {
        #expect(throws: RecordsRegisterError.self) {
            try RecordsRegister.parse(csv: "title,status\nA,open\n", calendar: calendar)
        }
    }

    @Test("Register dates: day, minute timestamp, and month-only")
    func parsesRegisterDates() {
        #expect(RecordsRegister.parseDate("2026-07-04", calendar: calendar) == date(2026, 7, 4))
        let stamped = RecordsRegister.parseDate("2026-11-19T07:01", calendar: calendar)
        #expect(stamped.map { calendar.startOfDay(for: $0) } == date(2026, 11, 19))
        #expect(stamped.map { calendar.component(.hour, from: $0) } == 7)
        // Month-only dates ("2025-07") land on the first of the month.
        #expect(RecordsRegister.parseDate("2025-07", calendar: calendar) == date(2025, 7, 1))
        #expect(RecordsRegister.parseDate("", calendar: calendar) == nil)
        #expect(RecordsRegister.parseDate("not a date", calendar: calendar) == nil)
    }
}

@Suite("Records register — classification")
struct RecordsRegisterClassificationTests {
    private func entry(_ id: String) throws -> RegisterEntry {
        try #require(try RecordsRegister.parse(csv: registerFixtureCSV, calendar: calendar).first { $0.id == id })
    }

    @Test("Federal agencies are FOIA, New Jersey agencies OPRA, everything else has no US clock")
    func classifiesLaw() throws {
        #expect(RecordsRegister.lawID(for: try entry("R-004")) == FederalFOIA.lawID)
        #expect(RecordsRegister.lawID(for: try entry("R-089")) == FederalFOIA.lawID)
        #expect(RecordsRegister.lawID(for: try entry("R-201")) == FederalFOIA.lawID)
        #expect(RecordsRegister.lawID(for: try entry("R-019")) == NewJerseyOPRA.lawID)
        #expect(RecordsRegister.lawID(for: try entry("R-087")) == NewJerseyOPRA.lawID)
        #expect(RecordsRegister.lawID(for: try entry("R-151")) == NewJerseyOPRA.lawID)
        // UK FOI and archive enquiries are tracked without a statutory clock.
        #expect(RecordsRegister.lawID(for: try entry("R-101")) == RecordsRegister.otherLawID)
        #expect(RecordsRegister.lawID(for: try entry("R-191")) == RecordsRegister.otherLawID)
    }

    @Test("New Jersey agencies are recognised without an OPRA subject: county, NJ domain, or a municipality in no other state")
    func classifiesNewJerseyWithoutOPRASubject() {
        func law(_ agency: String, _ recipient: String = "") -> String {
            var entry = RegisterEntry()
            entry.agency = agency
            entry.recipient = recipient
            entry.subject = "Police records"
            entry.type = "statutory"
            return RecordsRegister.lawID(for: entry)
        }
        #expect(law("Ocean County Prosecutor's Office") == NewJerseyOPRA.lawID)
        #expect(law("Police Department", "records@harborpointnj.us") == NewJerseyOPRA.lawID)
        #expect(law("Borough of Harbor Point") == NewJerseyOPRA.lawID)
        #expect(law("Maple Township Clerk") == NewJerseyOPRA.lawID)
        #expect(law("Cranberry Township, Pennsylvania") == RecordsRegister.otherLawID)
        #expect(law("Harbor Point Historical Society") == RecordsRegister.otherLawID)
    }

    @Test("Channels normalize onto submission methods")
    func classifiesChannel() {
        #expect(RecordsRegister.submissionMethod(forChannel: "email") == .email)
        #expect(RecordsRegister.submissionMethod(forChannel: "portal") == .portal)
        #expect(RecordsRegister.submissionMethod(forChannel: "email+portal") == .portal)
        #expect(RecordsRegister.submissionMethod(forChannel: "portal+email") == .portal)
        #expect(RecordsRegister.submissionMethod(forChannel: "paper") == .mail)
        #expect(RecordsRegister.submissionMethod(forChannel: "fax") == .fax)
    }

    @Test("Register status wording maps onto the status catalog")
    func classifiesStatus() {
        let cases: [(String, BuiltInStatus)] = [
            ("Closed Aug 2025 (about 100 files, $81 paid; 6 incident records)", .completed),
            ("Closed 17 Jul 2025 (pointed to a public database; nothing released)", .closed),
            ("Answered 20 Nov (Clerk's records by link)", .completed),
            ("Granted 18 Nov 2026 (names redacted)", .completed),
            ("Partly answered (Assessor 14:43: tax list)", .partialResponse),
            ("Open (acknowledged)", .acknowledged),
            ("Open: fee waiver denied 20 Nov; estimate pending", .acknowledged),
            ("Open", .submitted),
            ("Acknowledged", .acknowledged),
            ("Sent, awaiting ack", .submitted),
            ("pending", .submitted),
            ("No reply in mail (watch to 26 Nov)", .submitted),
            ("Denied: no records", .noResponsiveRecords),
            ("closed: no records", .noResponsiveRecords),
            ("Denied (no proof of identity); reopen request + appeal", .denied),
            ("Appeal pending review (6 Nov 2026)", .appealed),
            ("Withdrawn (duplicate of R-109; agency told 21 Nov)", .withdrawn),
            ("Closed at our request (superseded by 400001)", .withdrawn),
            ("Refused 09:25 (not an authorised method)", .closed),
            ("Superseded by new request 1000003-002 (5 Nov)", .closed),
            ("Replies 7, 14, 28 Jul 2026", .completed),
            ("Responses 15 Jul, 27 Jul (extension), 26 Aug; follow-up 26 Oct", .awaitingResponse),
            ("Unknown: no police reply in mail (unverified)", .submitted),
            ("Acknowledged 11-23, departments reply by 12/2", .acknowledged),
        ]
        for (text, expected) in cases {
            #expect(RecordsRegister.status(forStatusText: text) == expected, "\(text)")
        }
    }

    @Test("Receipt placeholders and mail ids are not receipts")
    func normalizesReceipts() {
        #expect(RecordsRegister.normalizedReceipt("2025-01234") == "2025-01234")
        #expect(RecordsRegister.normalizedReceipt("FOIPA 1000004-001") == "FOIPA 1000004-001")
        #expect(RecordsRegister.normalizedReceipt("none") == "")
        #expect(RecordsRegister.normalizedReceipt("pending") == "")
        #expect(RecordsRegister.normalizedReceipt("none (refused: email is not an authorised method)") == "")
        #expect(RecordsRegister.normalizedReceipt("not in subject") == "")
        #expect(RecordsRegister.normalizedReceipt("portal number not in mail") == "")
        #expect(RecordsRegister.normalizedReceipt("1a218e2d00b4315c") == "")
    }

    @Test("Hub paths, related rows, stated due dates, and titles are extracted")
    func extractsReferences() throws {
        let faa = try entry("R-004")
        #expect(RecordsRegister.hubPaths(in: faa.fileReferences) == [
            "Investigations/Sample Story - KXYZ/Records/FAA FOIA 2025-01234 (released Aug 2025)/",
            "Investigations/Sample Story - KXYZ/Requests received/FAA (FOIA 2025-01234)/",
        ])
        #expect(RecordsRegister.hubPaths(in: "mail 26248, 26128") == [])

        let licensing = try entry("R-151")
        #expect(RecordsRegister.relatedIDs(in: licensing, excluding: licensing.id) == ["R-109"])

        let commission = try entry("R-101")
        #expect(RecordsRegister.statedDueDate(in: commission.statusText, filedOn: commission.filedOn, calendar: calendar) == date(2026, 12, 17))
        #expect(RecordsRegister.statedDueDate(in: "Open (due 3 Dec 2026)", filedOn: nil, calendar: calendar) == date(2026, 12, 3))
        #expect(RecordsRegister.statedDueDate(in: "Open: reply due about 14 Dec 2026", filedOn: nil, calendar: calendar) == date(2026, 12, 14))
        #expect(RecordsRegister.statedDueDate(in: "Open (acknowledged)", filedOn: nil, calendar: calendar) == nil)

        #expect(RecordsRegister.cleanTitle("OPRA: Harbor Point Police Department records, 3 Jul 2026") == "Harbor Point Police Department records, 3 Jul 2026")
        #expect(RecordsRegister.cleanTitle("OPRA request: fuel-dispenser inspections") == "Fuel-dispenser inspections")
        #expect(RecordsRegister.cleanTitle("FOIA/PA: immigration file") == "Immigration file")
        #expect(RecordsRegister.cleanTitle("State Racing Commission minutes") == "State Racing Commission minutes")
    }
}

// MARK: - Statutory due dates for register rows

@Suite("Register due-date math")
@MainActor
struct RegisterDueDateTests {
    let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)

    @Test("OPRA: seven NJ business days, Thanksgiving skipped (filed Thu 19 Nov 2026 → Tue 1 Dec)")
    func opraAcrossThanksgiving() {
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 11, 19), lawID: NewJerseyOPRA.lawID) == date(2026, 12, 1))
    }

    @Test("OPRA: a Saturday filing starts the clock Monday (filed Sat 28 Nov 2026 → Tue 8 Dec)")
    func opraWeekendFiling() {
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 11, 28), lawID: NewJerseyOPRA.lawID) == date(2026, 12, 8))
    }

    @Test("FOIA: twenty federal working days across Thanksgiving (filed 19 Nov 2026 → Fri 18 Dec)")
    func foiaAcrossThanksgiving() {
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 11, 19), lawID: FederalFOIA.lawID) == date(2026, 12, 18))
    }

    @Test("FOIA: twenty working days across Christmas (filed Sat 28 Nov 2026 → Mon 28 Dec)")
    func foiaAcrossChristmas() {
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 11, 28), lawID: FederalFOIA.lawID) == date(2026, 12, 28))
    }

    @Test("Requests with no US statutory clock get no statutory due date")
    func otherLawHasNoClock() {
        #expect(engine.statutoryDueDate(forSubmissionOn: date(2026, 11, 19), lawID: RecordsRegister.otherLawID) == nil)
    }
}

// MARK: - Follow-up policy

@Suite("Follow-up policy")
struct FollowUpPolicyTests {
    let nj = BusinessDayCalculator(calendar: calendar, holidayProvider: NewJerseyHolidayProvider())
    let weekdays = BusinessDayCalculator(calendar: calendar, holidayProvider: WeekendsOnlyHolidayProvider())

    @Test("A statutory request is chased the business day after it falls due")
    func dayAfterDeadline() {
        let followUp = FollowUpPolicy.followUpDate(
            isOpen: true, submittedAt: date(2026, 11, 19), effectiveDueDate: date(2026, 12, 1),
            agencyStatedDueAt: nil, lastReplyAt: nil, override: nil, calculator: nj
        )
        #expect(followUp == date(2026, 12, 2))
    }

    @Test("A later due date the agency stated pushes the follow-up out")
    func agencyStatedDueWins() {
        let followUp = FollowUpPolicy.followUpDate(
            isOpen: true, submittedAt: date(2026, 11, 19), effectiveDueDate: date(2026, 12, 1),
            agencyStatedDueAt: date(2026, 12, 3), lastReplyAt: nil, override: nil, calculator: nj
        )
        #expect(followUp == date(2026, 12, 4))
    }

    @Test("Enquiries with no clock are chased twenty weekdays after the last contact")
    func enquiryWindow() {
        let fromFiling = FollowUpPolicy.followUpDate(
            isOpen: true, submittedAt: date(2026, 11, 25), effectiveDueDate: nil,
            agencyStatedDueAt: nil, lastReplyAt: nil, override: nil, calculator: weekdays
        )
        #expect(fromFiling == date(2026, 12, 23))
        let fromReply = FollowUpPolicy.followUpDate(
            isOpen: true, submittedAt: date(2026, 11, 25), effectiveDueDate: nil,
            agencyStatedDueAt: nil, lastReplyAt: date(2026, 12, 1), override: nil, calculator: weekdays
        )
        #expect(fromReply == date(2026, 12, 29))
    }

    @Test("A manual follow-up date wins; closed requests owe nothing")
    func overrideAndClosed() {
        #expect(FollowUpPolicy.followUpDate(
            isOpen: true, submittedAt: date(2026, 11, 19), effectiveDueDate: date(2026, 12, 1),
            agencyStatedDueAt: nil, lastReplyAt: nil, override: date(2026, 11, 30), calculator: nj
        ) == date(2026, 11, 30))
        #expect(FollowUpPolicy.followUpDate(
            isOpen: false, submittedAt: date(2026, 11, 19), effectiveDueDate: date(2026, 12, 1),
            agencyStatedDueAt: nil, lastReplyAt: nil, override: nil, calculator: nj
        ) == nil)
        #expect(FollowUpPolicy.followUpDate(
            isOpen: true, submittedAt: nil, effectiveDueDate: nil,
            agencyStatedDueAt: nil, lastReplyAt: nil, override: nil, calculator: weekdays
        ) == nil)
    }
}
