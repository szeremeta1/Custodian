//
//  AppEnvironment.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Composition root. Every service is constructed here, once, and injected
//  into the view tree via `.environment(_:)` — views never reach for
//  singletons. Swap `live()` for `preview()` to run the entire app against
//  an in-memory store.
//

import Foundation
import SwiftData
import SwiftUI

@MainActor
@Observable
final class AppEnvironment {
    let settings: AppSettings
    let modelContainer: ModelContainer
    let lawRegistry: LawRegistry
    let deadlineEngine: DeadlineEngine
    let statusCatalog: StatusCatalog
    /// Every overdue / due-soon figure in the app comes from here.
    let agenda: DeadlineAgendaService
    /// What the Dock badge and the menu bar item show: a copy of the
    /// agenda, refreshed after every change.
    let glance: DeadlineGlanceService
    /// Filters request lists and keeps the smart lists.
    let requestFilters: RequestFilterService
    let reporting: ReportingService
    let attachmentStore: AttachmentStore
    /// The one way anything reaches paper or a PDF file (see `PrintService`).
    let printing: PrintService
    let ocr: OCRCoordinator
    /// Flags PDFs whose redactions left the text in the file.
    let redactions: RedactionCheckService
    /// Turns Acrobat PDF portfolios into PDFs every app can show.
    let portfolios: PortfolioUnpacker
    let notifications: NotificationService
    let email: EmailService
    let appLock: AppLockService
    let integrity: IntegrityService
    /// Packages a request's files with a fingerprint manifest.
    let evidence: EvidenceService
    /// Assembles the record that goes with an appeal as one PDF.
    let appealPackets: AppealPacketService
    let generator: RequestGeneratorService
    /// Reads a batch (one request sent to many agencies) as a grid.
    let batches: RequestBatchService
    let workflow: RequestWorkflowService
    /// Reads an agency's reply and holds what it proposes until the user
    /// reviews it.
    let intake: ResponseIntakeService
    /// Every import (requests and documents, from any entry point).
    let importEngine: ImportEngine
    let backup: BackupService
    /// Sparkle software updates; inert outside release builds.
    let updates: UpdateService
    /// The federal FOIA agency directory: bundled, or refreshed by the
    /// user from FOIA.gov.
    let federalDirectory: FederalDirectoryStore
    /// AI assistant access: the gate, the Activity log and the port the
    /// `custodian-mcp` helper talks to.
    let assistants: AssistantHub
    /// The tools assistants call (the hub holds it weakly).
    @ObservationIgnored private(set) var assistantToolbox: CustodianAssistantToolbox?

    /// On-device intelligence, or nil on Macs without Apple Intelligence.
    /// UI affordances check this and hide themselves when absent.
    let intelligence: (any RequestIntelligenceProviding)?

