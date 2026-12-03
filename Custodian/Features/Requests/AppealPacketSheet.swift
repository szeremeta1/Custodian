//
//  AppealPacketSheet.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Export Appeal Packet: the record a GRC complaint, a FOIA appeal or a
//  court complaint attaches, as one PDF. Pick the venue (its wording
//  comes from the law provider) and the exhibits; the summary, request,
//  chronology, exemption ledger and exhibit index are always in it.
//

import AppKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct AppealPacketSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest
    /// The venue to start on; nil starts on the request's latest appeal.
    var venueID: String?

    @State private var selectedVenueID = ""
    @State private var candidates: [AppealPacketService.Candidate] = []
    @State private var chosen: Set<PersistentIdentifier> = []

    private var venues: [AppealVenue] {
        environment.appealPackets.venues(for: request)
    }

    private var selectedVenue: AppealVenue? {
        venues.first { $0.id == selectedVenueID } ?? venues.first
    }

    private var profile: AppealPacketProfile {
        environment.appealPackets.profile(for: request, venue: selectedVenue)
    }

    var body: some View {
        SheetScaffold(title: "Export Appeal Packet", confirmTitle: "Export…") {
            Section {
                if venues.count > 1 {
                    Picker("Venue", selection: $selectedVenueID) {
                        ForEach(venues) { venue in
                            Text(venue.name).tag(venue.id)
                        }
                    }
                }
                LabeledContent("Filing", value: profile.filingName)
                LabeledContent("Timeline entries", value: "\(request.eventList.count)")
                LabeledContent("Exemptions claimed", value: "\(request.exemptionList.count)")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("One PDF: a summary, the request, the chronology, the exemptions claimed, an exhibit index with page numbers, then each exhibit behind a cover page.")
                    ForEach(profile.filingNotes, id: \.self) { note in
                        Text(note)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Section {
                if candidates.isEmpty {
                    Text("This request has no documents or saved messages.")
                        .foregroundStyle(.secondary)
                } else {
                    exhibitList
                }
            } header: {
                Text("Exhibits")
            } footer: {
                if !candidates.isEmpty {
                    Text("\(chosen.count) of \(candidates.count) chosen, oldest first. PDFs, images, saved emails and text files go in as pages; anything else is listed in the index to send beside the packet.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } onConfirm: {
            AppealPacketExport.run(
                request: request, venue: selectedVenue, exhibitIDs: chosen,
                environment: environment, context: modelContext
            )
        }
        .onAppear {
            let packets = environment.appealPackets
            selectedVenueID = venues.first { $0.id == venueID }?.id ?? packets.suggestedVenue(for: request)?.id ?? ""
            candidates = packets.candidates(for: request)
            chosen = Set(candidates.filter(\.isSuggested).map(\.id))
        }
    }

    private var exhibitList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(candidates) { candidate in
                    Toggle(isOn: isChosen(candidate.id)) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(candidate.exhibit.name)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text(caption(for: candidate.exhibit))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .toggleStyle(.checkbox)
                    .help(candidate.exhibit.name)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 220)
    }

    private func isChosen(_ id: PersistentIdentifier) -> Binding<Bool> {
        Binding(
            get: { chosen.contains(id) },
            set: { isOn in
                if isOn { chosen.insert(id) } else { chosen.remove(id) }
            }
        )
    }

    /// "Response Letter · Nov 12, 2026", "Email · Nov 12, 2026".
    private func caption(for exhibit: AppealPacketInput.Exhibit) -> String {
        let kind = exhibit.kind == .email ? "Email" : exhibit.detail
        return [kind, exhibit.date.custodianDateText].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// The save panel, the export, and the note about what was written.
@MainActor
enum AppealPacketExport {
    static func run(
        request: RecordsRequest,
        venue: AppealVenue?,
        exhibitIDs: Set<PersistentIdentifier>,
        environment: AppEnvironment,
        context: ModelContext
    ) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = AppealPacket.suggestedFileName(title: request.displayTitle)
        guard panel.runModal() == .OK, let destination = panel.url else { return }

        Task {
            do {
                let result = try await environment.appealPackets.export(
                    request, venue: venue, exhibitIDs: exhibitIDs, to: destination, context: context
                )
                report(result, at: destination)
            } catch {
                let alert = NSAlert()
                alert.messageText = "The appeal packet wasn’t saved."
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }

    /// What went in, what didn't, and the file's fingerprint.
    static func summary(of result: AppealPacketResult) -> String {
        var lines = [
            "\(result.pageCount) page\(result.pageCount == 1 ? "" : "s"), "
                + "\(result.includedExhibits) exhibit\(result.includedExhibits == 1 ? "" : "s").",
        ]
        for exhibit in result.leftOut {
            lines.append("Exhibit \(exhibit.label) (\(exhibit.name)) is not in the file. \(exhibit.leftOutBecause)")
        }
        let changed = result.exhibits.count(where: { $0.status == .changed })
        if changed > 0 {
            lines.append("\(changed) exhibit\(changed == 1 ? " has" : "s have") changed since \(changed == 1 ? "it was" : "they were") filed. The packet says so.")
        }
        lines.append("")
        lines.append("File fingerprint (SHA-256):\n\(result.fingerprint)")
        lines.append("")
        lines.append("The fingerprint is also on the request’s timeline.")
        return lines.joined(separator: "\n")
    }

    private static func report(_ result: AppealPacketResult, at destination: URL) {
        let alert = NSAlert()
        alert.messageText = "Appeal packet saved"
        alert.informativeText = summary(of: result)
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Show in Finder")
        alert.addButton(withTitle: "Copy Fingerprint")
        switch alert.runModal() {
        case .alertSecondButtonReturn:
            NSWorkspace.shared.activateFileViewerSelecting([destination])
        case .alertThirdButtonReturn:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(result.fingerprint, forType: .string)
        default:
            break
        }
    }
}
