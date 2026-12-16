//
//  PrintService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The one way anything in the app reaches paper or a PDF file. A surface
//  describes a `PrintJob` (a title and how to render it for a profile);
//  the service shows the system print panel with a live preview and an
//  options accessory (confidentiality, watermark, page IDs, sections…)
//  that edits a copy of the Settings → Printing profile for this job, or
//  saves the same bytes as a PDF. A job that can't be rendered says so;
//  nothing is a silent no-op.
//

import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// A thing to print: how to render it under a profile, and which options matter for it.
struct PrintJob {
    var title: String
    var kind: PrintDocumentKind
    var suggestedFileName: String
    /// Whether the sections list (case-file parts, notes) applies to this job.
    var hasSections = false
    /// Whether the job is a typeset document the letterhead/sender applies to.
    var render: (_ profile: PrintProfile, _ identity: PrintIdentity) -> PrintOutput?
}

@MainActor
final class PrintService {
    private let settings: AppSettings
    let statusCatalog: StatusCatalog
    let lawRegistry: LawRegistry
    /// Print runners that are showing a panel; each removes itself when done.
    private var runners: [PrintRunner] = []
    /// The last failure, for tests and for the alert.
    private(set) var lastError: String?

    /// Where a request stands beside its legal clock (overdue, chased and waiting, no legal deadline).
    let agenda: DeadlineAgendaService?

    init(settings: AppSettings, statusCatalog: StatusCatalog, lawRegistry: LawRegistry, agenda: DeadlineAgendaService? = nil) {
        self.agenda = agenda
        self.settings = settings
        self.statusCatalog = statusCatalog
        self.lawRegistry = lawRegistry
    }

    /// The profile Settings holds right now.
    var profile: PrintProfile { settings.printProfile }
    var requesterIdentity: PrintIdentity { settings.printRequesterIdentity }

    func identity(for profile: PrintProfile) -> PrintIdentity {
        PrintIdentity.resolved(profile: profile, requester: requesterIdentity)
    }

    /// Renders `job` under `profile` (Settings' own when nil).
    func render(_ job: PrintJob, profile override: PrintProfile? = nil) -> PrintOutput? {
        let profile = (override ?? self.profile).clamped
        return job.render(profile, identity(for: profile))
    }

    // MARK: Print

    /// Shows the print panel (with preview) for `job`, on the key window as a sheet when there is one.
    func present(_ job: PrintJob) {
        guard let first = render(job) else {
            fail("“\(job.title)” could not be prepared for printing.")
            return
        }
        let runner = PrintRunner(job: job, service: self, initial: first)
        runners.append(runner)
        runner.run(on: NSApp.keyWindow) { [weak self, weak runner] in
            guard let self, let runner else { return }
            self.runners.removeAll { $0 === runner }
        }
    }

    // MARK: Save as PDF

    /// Asks where to save, then writes the PDF; false when cancelled or it failed.
    @discardableResult
    func saveAsPDF(_ job: PrintJob, profile override: PrintProfile? = nil) -> Bool {
        guard let output = render(job, profile: override) else {
            fail("“\(job.title)” could not be saved as a PDF.")
            return false
        }
        guard ExportService.save(data: output.data, suggestedName: job.suggestedFileName + ".pdf", contentType: .pdf) != nil else { return false }
        advanceBates(after: output, profile: override ?? profile)
        return true
    }

    /// After a Bates-numbered job, the next one starts where this one ended, when Settings says to.
    func advanceBates(after output: PrintOutput, profile used: PrintProfile) {
        guard used.batesEnabled, used.batesContinues, let next = output.nextBatesStart else { return }
        var stored = settings.printProfile
        stored.batesStart = next
        settings.printProfile = stored
    }

    func fail(_ message: String) {
        lastError = message
        let alert = NSAlert()
        alert.messageText = "Couldn't Print"
        alert.informativeText = message
        alert.runModal()
    }
}

// MARK: - The panel

/// Edited by the print dialog's accessory; one per job.
@MainActor
@Observable
final class PrintJobModel {
    var profile: PrintProfile
    let job: PrintJob
    init(profile: PrintProfile, job: PrintJob) {
        self.profile = profile
        self.job = job
    }
}

/// Draws the job's pages for the print system, re-rendering when the accessory changes the profile.
final class PrintPagesView: NSView {
    private let provider: @MainActor () -> PrintOutput?
    private var representation: NSPDFImageRep?
    private(set) var output: PrintOutput?
    private let paper: @MainActor () -> CGSize

