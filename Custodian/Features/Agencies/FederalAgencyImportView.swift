//
//  FederalAgencyImportView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Opt-in browser for the bundled federal FOIA agency directory: pick the
//  agencies you actually work with, see what's already in your library,
//  import with one click. Nothing is ever added silently.
//

import SwiftData
import SwiftUI

struct FederalAgencyImportView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var directory: FederalAgencyDirectory?
    @State private var selected: Set<String> = []
    @State private var existing: Set<String> = []
    @State private var importedCount: Int?

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                Text("Federal FOIA Agencies")
                    .font(.headline)
                if let directory {
                    Text("Curated from official sources, retrieved \(directory.retrievedAt). Each agency's record cites where its details came from.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.top, 18)
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            Divider()

            if let directory {
                List {
                    ForEach(groupedAgencies(directory), id: \.department) { group in
                        Section(group.department) {
                            ForEach(group.records) { record in
                                row(for: record)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            } else {
                ContentUnavailableView(
                    "Directory Unavailable",
                    systemImage: "building.columns",
                    description: Text("The bundled agency directory could not be loaded.")
                )
                .frame(maxHeight: .infinity)
            }

            Divider()

            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)

                Button(allSelectableSelected ? "Deselect All" : "Select All") {
                    toggleSelectAll()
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
        .frame(width: 560, height: 620)
        .onAppear(perform: load)
        .alert("Agencies Added", isPresented: Binding(
            get: { importedCount != nil },
            set: { if !$0 { importedCount = nil; dismiss() } }
        )) {
            Button("Done") { importedCount = nil; dismiss() }
        } message: {
            Text("\(importedCount ?? 0) federal agenc\((importedCount ?? 0) == 1 ? "y was" : "ies were") added to your library, set to FOIA by default.")
        }
    }

    // MARK: Rows

    @ViewBuilder
    private func row(for record: FederalAgencyRecord) -> some View {
        let alreadyPresent = directory.map {
            existing.contains($0.uniqueName(for: record).lowercased())
        } ?? false

        HStack(spacing: 10) {
            Toggle("", isOn: Binding(
                get: { selected.contains(record.id) },
                set: { include in
                    if include { selected.insert(record.id) } else { selected.remove(record.id) }
                }
            ))
            .toggleStyle(.checkbox)
            .labelsHidden()
            .disabled(alreadyPresent)

            VStack(alignment: .leading, spacing: 2) {
                Text(record.name)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(alreadyPresent ? .secondary : .primary)
                HStack(spacing: 6) {
                    Label(record.submissionMethod.displayName, systemImage: record.submissionMethod.systemImage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if alreadyPresent {
                        Text("Already in library")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            Spacer()
        }
        .padding(.vertical, 2)
    }

    // MARK: Data

    private struct DepartmentGroup {
        var department: String
        var records: [FederalAgencyRecord]
    }

    private func groupedAgencies(_ directory: FederalAgencyDirectory) -> [DepartmentGroup] {
        var groups: [String: [FederalAgencyRecord]] = [:]
        for record in directory.agencies {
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

    private var allSelectableSelected: Bool {
        guard let directory else { return false }
        let selectable = directory.agencies.filter {
            !existing.contains(directory.uniqueName(for: $0).lowercased())
        }
        return !selectable.isEmpty && selectable.allSatisfy { selected.contains($0.id) }
    }

    private func toggleSelectAll() {
        guard let directory else { return }
        if allSelectableSelected {
            selected.removeAll()
        } else {
            selected = Set(
                directory.agencies
                    .filter { !existing.contains(directory.uniqueName(for: $0).lowercased()) }
                    .map(\.id)
            )
        }
    }

    private func load() {
        directory = FederalAgencyDirectory.loadBundled()
        existing = FederalAgencyImporter.existingNames(context: modelContext)
    }

    private func runImport() {
        guard let directory else { return }
        let records = directory.agencies.filter { selected.contains($0.id) }
        importedCount = FederalAgencyImporter.importRecords(records, from: directory, context: modelContext)
    }
}
