//
//  FOIAGovDirectoryTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The opt-in FOIA.gov directory refresh: JSON:API parsing, the curated
//  overlay, and the store's paging, errors and cache — against a fake
//  fetcher, never the network.
//

import Foundation
import Testing
@testable import Custodian

/// A page shaped like api.foia.gov's agency_components response.
private func page(_ components: [String], included: [String] = [], next: String? = nil) -> Data {
    let links = next.map { #""links":{"next":{"href":"\#($0)"}},"# } ?? #""links":{},"#
    return Data(#"{"jsonapi":{"version":"1.1"},\#(links)"data":[\#(components.joined(separator: ","))],"included":[\#(included.joined(separator: ","))]}"#.utf8)
}

private func component(
    id: String,
    title: String,
    abbreviation: String = "",
    web: String? = nil,
    emails: [String] = [],
    status: Bool = true,
    requestForm: Bool = false,
    agencyID: String = "agency-1",
    liaisonID: String? = nil,
    simpleMedian: String = "12"
) -> String {
    let webField = web.map { #"{"uri":"\#($0)"}"# } ?? "null"
    let emailList = emails.map { "\"\($0)\"" }.joined(separator: ",")
    let form = requestForm ? #"{"type":"webform","id":"form-\#(id)"}"# : "null"
    let liaisons = liaisonID.map { #"[{"type":"foia_personnel","id":"\#($0)"}]"# } ?? "[]"
    return #"""
    {"type":"agency_component","id":"\#(id)","attributes":{"status":\#(status),"title":"\#(title)","abbreviation":"\#(abbreviation)","telephone":"555-0100","email":[\#(emailList)],"submission_web":\#(webField),"submission_fax":"555-0199","website":{"uri":"https://example.gov/foia"},"submission_address":{"address_line1":"FOIA Office","address_line2":"1 Example Plaza","locality":"Washington","administrative_area":"DC","postal_code":"20001"},"reading_rooms":[{"uri":"https://example.gov/reading"}],"request_data_year":"2025","request_data_simple_median_days":"\#(simpleMedian)","request_data_complex_median_days":"<1","request_data_expedited_median_days":null},"relationships":{"agency":{"data":{"type":"agency","id":"\#(agencyID)"}},"public_liaisons":{"data":\#(liaisons)},"request_form":{"data":\#(form)}}}
    """#
}

private let exampleAgency = #"{"type":"agency","id":"agency-1","attributes":{"name":"Department of Examples","abbreviation":"DOX"}}"#
private let exampleLiaison = #"{"type":"foia_personnel","id":"person-1","attributes":{"title":"Public Liaison Office","email":["liaison@example.gov"],"phone":["555-0111"]}}"#

@Suite("FOIA.gov directory mapping")
struct FOIAGovDirectoryMapperTests {
    @Test("A component becomes a sourced record with FOIA.gov's form link")
    func mapsComponent() throws {
        let data = page(
            [component(id: "c1", title: "Office of Records", abbreviation: "OOR",
                       web: "https://records.example.gov/portal", emails: ["foia@example.gov"],
                       requestForm: true, liaisonID: "person-1")],
            included: [exampleAgency, exampleLiaison],
            next: "https://api.foia.gov/api/agency_components?page%5Boffset%5D=50"
        )
        let parsed = try FOIAGovDirectoryMapper.parse(data)
        let record = try #require(parsed.records.first)
        #expect(record.name == "Office of Records")
        #expect(record.abbreviation == "OOR")
        #expect(record.parentOrganization == "U.S. Department of Examples")
        #expect(record.submissionEmail == "foia@example.gov")
        #expect(record.portalURL == "https://records.example.gov/portal")
        #expect(record.foiaGovRequestURL == "https://www.foia.gov/request/agency-component/c1/")
        #expect(record.source == "https://www.foia.gov/agency-search.html?id=c1&type=component")
        #expect(record.mailingAddress == "FOIA Office\n1 Example Plaza\nWashington, DC 20001")
        #expect(record.publicLiaison == "Public Liaison Office · liaison@example.gov · 555-0111")
        #expect(record.readingRoomURL == "https://example.gov/reading")
        #expect(record.medianDaysSimple == 12)
        #expect(record.medianDaysComplex == 0.5)
        #expect(record.medianDaysExpedited == nil)
        #expect(record.submissionMethod == .portal)
        #expect(parsed.next?.absoluteString.contains("offset") == true)
    }

    @Test("Retired FOIAonline links are dropped; unpublished components skipped")
    func cleansData() throws {
        let data = page([
            component(id: "c2", title: "Legacy Office", web: "https://foiaonline.gov/foiaonline/action/public/home", emails: ["legacy@example.gov"]),
            component(id: "c3", title: "Closed Office", status: false),
            component(id: "c4", title: "Paper Office"),
        ], included: [exampleAgency])
        let records = try FOIAGovDirectoryMapper.parse(data).records
        #expect(records.map(\.name) == ["Legacy Office", "Paper Office"])
        #expect(records[0].portalURL.isEmpty)
        #expect(records[0].submissionMethod == .email)
        #expect(records[1].submissionMethod == .mail)
    }

    @Test("Anything but a JSON:API page is rejected")
    func rejectsGarbage() {
        #expect(throws: (any Error).self) { try FOIAGovDirectoryMapper.parse(Data("{}".utf8)) }
        #expect(throws: (any Error).self) { try FOIAGovDirectoryMapper.parse(Data("<html>".utf8)) }
    }

    @Test("Curated fields win, fresh contacts fill gaps, curated-only records stay")
    func merge() {
        var curated = FederalAgencyRecord(
            name: "Records Office (curated name)", parentOrganization: "U.S. Department of Examples",
            portalURL: "https://curated.example.gov", preferredSubmissionMethod: "portal",
            notes: "Curated note.", source: "https://example.gov/foia"
        )
        curated.foiaGovID = "c1"
        curated.appealRule = "90 working days"
        let curatedOnly = FederalAgencyRecord(name: "Not on FOIA.gov", source: "https://example.gov/x")

        var fresh = FederalAgencyRecord(
            name: "Office of Records", parentOrganization: "Department of Examples",
            submissionEmail: "foia@example.gov", portalURL: "https://fresh.example.gov",
            phone: "555-0100", source: "https://www.foia.gov/agency-search.html?id=c1&type=component"
        )
        fresh.foiaGovID = "c1"
        fresh.foiaGovRequestURL = "https://www.foia.gov/request/agency-component/c1/"
        fresh.medianDaysSimple = 9
        var brandNew = FederalAgencyRecord(name: "New Office", parentOrganization: "Department of Examples", source: "s")
        brandNew.foiaGovID = "c9"

        let directory = FederalAgencyDirectory(version: 2, retrievedAt: "2026-11-01", lawID: FederalFOIA.lawID,
                                               agencies: [curated, curatedOnly])
        let merged = FOIAGovDirectoryMapper.merge(fetched: [fresh, brandNew], curated: directory, retrievedAt: "2026-12-01")

        #expect(merged.retrievedAt == "2026-12-01")
        #expect(merged.agencies.count == 3)
        let kept = merged.agencies.first { $0.foiaGovID == "c1" }
        #expect(kept?.name == "Records Office (curated name)")
        #expect(kept?.portalURL == "https://curated.example.gov")
        #expect(kept?.notes == "Curated note.")
        #expect(kept?.appealRule == "90 working days")
        #expect(kept?.submissionEmail == "foia@example.gov")
        #expect(kept?.phone == "555-0100")
        #expect(kept?.foiaGovRequestURL == "https://www.foia.gov/request/agency-component/c1/")
        #expect(kept?.medianDaysSimple == 9)
        #expect(merged.agencies.contains { $0.name == "Not on FOIA.gov" })
        #expect(merged.agencies.contains { $0.name == "New Office" })
    }
}

/// Serves canned pages by offset; records every URL asked for.
private final class FakeFetcher: FOIAGovFetching, @unchecked Sendable {
    // @unchecked: tests drive it from one task at a time; the lock-free
    // array is only read after the awaited refresh returns.
    var responses: [(Data, Int)]
    var requested: [URL] = []

    init(_ responses: [(Data, Int)]) { self.responses = responses }

    func fetch(_ url: URL) async throws -> (Data, Int) {
        requested.append(url)
        return responses.isEmpty ? (Data(), 500) : responses.removeFirst()
    }
}

@Suite("FOIA.gov directory refresh")
@MainActor
struct FederalDirectoryStoreTests {
    private func bundled() -> FederalAgencyDirectory {
        FederalAgencyDirectory(version: 2, retrievedAt: "2026-11-30", lawID: FederalFOIA.lawID, agencies: [
            FederalAgencyRecord(name: "Bundled Office", source: "https://example.gov"),
        ])
    }

    private func scratchCache() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: "FederalDirectoryTests-\(UUID().uuidString)", directoryHint: .isDirectory)
            .appending(path: "FederalAgencies.json")
    }

    private func keyStore() -> FOIAGovAPIKeyStore {
        FOIAGovAPIKeyStore(service: "CustodianTests-\(UUID().uuidString)")
    }

    @Test("Pages are followed with the key restored, merged, cached and reloaded")
    func refreshPagesAndCaches() async throws {
        let cache = scratchCache()
        let fetcher = FakeFetcher([
            (page([component(id: "c1", title: "First Office")], included: [exampleAgency],
                  next: "https://api.foia.gov/api/agency_components?page%5Boffset%5D=50"), 200),
            (page([component(id: "c2", title: "Second Office")], included: [exampleAgency]), 200),
        ])
        let store = FederalDirectoryStore(bundled: bundled(), cacheURL: cache, fetcher: fetcher, keyStore: keyStore())
        #expect(store.isRefreshed == false)

        await store.refresh(on: Date(timeIntervalSince1970: 1_800_000_000))

        #expect(store.lastError == nil)
        #expect(fetcher.requested.count == 2)
        #expect(fetcher.requested.allSatisfy { $0.query?.contains("api_key=DEMO_KEY") == true })
        let names = Set(store.directory?.agencies.map(\.name) ?? [])
        #expect(names == ["First Office", "Second Office", "Bundled Office"])
        #expect(store.isRefreshed)
        #expect(store.record(forAgencyNamed: "first office")?.foiaGovID == "c1")

        // A new store (next launch) reads the cache.
        let relaunched = FederalDirectoryStore(bundled: bundled(), cacheURL: cache, fetcher: FakeFetcher([]), keyStore: keyStore())
        #expect(relaunched.directory?.agencies.count == 3)

        relaunched.revertToBundled()
        #expect(relaunched.directory?.agencies.map(\.name) == ["Bundled Office"])
        #expect(!FileManager.default.fileExists(atPath: cache.path))
    }

    @Test("Rate limits and bad data leave the directory untouched")
    func failuresKeepDirectory() async {
        let limited = FederalDirectoryStore(
            bundled: bundled(), cacheURL: scratchCache(),
            fetcher: FakeFetcher([(Data(), 429)]), keyStore: keyStore()
        )
        await limited.refresh()
        #expect(limited.lastError == .rateLimited(usingDemoKey: true))
        #expect(limited.directory?.agencies.map(\.name) == ["Bundled Office"])
        #expect(limited.lastError?.errorDescription?.contains("api.data.gov") == true)

        let garbage = FederalDirectoryStore(
            bundled: bundled(), cacheURL: scratchCache(),
            fetcher: FakeFetcher([(Data("<html>".utf8), 200)]), keyStore: keyStore()
        )
        await garbage.refresh()
        #expect(garbage.lastError == .unreadable)
        #expect(garbage.isRefreshed == false)
    }

    @Test("FOIA.gov's next links get the key back")
    func keyRestored() throws {
        let next = try #require(URL(string: "https://api.foia.gov/api/agency_components?page%5Boffset%5D=50"))
        let url = FederalDirectoryStore.withKey(next, apiKey: "abc")
        #expect(url.query?.contains("api_key=abc") == true)
        #expect(url.query?.contains("offset") == true)
    }
}
