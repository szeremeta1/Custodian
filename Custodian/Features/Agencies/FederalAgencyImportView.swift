//
//  FederalAgencyImportView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Opt-in browser for the federal FOIA agency directory: search the few
//  hundred components FOIA.gov lists, pick the ones you work with, see
//  what's already in your library, import with one click. Nothing is
//  ever added silently.
//

import SwiftData
import SwiftUI

struct FederalAgencyImportView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var selected: Set<String> = []
    @State private var existing: Set<String> = []
    @State private var importedCount: Int?
    @State private var searchText = ""

    private var directory: FederalAgencyDirectory? { environment.federalDirectory.directory }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let directory {
                agencyList(directory)
            } else {
                ContentUnavailableView(
                    "Directory Unavailable",
                    systemImage: "building.columns",
                    description: Text("The agency directory could not be loaded.")
                )
                .frame(maxHeight: .infinity)
            }
            Divider()
            footer
        }
        .frame(width: 620, height: 660)
        .onAppear { existing = FederalAgencyImporter.existingNames(context: modelContext) }
        .alert("Agencies Added", isPresented: Binding(
            get: { importedCount != nil },
            set: { if !$0 { importedCount = nil; dismiss() } }
        )) {
            Button("Done") { importedCount = nil; dismiss() }
        } message: {
            Text("\(importedCount ?? 0) federal agenc\((importedCount ?? 0) == 1 ? "y was" : "ies were") added to your library, set to FOIA by default.")
        }
    }

    // MARK: Header and footer

    private var header: some View {
        VStack(spacing: 8) {
            Text("Federal FOIA Agencies")
                .font(.headline)
            if let directory {
                Text("\(directory.agencies.count) agencies and components from FOIA.gov and official FOIA pages, as of \(directory.retrievedAt). Each record cites its source.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            TextField("Search agencies", text: $searchText, prompt: Text("Search by name, abbreviation or department"))
                .textFieldStyle(.roundedBorder)
        }
        .padding(.top, 18)
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    private var footer: some View {
        HStack {
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button(allVisibleSelected ? "Deselect Shown" : "Select Shown") {
                toggleVisible()
            }
            .disabled(directory == nil)
            Spacer()
            Button("Add \(selected.count) Agenc\(selected.count == 1 ? "y" : "ies")") {
                runImport()
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .disabled(selected.isEmpty)
        }
        .padding()
    }

    // MARK: List

    @ViewBuilder
    private func agencyList(_ directory: FederalAgencyDirectory) -> some View {
        let groups = groupedAgencies(directory)
        if groups.isEmpty {
            ContentUnavailableView.search(text: searchText)
                .frame(maxHeight: .infinity)
        } else {
            List {
                ForEach(groups, id: \.department) { group in
                    Section(group.department) {
                        ForEach(group.records) { record in
                            FederalAgencyRow(
                                record: record,
                                alreadyPresent: existing.contains(directory.uniqueName(for: record).lowercased()),
                                isSelected: Binding(
                                    get: { selected.contains(record.id) },
                                    set: { include in
                                        if include { selected.insert(record.id) } else { selected.remove(record.id) }
                                    }
                                )
                            )
                        }
                    }
                }
            }
            .listStyle(.inset)
        }
    }

    // MARK: Data

    private struct DepartmentGroup {
        var department: String
        var records: [FederalAgencyRecord]
    }

    private func matches(_ record: FederalAgencyRecord) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return true }
        return [record.name, record.abbreviation, record.parentOrganization]
            .contains { $0.localizedStandardContains(query) }
    }

    private func groupedAgencies(_ directory: FederalAgencyDirectory) -> [DepartmentGroup] {
        var groups: [String: [FederalAgencyRecord]] = [:]
        for record in directory.agencies where matches(record) {
            let key = record.parentOrganization.isEmpty ? "Independent Agencies" : record.parentOrganization
            groups[key, default: []].append(record)
        }
        return groups
            .map { DepartmentGroup(department: $0.key, records: $0.value.sorted { $0.name < $1.name }) }
            .sorted {
                // Departments first (alphabetical), independents last.
                if $0.department == "Independent Agencies" { return false }
                if $1.department == "Independent Agencies" { return true }
                return $0.department < $1.department
            }
    }

    /// Records the search shows that aren't in the library yet.
    private var visibleSelectable: [FederalAgencyRecord] {
        guard let directory else { return [] }
        return directory.agencies.filter {
            matches($0) && !existing.contains(directory.uniqueName(for: $0).lowercased())
        }
    }

    private var allVisibleSelected: Bool {
        let visible = visibleSelectable
        return !visible.isEmpty && visible.allSatisfy { selected.contains($0.id) }
    }

    private func toggleVisible() {
        let ids = Set(visibleSelectable.map(\.id))
        if allVisibleSelected {
            selected.subtract(ids)
        } else {
            selected.formUnion(ids)
        }
    }

    private func runImport() {
        guard let directory else { return }
        let records = directory.agencies.filter { selected.contains($0.id) }
        importedCount = FederalAgencyImporter.importRecords(records, from: directory, context: modelContext)
    }
}

/// One directory entry: checkbox, name, and how the agency takes requests.
private struct FederalAgencyRow: View {
    let record: FederalAgencyRecord
    let alreadyPresent: Bool
    @Binding var isSelected: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Toggle(record.name, isOn: $isSelected)
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(alreadyPresent)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(record.name)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(alreadyPresent ? .secondary : .primary)
                    if !record.abbreviation.isEmpty {
                        Text(record.abbreviation)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                details
            }
            Spacer()
        }
        .padding(.vertical, 2)
        .help(record.notes.isEmpty ? record.name : record.notes)
    }

    private var details: some View {
        HStack(spacing: 10) {
            Label(record.submissionMethod.displayName, systemImage: record.submissionMethod.systemImage)
            if !record.foiaGovRequestURL.isEmpty {
                Label("FOIA.gov", systemImage: "checkmark.seal")
                    .help("Requests can be filed through FOIA.gov's form for this component")
            }
            if record.portalOnly {
                Label("Portal only", systemImage: "exclamationmark.triangle")
            }
            if let median = record.medianDaysSimple {
                Text("Simple requests: \(FederalAgencyRow.daysText(median)) median")
                    .help("Median processing time for simple requests, FY\(record.processingDataYear)")
            }
            if alreadyPresent {
                Text("Already in library")
                    .foregroundStyle(.tertiary)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    static func daysText(_ days: Double) -> String {
        days < 1 ? "under 1 day" : "\(Int(days.rounded())) day\(Int(days.rounded()) == 1 ? "" : "s")"
    }
}