    init(
        settings: AppSettings,
        modelContainer: ModelContainer,
        attachmentStore: AttachmentStore,
        updates: UpdateService = .disabled(),
        defaults: UserDefaults = .standard,
        assistantPortName: String? = nil,
        assistantLogURL: URL? = nil,
        federalDirectoryCacheURL: URL? = nil,
        redactionCacheURL: URL? = nil
    ) {
        let lawRegistry = LawRegistry.standard()
        let deadlineEngine = DeadlineEngine(lawRegistry: lawRegistry)
        let statusCatalog = StatusCatalog()
        let ocr = OCRCoordinator(provider: VisionOCRProvider(), store: attachmentStore)
        let notifications = NotificationService()

        self.settings = settings
        self.modelContainer = modelContainer
        self.lawRegistry = lawRegistry
        self.deadlineEngine = deadlineEngine
        self.statusCatalog = statusCatalog
        let agenda = DeadlineAgendaService(deadlineEngine: deadlineEngine, statusCatalog: statusCatalog)
        self.agenda = agenda
        let glance = DeadlineGlanceService(agenda: agenda)
        self.glance = glance
        self.requestFilters = RequestFilterService(
            agenda: agenda, deadlineEngine: deadlineEngine, statusCatalog: statusCatalog, settings: settings
        )
        self.reporting = ReportingService(
            agenda: agenda, deadlineEngine: deadlineEngine, statusCatalog: statusCatalog, lawRegistry: lawRegistry, settings: settings
        )
        self.attachmentStore = attachmentStore
        self.ocr = ocr
        let redactions = RedactionCheckService(cacheURL: redactionCacheURL) { [ocr] in ocr.fileURL(for: $0) }
        self.redactions = redactions
        self.notifications = notifications
        let intelligence = RequestIntelligenceFactory.make()

        self.email = EmailService()
        self.printing = PrintService(settings: settings, statusCatalog: statusCatalog, lawRegistry: lawRegistry, agenda: agenda)
        let appLock = AppLockService(settings: settings)
        self.appLock = appLock
        let generator = RequestGeneratorService(lawRegistry: lawRegistry)
        self.generator = generator
        self.batches = RequestBatchService(
            agenda: agenda, statusCatalog: statusCatalog, lawRegistry: lawRegistry, generator: generator, settings: settings
        )
        self.backup = BackupService()
        let integrity = IntegrityService(attachmentStore: attachmentStore)
        self.integrity = integrity
        self.updates = updates
        self.federalDirectory = FederalDirectoryStore(cacheURL: federalDirectoryCacheURL)
        self.intelligence = intelligence
        let portfolios = PortfolioUnpacker(store: attachmentStore, ocr: ocr)
        self.portfolios = portfolios
        let workflow = RequestWorkflowService(
            deadlineEngine: deadlineEngine,
            statusCatalog: statusCatalog,
            notifications: notifications,
            settings: settings,
            attachmentStore: attachmentStore,
            ocr: ocr,
            portfolios: portfolios,
            glance: glance
        )
        self.workflow = workflow
        let intake = ResponseIntakeService(
            workflow: workflow, deadlineEngine: deadlineEngine, statusCatalog: statusCatalog, attachmentStore: attachmentStore
        )
        self.intake = intake
        self.evidence = EvidenceService(integrity: integrity, statusCatalog: statusCatalog, workflow: workflow)
        self.appealPackets = AppealPacketService(
            integrity: integrity, attachmentStore: attachmentStore, statusCatalog: statusCatalog,
            lawRegistry: lawRegistry, deadlineEngine: deadlineEngine, settings: settings, workflow: workflow
        )
        self.importEngine = ImportEngine(
            deadlineEngine: deadlineEngine,
            statusCatalog: statusCatalog,
            settings: settings,
            attachmentStore: attachmentStore,
            ocr: ocr,
            workflow: workflow
        )
        self.assistants = AssistantHub(
            settings: settings,
            appLock: appLock,
            workflow: workflow,
            context: modelContainer.mainContext,
            log: AssistantActivityLog(fileURL: assistantLogURL),
            portName: assistantPortName
        )

        SeedService.seedIfNeeded(context: modelContainer.mainContext, defaults: defaults)
        statusCatalog.load(from: modelContainer.mainContext)
        // Timeline entries written before sealing existed, or by a save
        // that went around it, are sealed now. Forms from when Forms was
        // its own section go onto their agency in the same save.
        modelContainer.mainContext.saveWithoutUndo {
            AgencyForms.placeUnassignedForms(in: modelContainer.mainContext)
        }
        glance.refresh(context: modelContainer.mainContext)

        let toolbox = CustodianAssistantToolbox(environment: self)
        assistantToolbox = toolbox
        assistants.install(toolbox: toolbox)

        // Scanned letters trip the correspondence wire once OCR lands, and
        // a reply dropped on a request is read for what it would change.
        let workflowService = workflow
        ocr.onTextExtracted = { [weak workflowService, weak intake] attachment in
            workflowService?.scanForCorrespondenceThreats(in: attachment)
            intake?.textExtracted(for: attachment)
        }
        // Every PDF that arrives is checked for redactions that left the
        // text in the file.
        ocr.onEnqueued = { [weak redactions] attachment in
            redactions?.check(attachment)
        }
    }

