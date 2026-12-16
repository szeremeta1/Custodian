//
//  PrintSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Printing: how every printout and PDF Custodian makes looks.
//  Letterhead and logo, the sender block, header and footer, page numbers,
//  date stamp, confidentiality banner, watermark, Bates-style page IDs,
//  paper, margins, font, and which sections of a case file print. The page
//  on the right is rendered by the same print engine as a real printout, so
//  it changes as you do. The print dialog edits a copy of these for one job.
//

import PDFKit
import SwiftUI
import UniformTypeIdentifiers

struct PrintSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var sample: PrintSample = .letter
    @State private var isChoosingLogo = false
    @State private var logoProblem: String?

    private var profile: Binding<PrintProfile> {
        Binding(
            get: { environment.settings.printProfile },
            set: { environment.settings.printProfile = $0 }
        )
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            form
            Divider()
            preview
                .frame(width: 244)
        }
        .fileImporter(isPresented: $isChoosingLogo, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url), let png = PrintLogo.normalized(data) {
                profile.wrappedValue.logoData = png
                logoProblem = nil
            } else {
                logoProblem = "That file isn't an image Custodian can read."
            }
        }
    }

    // MARK: Form

    private var form: some View {
        @Bindable var settings = environment.settings
        let p = profile
        return Form {
            Section {
                Toggle("Print a letterhead on letters and reports", isOn: p.showLetterhead)
                LabeledContent("Logo") {
                    HStack {
                        if let data = p.wrappedValue.logoData, let image = NSImage(data: data) {
                            Image(nsImage: image)
                                .resizable().scaledToFit()
                                .frame(maxWidth: 60, maxHeight: 24)
                        }
                        Button(p.wrappedValue.logoData == nil ? "Choose…" : "Change…") { isChoosingLogo = true }
                        if p.wrappedValue.logoData != nil {
                            Button("Remove") { p.wrappedValue.logoData = nil }
                        }
                    }
                }
                if let logoProblem {
                    Text(logoProblem).font(.caption).foregroundStyle(.red)
                }
                if p.wrappedValue.logoData != nil {
                    Picker("Logo position", selection: p.logoPlacement) {
                        ForEach(LogoPlacement.allCases) { Text($0.displayName).tag($0) }
                    }
                    LabeledContent("Logo height") {
                        Slider(value: p.logoHeight, in: 16...90)
                    }
                    Toggle("Small logo in every page header", isOn: p.logoOnEveryPage)
                }
                Toggle("Use my Requester details", isOn: p.useRequesterIdentity)
                if !p.wrappedValue.useRequesterIdentity {
                    TextField("Name", text: p.senderName)
                    TextField("Address", text: p.senderAddress, axis: .vertical).lineLimit(2...3)
                    TextField("Phone", text: p.senderPhone)
                    TextField("Email", text: p.senderEmail)
                }
            } header: {
                Text("Letterhead")
            } footer: {
                note(p.wrappedValue.useRequesterIdentity
                     ? "The name, address, phone and email come from Settings → Requester. Nothing prints until you fill them in."
                     : "These print instead of your Requester details, on printouts only.")
            }

            Section {
                TextField("Header", text: p.headerText, prompt: Text("e.g. {{TITLE}}"))
                TextField("Footer", text: p.footerText, prompt: Text("e.g. {{REFERENCE}} · {{NAME}}"))
                Picker("Page numbers", selection: p.pageNumbers) {
                    ForEach(PageNumberStyle.allCases) { Text($0.displayName).tag($0) }
                }
                Toggle("Leave the number off one-page printouts", isOn: p.hidePageNumberOnSinglePage)
                    .disabled(p.wrappedValue.pageNumbers == .none)
                Picker("Date stamp", selection: p.dateStamp) {
                    ForEach(PrintDateStyle.allCases) { Text($0.displayName).tag($0) }
                }
            } header: {
                Text("Header and Footer")
            } footer: {
                note("In the header and footer, {{TITLE}}, {{REFERENCE}}, {{AGENCY}}, {{NAME}}, {{DATE}}, {{PAGE}} and {{PAGES}} fill in for each printout.")
            }

            Section {
                Picker("Banner", selection: p.confidentiality) {
                    ForEach(ConfidentialityPreset.allCases) { Text($0.displayName).tag($0) }
                }
                if p.wrappedValue.confidentiality == .custom {
                    TextField("Banner text", text: p.customConfidentiality, prompt: Text("e.g. FOR INTERNAL USE ONLY"))
                }
                if p.wrappedValue.confidentiality != .none {
                    Picker("Print it", selection: p.confidentialityPlacement) {
                        ForEach(BannerPlacement.allCases) { Text($0.displayName).tag($0) }
                    }
                }
            } header: {
                Text("Confidentiality")
            } footer: {
                note("A banner is a marking, not legal advice: use the one your situation calls for.")
            }

            Section {
                Toggle("Watermark", isOn: p.watermarkEnabled)
                if p.wrappedValue.watermarkEnabled {
                    HStack {
                        TextField("Text", text: p.watermarkText)
                        Menu("Presets") {
                            ForEach(["DRAFT", "COPY", "CONFIDENTIAL", "NOT FILED", "SAMPLE"], id: \.self) { word in
                                Button(word) { p.wrappedValue.watermarkText = word }
                            }
                        }
                        .fixedSize()
                    }
                    LabeledContent("Opacity") {
                        Slider(value: p.watermarkOpacity, in: PrintProfile.opacityRange)
                    }
                    LabeledContent("Angle \(Int(p.wrappedValue.watermarkAngle))°") {
                        Slider(value: p.watermarkAngle, in: PrintProfile.angleRange, step: 1)
                    }
                }
            } header: {
                Text("Watermark")
            }

            Section {
                Toggle("Stamp page IDs", isOn: p.batesEnabled)
                if p.wrappedValue.batesEnabled {
                    TextField("Prefix", text: p.batesPrefix, prompt: Text("e.g. REQ-"))
                    TextField("Start at", value: p.batesStart, format: .number.grouping(.never))
                    Stepper("Digits: \(p.wrappedValue.batesDigits)", value: p.batesDigits, in: PrintProfile.batesDigitRange)
                    Toggle("Next printout continues the numbering", isOn: p.batesContinues)
                    LabeledContent("First page") {
                        Text(BatesNumbering(profile: p.wrappedValue)?.id(forPage: 0) ?? "")
                            .monospaced()
                    }
                }
            } header: {
                Text("Page IDs (Bates)")
            } footer: {
                note("Each page gets its own ID at the bottom right, like Bates numbers on produced records. “Print with Page Stamps…” on a filed document stamps a copy; the original is never changed.")
            }

            Section {
                Picker("Paper", selection: p.paper) {
                    ForEach(PrintPaperSize.allCases) { Text($0.displayName).tag($0) }
                }
                LabeledContent("Margins \(p.wrappedValue.marginInches.formatted(.number.precision(.fractionLength(2)))) in") {
                    Slider(value: p.marginInches, in: PrintProfile.marginRange, step: 0.05)
                }
                Picker("Font", selection: p.fontFamily) {
                    ForEach(PrintFontFamily.allCases) { Text($0.displayName).tag($0) }
                }
                Stepper("Size: \(Int(p.wrappedValue.fontSize)) pt", value: p.fontSize, in: PrintProfile.fontSizeRange, step: 1)
            } header: {
                Text("Page")
            }

            Section {
                Toggle("Summary", isOn: p.sections.summary)
                Toggle("Deadlines", isOn: p.sections.deadlines)
                Toggle("Timeline", isOn: p.sections.timeline)
                Toggle("Correspondence list", isOn: p.sections.correspondence)
                Toggle("Text of each email", isOn: p.sections.correspondenceBodies)
                    .disabled(!p.wrappedValue.sections.correspondence)
                Toggle("Documents on file", isOn: p.sections.attachmentsList)
                Toggle("Fees", isOn: p.sections.fees)
                Toggle("Exemptions and appeals", isOn: p.sections.exemptionsAndAppeals)
                Toggle("My notes", isOn: p.sections.notes)
                Toggle("Withhold the text of private notes", isOn: p.redactPrivateNotes)
                    .disabled(!p.wrappedValue.sections.notes)
                Toggle("Tags, workspace and assignee", isOn: p.sections.internalTags)
            } header: {
                Text("Case File Contents")
            } footer: {
                note("Your notes and tags are yours, so they stay off a printed case file unless you turn them on. With private notes withheld, each note prints as “[Private note withheld]”, so the file shows you kept notes without showing them.")
            }

            Section {
                Button("Reset Printing to Defaults", role: .destructive) {
                    environment.settings.printProfile = .standard
                }
            }
        }
        .formStyle(.grouped)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
    }

    // MARK: Preview

    private var preview: some View {
        let p = profile.wrappedValue
        let identity = environment.printing.identity(for: p)
        let output = PrintEngine.render(sample.document, profile: p, identity: identity.isEmpty ? PrintSample.exampleIdentity : identity)
        return VStack(spacing: 8) {
            Picker("Preview", selection: $sample) {
                ForEach(PrintSample.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            PrintPDFPreview(data: output?.data)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(.separator))
                .shadow(radius: 2, y: 1)
            Text(identity.isEmpty ? "Sample details shown until you fill in Requester." : "A sample page. Your details are shown.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(10)
    }
}

/// Shows PDF bytes, re-reading them whenever they change.
struct PrintPDFPreview: NSViewRepresentable {
    let data: Data?

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.autoScales = true
        view.backgroundColor = .windowBackgroundColor
        view.displaysPageBreaks = true
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        let page = view.currentPage.flatMap { view.document?.index(for: $0) } ?? 0
        view.document = data.flatMap { PDFDocument(data: $0) }
        if let target = view.document?.page(at: page) { view.go(to: target) }
        view.autoScales = true
    }
}

/// The invented pages the preview shows: nobody's real details.
enum PrintSample: String, CaseIterable, Identifiable {
    case letter
    case caseFile

    var id: String { rawValue }
    var displayName: String { self == .letter ? "Letter" : "Case file" }

    static let exampleIdentity = PrintIdentity(
        name: "Jordan Example", address: "100 Sample Street\nExample City, EX 00000", phone: "(555) 010-0100", email: "jordan@example.org"
    )

    var document: PrintDocument {
        switch self {
        case .letter:
            return PrintDocument(kind: .letter, title: "Records request", reference: "REQ-0001", agency: "Township of Example", blocks: [.letterBody("""
            December 16, 2026

            Records Custodian
            Township of Example
            1 Municipal Way
            Example City, EX 00000

            Re: Request for public records

            Dear Records Custodian:

            Under the state public records law, I request copies of the following records: the minutes of the township council meetings held in October and November 2026, and any contracts for snow removal approved this year.

            Please send the records by email. If any part of this request is denied, please cite the specific exemption and release every part that can be separated.

            Thank you for your help.

            Sincerely,
            Jordan Example
            """)])
        case .caseFile:
            return PrintDocument(kind: .caseFile, title: "Case file: Council minutes", reference: "REQ-0001", agency: "Township of Example", blocks: [
                .heading("Council minutes", level: 1),
                .note("Case file · printed Dec 16, 2026 · Reference REQ-0001"),
                .heading("Summary", level: 2),
                .keyValues([
                    .init(label: "Agency", value: "Township of Example"),
                    .init(label: "Law", value: "Example Open Records Act"),
                    .init(label: "Status", value: "Awaiting response"),
                    .init(label: "Filed", value: "Dec 1, 2026"),
                ]),
                .heading("Deadlines", level: 2),
                .keyValues([.init(label: "Response due", value: "Dec 10, 2026 (statutory)")]),
                .heading("Timeline", level: 2),
                .table(PrintTable(
                    columns: [.init(title: "Date", weight: 1.1), .init(title: "Event", weight: 2), .init(title: "Detail", weight: 3.4)],
                    rows: [["Dec 1, 2026", "Submitted", "Sent by email"], ["Dec 3, 2026", "Acknowledged", "Reply from the clerk"], ["Dec 10, 2026", "Deadline passed", "No records yet"]]
                )),
                .heading("Fees", level: 2),
                .note("No fees recorded."),
            ])
        }
    }
}