    @MainActor
    init(provider: @escaping @MainActor () -> PrintOutput?, paper: @escaping @MainActor () -> CGSize) {
        self.provider = provider
        self.paper = paper
        super.init(frame: .zero)
        reload()
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    @MainActor
    func reload() {
        output = provider()
        representation = output.flatMap { NSPDFImageRep(data: $0.data) }
        let size = paper()
        frame = NSRect(x: 0, y: 0, width: size.width, height: size.height * CGFloat(max(output?.pageCount ?? 1, 1)))
    }

    override func knowsPageRange(_ range: NSRangePointer) -> Bool {
        range.pointee = NSRange(location: 1, length: max(output?.pageCount ?? 1, 1))
        return true
    }

    override func rectForPage(_ page: Int) -> NSRect {
        let size = MainActor.assumeIsolated { paper() }
        return NSRect(x: 0, y: CGFloat(page - 1) * size.height, width: size.width, height: size.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let representation else { return }
        let size = MainActor.assumeIsolated { paper() }
        let count = representation.pageCount
        for index in 0..<count {
            let slot = NSRect(x: 0, y: CGFloat(index) * size.height, width: size.width, height: size.height)
            guard slot.intersects(dirtyRect) else { continue }
            representation.currentPage = index
            let natural = representation.size
            guard natural.width > 0, natural.height > 0 else { continue }
            let scale = min(slot.width / natural.width, slot.height / natural.height)
            let fitted = NSSize(width: natural.width * scale, height: natural.height * scale)
            let target = NSRect(x: slot.minX + (slot.width - fitted.width) / 2, y: slot.minY, width: fitted.width, height: fitted.height)
            // This view is flipped (page 1 at the top); a PDF page draws bottom-up, so flip it back.
            guard let context = NSGraphicsContext.current?.cgContext else { continue }
            context.saveGState()
            context.translateBy(x: target.minX, y: target.maxY)
            context.scaleBy(x: 1, y: -1)
            representation.draw(in: NSRect(origin: .zero, size: target.size))
            context.restoreGState()
        }
    }
}

/// The print panel's accessory: the job's profile, editable for this print only.
@MainActor
final class PrintOptionsAccessory: NSViewController, NSPrintPanelAccessorizing {
    let model: PrintJobModel
    /// Bumped on every change; the print panel watches it to refresh its preview.
    @objc dynamic var revision = 0
    var onChange: (() -> Void)?

    init(model: PrintJobModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
        title = "Custodian"
    }

    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let host = NSHostingView(rootView: PrintJobOptionsView(model: model) { [weak self] in
            guard let self else { return }
            self.revision += 1
            self.onChange?()
        })
        host.frame = NSRect(x: 0, y: 0, width: 440, height: 330)
        view = host
    }

    nonisolated func keyPathsForValuesAffectingPreview() -> [String] { ["revision"] }

    func localizedSummaryItems() -> [[NSPrintPanel.AccessorySummaryKey: String]] {
        let profile = model.profile
        var items: [[NSPrintPanel.AccessorySummaryKey: String]] = []
        if let banner = profile.bannerText { items.append([.itemName: "Confidentiality", .itemDescription: banner]) }
        if profile.watermarkEnabled { items.append([.itemName: "Watermark", .itemDescription: profile.watermarkText]) }
        if profile.batesEnabled { items.append([.itemName: "Page IDs", .itemDescription: profile.batesPrefix + "…"]) }
        return items
    }
}

/// Runs one print operation and keeps its pieces alive until it ends.
@MainActor
private final class PrintRunner: NSObject {
    let job: PrintJob
    unowned let service: PrintService
    let model: PrintJobModel
    private var pagesView: PrintPagesView!
    private var accessory: PrintOptionsAccessory!
    private var operation: NSPrintOperation!
    private var finished: (() -> Void)?
    private var lastOutput: PrintOutput

    init(job: PrintJob, service: PrintService, initial: PrintOutput) {
        self.job = job
        self.service = service
        self.model = PrintJobModel(profile: service.profile, job: job)
        self.lastOutput = initial
        super.init()
    }

    func run(on window: NSWindow?, finished: @escaping () -> Void) {
        self.finished = finished
        let paper: @MainActor () -> CGSize = { [unowned self] in self.paperSize }
        pagesView = PrintPagesView(provider: { [unowned self] in
            let output = self.service.render(self.job, profile: self.model.profile)
            if let output { self.lastOutput = output }
            return output
        }, paper: paper)

        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo.shared
        info.topMargin = 0; info.bottomMargin = 0; info.leftMargin = 0; info.rightMargin = 0
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        applyPaper(to: info)

        operation = NSPrintOperation(view: pagesView, printInfo: info)
        operation.jobTitle = job.title
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true
        let panel = operation.printPanel
        panel.options.formUnion([.showsPreview, .showsPaperSize, .showsOrientation])

        accessory = PrintOptionsAccessory(model: model)
        accessory.onChange = { [unowned self] in
            self.pagesView.reload()
            if let info = self.operation?.printInfo { self.applyPaper(to: info) }
        }
        panel.addAccessoryController(accessory)

        if let window {
            operation.runModal(for: window, delegate: self, didRun: #selector(printDidRun(_:success:contextInfo:)), contextInfo: nil)
        } else {
            let ok = operation.run()
            complete(success: ok)
        }
    }

    /// The paper the profile names, turned to match the job's first page.
    private var paperSize: CGSize {
        let size = lastOutput.pageSize
        let paper = model.profile.clamped.paper.size
        return size.width > size.height ? CGSize(width: paper.height, height: paper.width) : paper
    }

    private func applyPaper(to info: NSPrintInfo) {
        let size = paperSize
        info.paperSize = size
        info.orientation = size.width > size.height ? .landscape : .portrait
    }

    @objc func printDidRun(_ operation: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?) {
        complete(success: success)
    }

    private func complete(success: Bool) {
        if success { service.advanceBates(after: lastOutput, profile: model.profile) }
        let done = finished
        finished = nil
        done?()
    }
}