    /// The production environment.
    static func live() -> AppEnvironment {
        // First launch under aszeremeta.CustodianApp: bring the library and
        // settings over from the old aszeremeta.Custodian container. Before
        // anything reads settings or opens the store.
        let legacyAppIsRunning = LegacyContainerMigration.legacyAppIsRunning()
        LegacyContainerMigration.migrateIfNeeded(
            locations: LegacyContainerMigration.liveLocations(),
            defaults: .standard,
            legacyAppIsRunning: { legacyAppIsRunning }
        )
        // One answer for where the database is, used by every step below.
        let location = LibraryLocation.live()
        // A staged backup restore must swap store files before the
        // ModelContainer opens them.
        _ = BackupService.applyPendingRestoreIfNeeded(
            applicationSupport: location.applicationSupport,
            storeDirectory: location.storeDirectory
        )
        // A library from before the App Group is still in the app
        // container: bring a copy over instead of opening an empty one.
        LibrarySafety.adoptContainerStoreIfNeeded(location: location)
        // Whatever happens next, the database as it was at launch is kept.
        LibrarySafety.takeSafetyCopy(location: location)
        let settings = AppSettings()
        settings.retireICloudSync()
        let environment = AppEnvironment(
            settings: settings,
            modelContainer: PersistenceController.makeContainer(location: location),
            attachmentStore: .makeDefault(),
            updates: UpdateService(availability: .current(isHostingTests: false)),
            assistantPortName: AssistantHub.livePortName(),
            assistantLogURL: AssistantActivityLog.defaultFileURL(),
            federalDirectoryCacheURL: FederalDirectoryStore.defaultCacheURL(),
            redactionCacheURL: RedactionCheckService.defaultCacheURL()
        )
        // Linked files restored from a backup become stored attachments
        // wherever the original can't be reached on this Mac.
        BackupService.relinkRestoredFiles(
            context: environment.modelContainer.mainContext,
            attachmentsBaseURL: environment.attachmentStore.baseURL
        )
        // Files assistants removed wait 90 days so the removal can be
        // undone, then go.
        let store = environment.attachmentStore
        Task.detached(priority: .background) {
            await store.purgeSetAside(olderThan: AttachmentStore.setAsideLifetime)
        }
        // Assistants can connect only once the user has turned access on.
        environment.assistants.refreshListener()
        return environment
    }

    /// True when the process is the host app for a test bundle.
    static var isHostingTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || ProcessInfo.processInfo.environment["XCTestSessionIdentifier"] != nil
    }

    /// Empty in-memory environment for the test host: an unsandboxed test
    /// run would otherwise resolve `default.store` to the shared
    /// `~/Library/Application Support`, where another app's store may live.
    static func testHost() -> AppEnvironment {
        // One reused, emptied suite — not a new preferences file per run.
        let suiteName = "CustodianTestHost"
        let scratch = UserDefaults(suiteName: suiteName) ?? .standard
        scratch.removePersistentDomain(forName: suiteName)
        return AppEnvironment(
            settings: AppSettings(store: scratch),
            modelContainer: PersistenceController.makeInMemoryContainer(),
            attachmentStore: .makeEphemeral(),
            defaults: scratch
        )
    }

    /// In-memory environment with sample data, for previews and UI work.
    static func preview() -> AppEnvironment {
        let scratch = UserDefaults(suiteName: "CustodianPreview-\(UUID().uuidString)") ?? .standard
        let environment = AppEnvironment(
            settings: AppSettings(store: scratch),
            modelContainer: PersistenceController.makeInMemoryContainer(),
            attachmentStore: .makeEphemeral(),
            defaults: scratch
        )
        PreviewSampleData.populate(context: environment.modelContainer.mainContext, defaults: scratch)
        environment.statusCatalog.load(from: environment.modelContainer.mainContext)
        return environment
    }
}
