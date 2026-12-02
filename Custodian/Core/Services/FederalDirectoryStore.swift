//
//  FederalDirectoryStore.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The federal agency directory the app uses: the curated copy bundled
//  with the app, or a newer one the user fetched from FOIA.gov.
//
//  Refreshing is the app's only network call besides update checks, and
//  happens only when the user presses Refresh: a read-only GET of
//  FOIA.gov's public agency list, sending nothing about the user or the
//  library. The result is cached in Application Support and laid under
//  the curated data (FOIAGovDirectoryMapper.merge).
//

import Foundation
import Observation
import Security

/// The network seam, so tests never touch FOIA.gov.
nonisolated protocol FOIAGovFetching: Sendable {
    func fetch(_ url: URL) async throws -> (Data, Int)
}

nonisolated struct URLSessionFOIAGovFetcher: FOIAGovFetching {
    /// No cookies, no disk cache, nothing kept between refreshes.
    private static let session = URLSession(configuration: .ephemeral)

    func fetch(_ url: URL) async throws -> (Data, Int) {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await Self.session.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}

@MainActor
@Observable
final class FederalDirectoryStore {
    enum RefreshError: LocalizedError, Equatable {
        case rateLimited(usingDemoKey: Bool)
        case badKey
        case server(Int)
        case unreadable
        case offline(String)

        var errorDescription: String? {
            switch self {
            case .rateLimited(let demo):
                demo
                    ? "FOIA.gov's shared demo key has hit its limit. Add your own free api.data.gov key in Settings, or try again later."
                    : "FOIA.gov is limiting requests from your key right now. Try again in an hour."
            case .badKey:
                "FOIA.gov didn't accept the API key. Check it in Settings, or remove it to use the shared demo key."
            case .server(let code):
                "FOIA.gov answered with an error (HTTP \(code)). Try again later."
            case .unreadable:
                "FOIA.gov sent data Custodian couldn't read. Your current directory is unchanged."
            case .offline(let reason):
                "Couldn't reach FOIA.gov: \(reason)"
            }
        }
    }

    static let endpoint = "https://api.foia.gov/api/agency_components"
    static let demoKey = "DEMO_KEY"
    /// A safety stop: FOIA.gov lists a few hundred components.
    static let maxPages = 40

    /// The bundled curated directory; nil only for a broken build.
    let bundled: FederalAgencyDirectory?
    /// What the app shows and imports from.
    private(set) var directory: FederalAgencyDirectory?
    private(set) var isRefreshing = false
    private(set) var lastError: RefreshError?

    private let cacheURL: URL?
    private let fetcher: any FOIAGovFetching
    private let keyStore: FOIAGovAPIKeyStore
    private var nameIndex: [String: FederalAgencyRecord] = [:]

    init(
        bundled: FederalAgencyDirectory? = FederalAgencyDirectory.loadBundled(),
        cacheURL: URL? = FederalDirectoryStore.defaultCacheURL(),
        fetcher: any FOIAGovFetching = URLSessionFOIAGovFetcher(),
        keyStore: FOIAGovAPIKeyStore = FOIAGovAPIKeyStore()
    ) {
        self.bundled = bundled
        self.cacheURL = cacheURL
        self.fetcher = fetcher
        self.keyStore = keyStore
        let cached = cacheURL.flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode(FederalAgencyDirectory.self, from: $0) }
        apply(cached ?? bundled)
    }

    /// `Application Support/Custodian/FederalAgencies.json`.
    static func defaultCacheURL() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appending(path: "Custodian", directoryHint: .isDirectory)
            .appending(path: "FederalAgencies.json")
    }

    /// True once the user has refreshed from FOIA.gov at least once.
    var isRefreshed: Bool {
        guard let directory, let bundled else { return false }
        return directory.retrievedAt != bundled.retrievedAt || directory.agencies.count != bundled.agencies.count
    }

    // MARK: Lookup

    /// The directory record an agency in the library came from, matched
    /// by the name import gives it (which may carry its department).
    func record(forAgencyNamed name: String) -> FederalAgencyRecord? {
        nameIndex[name.lowercased()]
    }

    private func apply(_ directory: FederalAgencyDirectory?) {
        self.directory = directory
        var index: [String: FederalAgencyRecord] = [:]
        for record in directory?.agencies ?? [] {
            let unique = directory?.uniqueName(for: record).lowercased() ?? record.name.lowercased()
            index[unique] = index[unique] ?? record
        }
        nameIndex = index
    }

    // MARK: API key

    var hasPersonalKey: Bool { !(keyStore.read() ?? "").isEmpty }

    func setPersonalKey(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { keyStore.delete() } else { keyStore.save(trimmed) }
    }

    // MARK: Refresh

    /// Fetches every component from FOIA.gov, merges the curated data
    /// over it and caches the result. Leaves the current directory as it
    /// was on any failure.
    func refresh(on date: Date = .now) async {
        guard !isRefreshing, let base = bundled else { return }
        isRefreshing = true
        lastError = nil
        defer { isRefreshing = false }

        let key = keyStore.read().flatMap { $0.isEmpty ? nil : $0 } ?? Self.demoKey
        do {
            let fetched = try await fetchAll(apiKey: key)
            guard !fetched.isEmpty else { throw RefreshError.unreadable }
            let merged = FOIAGovDirectoryMapper.merge(
                fetched: fetched,
                curated: base,
                retrievedAt: Self.dayFormatter.string(from: date)
            )
            if let cacheURL {
                try? FileManager.default.createDirectory(
                    at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true
                )
                if let data = try? JSONEncoder().encode(merged) {
                    try? data.write(to: cacheURL, options: .atomic)
                }
            }
            apply(merged)
        } catch let error as RefreshError {
            lastError = error
        } catch {
            lastError = .offline(error.localizedDescription)
        }
    }

    /// Goes back to the directory bundled with the app.
    func revertToBundled() {
        if let cacheURL { try? FileManager.default.removeItem(at: cacheURL) }
        apply(bundled)
    }

    private func fetchAll(apiKey: String) async throws -> [FederalAgencyRecord] {
        var url = Self.firstPageURL(apiKey: apiKey)
        var records: [FederalAgencyRecord] = []
        for _ in 0..<Self.maxPages {
            guard let current = url else { break }
            // The key rides in the URL, and the next page's address comes
            // from the server's reply: never send it anywhere but FOIA.gov.
            guard Self.isFOIAGov(current) else { throw RefreshError.unreadable }
            let (data, status) = try await fetcher.fetch(current)
            switch status {
            case 200: break
            case 429: throw RefreshError.rateLimited(usingDemoKey: apiKey == Self.demoKey)
            case 401, 403: throw RefreshError.badKey
            default: throw RefreshError.server(status)
            }
            guard let page = try? FOIAGovDirectoryMapper.parse(data) else { throw RefreshError.unreadable }
            records += page.records
            url = page.next.map { Self.withKey($0, apiKey: apiKey) }
        }
        return records
    }

    /// Whether a URL is FOIA.gov's API over HTTPS.
    static func isFOIAGov(_ url: URL) -> Bool {
        url.scheme == "https" && url.host == URL(string: endpoint)?.host
    }

    static func firstPageURL(apiKey: String) -> URL? {
        var components = URLComponents(string: endpoint)
        components?.queryItems = [
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "page[limit]", value: "50"),
            URLQueryItem(name: "include", value: "agency,public_liaisons,request_form"),
        ]
        return components?.url
    }

    /// FOIA.gov's `next` links drop the key; put it back.
    static func withKey(_ url: URL, apiKey: String) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        var items = (components.queryItems ?? []).filter { $0.name != "api_key" }
        items.append(URLQueryItem(name: "api_key", value: apiKey))
        components.queryItems = items
        return components.url ?? url
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

// MARK: - Keychain

/// The user's own api.data.gov key, kept in the Keychain (not in the
/// preferences that backups copy).
nonisolated struct FOIAGovAPIKeyStore: Sendable {
    var service = "aszeremeta.CustodianApp.foia-gov-api-key"

    func read() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func save(_ key: String) {
        delete()
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrLabel as String: "Custodian FOIA.gov API key",
            kSecValueData as String: Data(key.utf8),
        ]
        SecItemAdd(attributes as CFDictionary, nil)
    }

    func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
