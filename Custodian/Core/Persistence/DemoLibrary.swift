//
//  DemoLibrary.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  DEBUG builds only. Launching with `-demoData` runs the whole app on an
//  in-memory library of invented agencies, requests, correspondence and
//  documents — nothing real is read and nothing is saved. It exists for
//  screenshots and UI work (see Docs/Screenshots/README.md).
//
//  Every name, address, number and document here is fictional: agencies
//  are "Township of Example" and friends, mail goes to the reserved
//  `.example` domain, and phone numbers use the 555-01xx fiction range.
//
//  Launch arguments (all optional except `-demoData`):
//
//    -demoData                   use the demo library
//    -demoAppearance light|dark  force an appearance
//    -demoScreen <key>           sidebar destination: dashboard,
//                                all-requests, documents, search, reports,
//                                agencies, contacts, generator, templates,
//                                forms, or workspace:<name>
//    -demoRequest <text>         select the first request whose title
//                                contains <text>
//    -demoFilter <filter>        request list filter (open, overdue, …)
//    -demoSearch <text>          run a search in the Search section
//    -demoInspector on|off       show or hide the request inspector
//    -demoWindowSize <w>x<h>     resize and center the main window
//    -demoQuitAfter <seconds>    quit that long after navigating
//    -demoAssistants <mode>      let AI assistants in (read-only,
//                                read-write or confirm-writes), for
//                                trying custodian-mcp against invented data
//    -demoAssistantActivity      fill the Assistant Activity log with a
//                                few calls from an invented assistant
//    -demoWindow <name>          also open assistant-activity or settings
//    -demoSettingsTab <tab>      the Settings tab to show (e.g. assistants)
//    -demoEmpty                  start with an empty library
//    -demoSample                 load the removable sample data
//    -demoSetup <step>           open the Setup Assistant at a step
//                                (welcome, aboutYou, storage, workspaces,
//                                bringIn, deadlines, done)
//    -demoImport <stage>         open File → Import… with invented files:
//                                choose, columns, values, review, imported
//                                (a spreadsheet), documents, filed
//    -demoImported               run one spreadsheet and one document import
//                                first, for Import History and the review tray
//    -demoDocumentsFilter <f>    the Documents "Show" filter (needs-review, …)
//    -demoBackground             keep every window below other apps'
//                                windows, so a screenshot run never covers
//                                what the person at the Mac is doing
//

#if DEBUG

import AppKit
import Foundation
import SwiftData
import UniformTypeIdentifiers

enum DemoLibrary {
    static let launchArgument = "-demoData"

    /// True when the app was launched with `-demoData` (and is not a test host).
    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains(launchArgument) && !AppEnvironment.isHostingTests
    }

    /// The value after a launch argument, e.g. "documents" for `-demoScreen documents`.
    static func argument(_ name: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    // MARK: Environment

    /// An in-memory environment filled with the demo library. Settings live
    /// in one scratch defaults suite, emptied on every launch.
    static func makeEnvironment(now: Date = .now) -> AppEnvironment {
        let suiteName = "CustodianDemo"
        let scratch = UserDefaults(suiteName: suiteName) ?? .standard
        scratch.removePersistentDomain(forName: suiteName)

        let arguments = ProcessInfo.processInfo.arguments
        let settings = AppSettings(store: scratch)
        // No permission prompts and no launch-time sync in a demo.
        settings.notificationsEnabled = false
        settings.registerAutoSync = false
        settings.requesterName = "Jordan Sample"
        settings.requesterAddress = "100 Sample Street\nExample, NJ 07000"
        settings.requesterEmail = "jordan@requester.example"
        settings.requesterPhone = "(201) 555-0100"
        if let appearance = argument("-demoAppearance").flatMap(AppearanceOption.init(rawValue:)) {
            settings.appearance = appearance
        }

        let assistantMode = argument("-demoAssistants").flatMap(AssistantAccessMode.init(rawValue:))
        if let assistantMode {
            settings.assistantAccessEnabled = true
            settings.assistantAccessMode = assistantMode
        }

        let environment = AppEnvironment(
            settings: settings,
            modelContainer: PersistenceController.makeInMemoryContainer(),
            attachmentStore: .makeEphemeral(),
            defaults: scratch,
            assistantPortName: assistantMode == nil ? nil : AssistantHub.livePortName()
        )
        if !arguments.contains("-demoEmpty") {
            DemoLibraryBuilder(environment: environment, now: now).build()
        }
        // The assistant opens only when a shot asks for it.
        settings.setupCompleted = argument("-demoSetup") == nil
        if let name = argument("-demoSetup"),
           let step = SetupStep.allCases.first(where: { "\($0)".caseInsensitiveCompare(name) == .orderedSame }) {
            settings.setupStep = step.rawValue
        }
        environment.assistants.refreshListener()
        return environment
    }

    // MARK: Launch navigation

    /// Applies `-demoScreen`, `-demoRequest` and friends once the window is
    /// up (after RootView restores its own navigation).
    static func applyLaunchNavigation(to appState: AppState, environment: AppEnvironment) {
        if ProcessInfo.processInfo.arguments.contains("-demoBackground") {
            keepWindowsBehindOtherApps()
        }
        Task { @MainActor in
            // Launched from a script while another app is frontmost, the
            // main window may only appear after a reopen event (a second
            // `open`, as Scripts/capture-screenshots.sh sends); wait for it.
            for _ in 0..<60 where mainWindow == nil {
                try? await Task.sleep(for: .milliseconds(250))
            }
            try? await Task.sleep(for: .seconds(1))
            let context = environment.modelContainer.mainContext

            if let size = argument("-demoWindowSize") {
                resizeMainWindow(to: size)
            }
            if let inspector = argument("-demoInspector") {
                appState.isInspectorPresented = inspector != "off"
            }
            if let filter = argument("-demoFilter").flatMap(RequestListFilter.init(rawValue:)) {
                appState.requestListFilter = filter
            }

            let screen = argument("-demoScreen")
            if let screen {
                if screen.hasPrefix("workspace:") {
                    let name = String(screen.dropFirst("workspace:".count))
                    let workspaces = (try? context.fetch(FetchDescriptor<Workspace>())) ?? []
                    if let workspace = workspaces.first(where: { $0.name == name }) {
                        appState.sidebarSelection = .workspace(workspace)
                    }
                } else if let item = NavigationRestoration.sidebarItem(forKey: screen, context: context) {
                    appState.sidebarSelection = item
                }
            }

            if let text = argument("-demoRequest") {
                let requests = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
                if let request = requests.first(where: { $0.title.localizedCaseInsensitiveContains(text) }) {
                    if screen == nil {
                        appState.open(request)
                    } else {
                        appState.selectedRequest = request
                    }
                }
            }

            if let query = argument("-demoSearch") {
                appState.search.query = query
                appState.search.perform(context: context)
            }

            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("-demoSample") {
                environment.importEngine.loadSampleLibrary(context: context)
            }
            if arguments.contains("-demoImported") {
                await runFixtureImports(environment: environment, context: context)
            }
            if let filter = argument("-demoDocumentsFilter").flatMap(DocumentReviewFilter.init(rawValue:)) {
                appState.documentLibrary.reviewFilter = filter
            }
            if argument("-demoSetup") != nil {
                appState.isSetupAssistantPresented = true
            }
            if let stage = argument("-demoImport") {
                let fixtures = DemoImportFixtures(environment: environment)
                switch stage {
                case "choose": appState.startImport()
                case "documents", "filed": appState.startImport(fixtures.documentFiles())
                default: appState.startImport([fixtures.spreadsheet()])
                }
            }

            if arguments.contains("-demoAssistantActivity") {
                await fillAssistantActivity(environment.assistants, context: context)
            }
            switch argument("-demoWindow") {
            case "assistant-activity": performMenuItem(titled: "Assistant Activity")
            case "settings": performMenuItem(titled: "Settings…")
            case "import-history": performMenuItem(titled: "Import History")
            default: break
            }

            if let seconds = argument("-demoQuitAfter").flatMap(Double.init) {
                try? await Task.sleep(for: .seconds(seconds))
                NSApp.terminate(nil)
                // A sheet can hold termination back; the library is in memory.
                try? await Task.sleep(for: .seconds(2))
                exit(0)
            }
        }
    }

    /// A few calls from an invented assistant, through the real gate, so
    /// the Activity window has something to show: reads, two changes, one
    /// of them undone, and a refusal.
    private static func fillAssistantActivity(_ hub: AssistantHub, context: ModelContext) async {
        let client = AssistantClientInfo(name: "Claude", version: "demo")
        let requests = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        guard let target = requests.first(where: { $0.title.localizedCaseInsensitiveContains("Overtime payroll") }) else { return }
        let id = JSONValue.string(target.uid.uuidString)
        _ = await hub.callTool(name: "get_dashboard", arguments: [:], client: client)
        _ = await hub.callTool(name: "search_requests", arguments: ["overdue": true], client: client)
        _ = await hub.callTool(name: "get_request", arguments: ["request": id], client: client)
        _ = await hub.callTool(name: "add_note", arguments: ["request": id, "text": "Clerk says the payroll export is with the auditor."], client: client)
        _ = await hub.callTool(name: "set_follow_up", arguments: ["request": id, "date": .string(AssistantDates.dayString(.now.addingTimeInterval(3 * 86_400)))], client: client)
        _ = await hub.callTool(name: "add_fee", arguments: ["request": id, "amount": "12.5", "kind": "charged", "note": "Copying fee"], client: client)
        // The fee, undone from the Activity window.
        if let fee = hub.log.entries.first(where: { $0.tool == "add_fee" }) {
            try? await hub.undo(fee.id)
        }
        _ = await hub.callTool(name: "get_request", arguments: ["request": "R-999"], client: client)
    }

    /// One spreadsheet import and one document import, through the engine,
    /// so Import History and the Needs Review filter have something to show.
    private static func runFixtureImports(environment: AppEnvironment, context: ModelContext) async {
        let engine = environment.importEngine
        let fixtures = DemoImportFixtures(environment: environment)
        let url = fixtures.spreadsheet()
        if let preview = try? ImportService.preview(fileURL: url) {
            let options = engine.automaticOptions(for: preview, context: context)
            let plan = engine.planRequests(preview: preview, options: options, context: context)
            _ = engine.applyRequests(plan: plan, preview: preview, options: options, workspace: nil,
                                     sourceSummary: url.lastPathComponent, context: context)
        }
        _ = await engine.importDocumentsAutomatically(
            fixtures.documentFiles(), options: DocumentImportOptions(readScans: false, storageMode: .copied), context: context
        )
    }

    /// Moves the Import sheet on to the stage `-demoImport` names, the way
    /// its buttons would. Called by the sheet once it has started.
    static func advanceImport(_ model: ImportFlowModel, context: ModelContext) async {
        guard isRequested, let stage = argument("-demoImport") else { return }
        switch stage {
        case "values":
            model.refreshSuggestions(context: context)
            model.step = .requestValues
        case "review", "imported":
            model.refreshSuggestions(context: context)
            model.replan(context: context)
            model.step = .requestReview
            if stage == "imported" { model.importRequests(context: context) }
        case "filed":
            for _ in 0..<80 where model.step != .documentsReview {
                try? await Task.sleep(for: .milliseconds(250))
            }
            model.fileDocuments(context: context)
        default:
            break
        }
    }

    private static func performMenuItem(titled title: String) {
        func find(_ menu: NSMenu?) -> NSMenuItem? {
            for item in menu?.items ?? [] {
                if item.title == title { return item }
                if let found = find(item.submenu) { return found }
            }
            return nil
        }
        guard let item = find(NSApp.mainMenu), let menu = item.menu else { return }
        menu.performActionForItem(at: menu.index(of: item))
    }

    /// Puts every window, sheets and new windows included, one level below
    /// ordinary windows: never in front of another app's, and still
    /// captured whole by `screencapture -l`.
    private static func keepWindowsBehindOtherApps() {
        lowerWindows()
        Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { _ in
            MainActor.assumeIsolated { lowerWindows() }
        }
    }

    private static func lowerWindows() {
        let below = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue - 1)
        // NSApplication.shared, not NSApp: this first runs before NSApp is set.
        for window in NSApplication.shared.windows where window.level != below { window.level = below }
    }

    private static var mainWindow: NSWindow? {
        NSApp.windows.first { $0.isVisible && $0.canBecomeMain }
    }

    private static func resizeMainWindow(to text: String) {
        let parts = text.lowercased().split(separator: "x").compactMap { Double($0) }
        guard parts.count == 2, let window = mainWindow else { return }
        let size = NSSize(width: parts[0], height: parts[1])
        let visible = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let origin = NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
        window.setFrame(NSRect(origin: origin, size: size), display: true)
    }
}

// MARK: - Builder

/// Builds the demo library through the real services, so statuses,
/// deadlines and timelines come out exactly as the app would write them;
/// events the services stamp "now" are moved back to their story dates.
private final class DemoLibraryBuilder {
    let environment: AppEnvironment
    let context: ModelContext
    let now: Date
    let calendar = Calendar.current

    private var workflow: RequestWorkflowService { environment.workflow }

    init(environment: AppEnvironment, now: Date) {
        self.environment = environment
        self.context = environment.modelContainer.mainContext
        self.now = now
    }

    // MARK: Story

    func build() {
        let budget = workspace("Township Budget Review", summary: "The 2026–2027 budget cycle: worksheets, payroll, settlements.",
                               icon: "building.columns", color: "#2F6FED", order: 1)
        let park = workspace("Riverside Park Renovation", summary: "Bids, contracts and inspections for the park rebuild.",
                             icon: "tree", color: "#30D158", order: 2)
        let grants = workspace("Federal Grant Files", summary: "Federal funding behind the park project.",
                               icon: "flag", color: "#FF9F0A", order: 3, lawID: FederalFOIA.lawID)

        let township = agency("Township of Example", municipality: "Example", county: "Sample",
                              custodian: "Robin Clerkson, RMC", email: "clerk@township.example",
                              phone: "(201) 555-0142", fax: "(201) 555-0143", website: "township.example",
                              address: "1 Municipal Plaza\nExample, NJ 07000")
        let borough = agency("Borough of Sampleton", municipality: "Sampleton", county: "Sample",
                             custodian: "Dana Recordes", email: "opra@sampleton.example",
                             phone: "(201) 555-0157", website: "sampleton.example",
                             address: "250 Main Street\nSampleton, NJ 07001")
        let authority = agency("Sampleton Municipal Utilities Authority", municipality: "Sampleton", county: "Sample",
                               custodian: "Records Office", email: "records@smua.example", phone: "(201) 555-0164")
        let sheriff = agency("Sample County Sheriff's Office", municipality: "Example", county: "Sample",
                             custodian: "Records Unit", email: "records@sheriff.sample.example", phone: "(201) 555-0171")
        let federal = agency("Federal Example Agency", municipality: "", county: "",
                             custodian: "FOIA Public Liaison", email: "foia@fea.example",
                             phone: "(202) 555-0119", website: "fea.example/foia", lawID: FederalFOIA.lawID)
        federal.parentOrganization = "Department of Examples"
        federal.preferredSubmissionMethod = .portal
        federal.portalURL = "https://fea.example/foia/request"
        let departmentOffice = agency("Department of Examples, Office of Grants", municipality: "", county: "",
                                      custodian: "FOIA Officer", email: "foia@doe.example",
                                      phone: "(202) 555-0126", lawID: FederalFOIA.lawID)
        departmentOffice.parentOrganization = "Department of Examples"

        contact("Robin Clerkson", role: "Municipal Clerk / Records Custodian", organization: "Township of Example",
                email: "clerk@township.example", phone: "(201) 555-0142", agency: township)
        contact("Dana Recordes", role: "Deputy Clerk", organization: "Borough of Sampleton",
                email: "opra@sampleton.example", phone: "(201) 555-0157", agency: borough)
        contact("Avery Counsel", role: "Requester's attorney", organization: "Counsel & Associates (fictional)",
                email: "avery@counsel.example", phone: "(201) 555-0188", agency: nil)
        contact("Morgan Liaison", role: "FOIA Public Liaison", organization: "Federal Example Agency",
                email: "liaison@fea.example", phone: "(202) 555-0119", agency: federal)

        let priority = tag("Priority", color: "#FF9F0A")
        let money = tag("Budget", color: "#2F6FED")
        let followUp = tag("Follow Up", color: "#FF453A")

        // — Township Budget Review —

        let worksheets = request("2027 preliminary budget worksheets", in: budget, agency: township, created: day(-4),
            text: "Department-level budget worksheets prepared for the 2027 preliminary budget, including the line-item requests submitted by each department head, from September 1, 2026 to the date of this request.")
        submit(worksheets, on: day(-3), via: .email)
        status(worksheets, .acknowledged, on: day(-2), note: "Custodian confirmed receipt; tracking no. OPRA-2026-0412.")
        worksheets.confirmationNumber = "OPRA-2026-0412"
        email(worksheets, subject: "RE: OPRA request — 2027 preliminary budget worksheets", from: "clerk@township.example",
              to: "jordan@requester.example", at: day(-2, hour: 14), direction: .incoming,
              preview: "Good afternoon, your request has been received and assigned tracking number OPRA-2026-0412. A response will be provided within seven business days.")
        worksheets.addTag(money)

        let payroll = request("Overtime payroll summaries, 2025–2026", in: budget, agency: township, created: day(-15),
            text: "Monthly overtime payroll summary reports for the Department of Public Works, showing hours and amounts paid per pay period, January 2025 through October 2026.")
        submit(payroll, on: day(-14), via: .portal, confirmation: "W-88314")
        note(payroll, "No acknowledgment after a week. Call the clerk's office if nothing arrives by Monday.", on: day(-5))
        payroll.addTag(priority)
        payroll.addTag(followUp)

        let adopted = request("Adopted 2026 municipal budget", in: budget, agency: township, created: day(-62),
            text: "The adopted 2026 municipal budget, including the user-friendly budget summary and the budget message.")
        submit(adopted, on: day(-61), via: .email)
        respond(adopted, .complete, summary: "Adopted budget and user-friendly summary received by email.", on: day(-55))
        fee(adopted, 4.50, .paid, note: "Copy fees, 18 pages", on: day(-55))
        document(adopted, "2026 Adopted Budget Summary.pdf", added: day(-55), pdf: budgetSummaryPDF())
        document(adopted, "Budget transmittal letter.pdf", added: day(-55), pdf: letterPDF(
            from: "TOWNSHIP OF EXAMPLE", office: "Office of the Municipal Clerk", date: day(-55),
            reference: "OPRA Request No. 2026-0301",
            paragraphs: [
                "Dear Requester:",
                "In response to your request under the Open Public Records Act, N.J.S.A. 47:1A-1 et seq., enclosed please find the adopted 2026 municipal budget and the user-friendly budget summary.",
                "The copy fee of $4.50 has been received. This request is now closed.",
                "Sincerely,\nRobin Clerkson, RMC\nMunicipal Clerk and Records Custodian",
            ]))
        adopted.addTag(money)

        let settlements = request("Tax appeal settlement agreements", in: budget, agency: township, created: day(-75),
            text: "All settlement agreements resolving property tax appeals in the Tax Court between January 1, 2025 and June 30, 2026.")
        submit(settlements, on: day(-74), via: .email)
        respond(settlements, .denied, summary: "Denied as attorney-client privileged and deliberative.", on: day(-65))
        exemption(settlements, "opra-attorney-client", on: day(-65), detail: "Agreements described as drafts prepared by counsel.")
        exemption(settlements, "opra-acd", on: day(-65))
        let grc = appeal(settlements, venueID: "nj-grc", deniedOn: day(-65), startedOn: day(-60))
        workflow.markAppealFiled(grc, on: day(-58), docketNumber: "GRC 2026-0417", context: context)
        document(settlements, "Denial of access.pdf", added: day(-65), pdf: letterPDF(
            from: "TOWNSHIP OF EXAMPLE", office: "Office of the Municipal Clerk", date: day(-65),
            reference: "OPRA Request No. 2026-0288",
            paragraphs: [
                "Dear Requester:",
                "Your request for tax appeal settlement agreements is denied. The responsive records are protected by the attorney-client privilege and constitute advisory, consultative, or deliberative material. N.J.S.A. 47:1A-1.1.",
                "You may challenge this denial before the Government Records Council or in the Superior Court of New Jersey.",
                "Sincerely,\nRobin Clerkson, RMC",
            ]))

        let shared = request("Shared-services agreements with Sampleton", in: budget, agency: township, created: day(-1),
            text: "All shared-services agreements between the Township of Example and the Borough of Sampleton in effect at any time during 2026.")
        _ = shared

        // — Riverside Park Renovation —

        let bids = request("Bid tabulations and contract award", in: park, agency: borough, created: day(-19),
            text: "The bid tabulation sheet, the engineer's recommendation of award, and the executed contract for the Riverside Park renovation (Bid No. 2026-07).")
        submit(bids, on: day(-18), via: .email)
        extend(bids, tierID: "nj-redaction", noticeOn: day(-14), note: "Custodian invoked the 14-day Daniel's Law review for bidder contact details.")
        bids.addTag(priority)

        let inspections = request("Engineering inspection reports", in: park, agency: authority, created: day(-33),
            text: "Weekly field inspection reports prepared by the Authority's engineer for the Riverside Park pump station between August 1 and October 31, 2026.")
        submit(inspections, on: day(-32), via: .email)
        respond(inspections, .partial, summary: "August and September reports released; October reports still being compiled.", on: day(-24))
        document(inspections, "Inspection Report — Pump Station 2.pdf", added: day(-24), pdf: inspectionPDF())
        document(inspections, "Riverside Park site plan.png", added: day(-24), png: sitePlanPNG(), text: "Riverside Park site plan pump station playground")

        let invoices = request("Change orders and contractor invoices", in: park, agency: borough, created: day(-48),
            text: "All approved change orders and contractor invoices for the Riverside Park renovation from contract award to the date of this request.")
        submit(invoices, on: day(-47), via: .email)
        fee(invoices, 27.80, .estimated, note: "Estimate for 139 pages", on: day(-42))
        respond(invoices, .complete, summary: "Change orders 1–4 and invoices through September received.", on: day(-38))
        fee(invoices, 27.80, .paid, note: "Paid by check no. 1042", on: day(-38))
        document(invoices, "Invoice 2026-0381.pdf", added: day(-38), pdf: invoicePDF())
        document(invoices, "Change Order 3.pdf", added: day(-38), pdf: letterPDF(
            from: "BOROUGH OF SAMPLETON", office: "Department of Engineering", date: day(-52),
            reference: "Change Order No. 3 — Bid No. 2026-07",
            paragraphs: [
                "Description of change: replace the existing drainage swale along the north path with a 12-inch perforated pipe and stone trench.",
                "Reason: unsuitable soils encountered during excavation (see field report of the prior week).",
                "Contract amount before this change: $1,284,600.00\nAmount of this change: $18,240.00\nRevised contract amount: $1,302,840.00",
                "Approved by Resolution 2026-114.",
            ]))

        let consultant = request("Park design consultant correspondence", in: park, agency: borough, created: day(-40),
            text: "Email correspondence between the Borough Administrator and the park design consultant regarding the playground layout, from May 1 to June 30, 2026.")
        submit(consultant, on: day(-39), via: .email)
        respond(consultant, .denied, summary: "Denied as deliberative, pre-decisional material.", on: day(-12))
        exemption(consultant, "opra-acd", on: day(-12), detail: "Every message withheld in full; no privilege log.")
        _ = appeal(consultant, venueID: "nj-superior-court", deniedOn: day(-12), startedOn: day(-6),
                   notes: "Ask counsel whether to file an order to show cause.")

        // — Federal Grant Files —

        let application = request("Grant application file EX-2026-0193", in: grants, agency: federal, created: day(-41),
            text: "The complete grant application file for award EX-2026-0193 (Riverside Park), including the application, reviewer score sheets, and award correspondence.")
        application.feeCategoryRaw = FOIAFeeCategory.newsMedia.rawValue
        submit(application, on: day(-40), via: .portal, confirmation: "FEA-2027-000184")
        status(application, .acknowledged, on: day(-38), note: "Assigned to the complex processing track.")
        email(application, subject: "FOIA Request FEA-2027-000184 — Acknowledgment", from: "foia@fea.example",
              to: "jordan@requester.example", at: day(-38, hour: 9), direction: .incoming,
              preview: "This acknowledges receipt of your Freedom of Information Act request. Your request has been placed in the complex track.")

        let memoranda = request("Site inspection memoranda", in: grants, agency: departmentOffice, created: day(-120),
            text: "Memoranda documenting federal site inspections of the Riverside Park project between January 1 and March 31, 2026.")
        memoranda.feeCategoryRaw = FOIAFeeCategory.other.rawValue
        submit(memoranda, on: day(-119), via: .email)
        respond(memoranda, .denied, summary: "Withheld in full under (b)(5) and (b)(6).", on: day(-92))
        exemption(memoranda, "foia-b5", on: day(-92))
        exemption(memoranda, "foia-b6", on: day(-92))
        let adminAppeal = appeal(memoranda, venueID: "foia-agency-appeal", deniedOn: day(-92), startedOn: day(-90))
        workflow.markAppealFiled(adminAppeal, on: day(-88), docketNumber: "A-2026-00311", context: context)
        workflow.recordAppealDecision(adminAppeal, outcome: .accessGranted, on: day(-30),
                                      summary: "Remanded for release with personal information redacted.",
                                      newRequestStatusKey: BuiltInStatus.completed.rawValue, context: context)
        document(memoranda, "Inspection memoranda (released).pdf", added: day(-21), pdf: letterPDF(
            from: "DEPARTMENT OF EXAMPLES", office: "Office of Grants — Field Operations", date: day(-140),
            reference: "Site Inspection Memorandum — Award EX-2026-0193",
            paragraphs: [
                "Purpose: routine monitoring visit to confirm that work completed to date matches the approved scope.",
                "Findings: construction is approximately 40 percent complete. Drainage work along the north path differs from the approved plans; the grantee reports a pending change order.",
                "Recommendation: no corrective action at this time. Request updated drawings with the next quarterly report.",
                "Inspector: [redacted under (b)(6)]",
            ]))

        let review = request("Environmental review correspondence", in: grants, agency: federal, created: day(-27),
            text: "Correspondence with the state historic preservation office concerning the environmental review for award EX-2026-0193.")
        review.feeCategoryRaw = FOIAFeeCategory.newsMedia.rawValue
        submit(review, on: day(-26), via: .portal, confirmation: "FEA-2027-000231")
        status(review, .referred, on: day(-19), note: "Referred to the Department of Examples for direct response.")

        // — Outside any workspace —

        let staffing = request("Sheriff's office staffing report 2025", in: nil, agency: sheriff, created: day(-50),
            text: "The 2025 annual staffing report showing authorized and filled positions by rank.")
        submit(staffing, on: day(-49), via: .email)
        respond(staffing, .noRecords, summary: "No annual staffing report is prepared; none exists.", on: day(-44))

        let vehicles = request("Vehicle fleet maintenance logs", in: nil, agency: sheriff, created: day(-9),
            text: "Maintenance logs for marked patrol vehicles, July 1 through September 30, 2026.")
        submit(vehicles, on: day(-8), via: .fax)

        // — Archived: long overdue, given up on —

        let kennel = request("Kennel inspection reports 2024", in: nil, agency: sheriff, created: day(-430),
            text: "Inspection reports for licensed kennels in Example, calendar year 2024.")
        submit(kennel, on: day(-429), via: .email)
        workflow.archive([kennel], on: day(-6), context: context)

        try? context.save()
        syncRegister()
        environment.statusCatalog.load(from: context)
        try? context.save()
    }

    // MARK: Records register

    /// A fictional REGISTER.csv, written to a temporary file and synced
    /// through the same path as Settings → Register.
    private func syncRegister() {
        let csv = registerCSV()
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "CustodianDemoRegister", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "REGISTER.csv")
        try? csv.write(to: url, atomically: true, encoding: .utf8)

        if let bookmark = try? AppEnvironment.securityScopedBookmark(for: url) {
            environment.settings.registerFileBookmark = bookmark
            _ = try? environment.syncRecordsRegister(now: now)
        }
        if environment.settings.lastRegisterSyncDate == nil,
           let entries = try? RecordsRegister.parse(csv: csv) {
            _ = RegisterSyncService(deadlineEngine: environment.deadlineEngine, statusCatalog: environment.statusCatalog)
                .sync(entries, context: context, now: now)
        }
    }

    private func registerCSV() -> String {
        let header = "id,date,channel,agency,recipient_or_portal,subject,records_sought,identifiers,receipt_no,status,reply_date,file_or_ea_id,type,topic,kind,links,agency_key,notes"
        func d(_ offset: Int) -> String { isoDay(day(offset)) }
        let statedDue = spelledDay(day(8))
        let rows: [[String]] = [
            ["R-201", d(-46), "email", "Borough of Sampleton", "opra@sampleton.example",
             "OPRA request: dredging permits and soil test results", "Permits and laboratory soil results for the harbor dredging project",
             "Permit DR-2026-07", "OPRA-2026-0388", "Answered: records sent", d(-38),
             "Investigations/Harbor Dredging/R-201/", "statutory", "Harbor Dredging", "original", "", "sampleton", ""],
            ["R-202", d(-24), "portal", "U.S. Bureau of Example Waterways", "portal.example/foia",
             "FOIA request: permit review file for DR-2026-07", "The bureau's complete permit review file",
             "Permit DR-2026-07", "EX-FOIA-2026-01142", "Open: acknowledged, due \(statedDue)", d(-22),
             "Investigations/Harbor Dredging/R-202/", "statutory", "Harbor Dredging", "original", "R-201", "bew", ""],
            ["R-203", d(-17), "email", "Sample County Health Department", "health@county.example",
             "OPRA request: water sampling results at Harbor Point", "Bacteria sampling results for Harbor Point beach, June–September 2026",
             "", "none", "No reply yet", "",
             "Investigations/Harbor Dredging/R-203/", "statutory", "Harbor Dredging", "original", "", "sample-health", ""],
            ["R-204", d(-27), "email", "Example County Historical Archive", "archive@history.example",
             "Archive enquiry: 1950s harbor survey maps", "Copies or scans of harbor survey maps, 1950–1959",
             "", "", "Holding reply received", d(-25),
             "Investigations/Harbor Dredging/R-204/", "archive-enquiry", "Harbor Dredging", "original", "", "archive", ""],
            ["R-205", d(-13), "email", "Borough of Sampleton", "opra@sampleton.example",
             "OPRA request: soil test chain-of-custody forms", "Chain-of-custody forms for the samples behind R-201",
             "Permit DR-2026-07", "pending", "Open: no acknowledgement", "",
             "Investigations/Harbor Dredging/R-205/", "statutory", "Harbor Dredging", "follow-up", "R-201", "sampleton", "Builds on R-201."],
            ["R-206", d(-70), "email", "Township of Example", "clerk@township.example",
             "OPRA request: harbor commission minutes 2025", "Minutes of the harbor commission, all 2025 meetings",
             "", "OPRA-2026-0219", "Denied: ongoing investigation", d(-61),
             "Investigations/Harbor Dredging/R-206/", "statutory", "Harbor Dredging", "original", "", "township", ""],
        ]
        return ([header] + rows.map { $0.map(csvField).joined(separator: ",") }).joined(separator: "\n") + "\n"
    }

    private func csvField(_ value: String) -> String {
        guard value.contains(",") || value.contains("\"") || value.contains("\n") else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // MARK: Model helpers

    private func day(_ offset: Int, hour: Int = 10) -> Date {
        let start = calendar.startOfDay(for: now)
        let date = calendar.date(byAdding: .day, value: offset, to: start) ?? start
        return calendar.date(byAdding: .hour, value: hour, to: date) ?? date
    }

    private func isoDay(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private func spelledDay(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.dateFormat = "d MMM yyyy"
        return formatter.string(from: date)
    }

    private func workspace(_ name: String, summary: String, icon: String, color: String, order: Int,
                           lawID: String = NewJerseyOPRA.lawID) -> Workspace {
        let workspace = Workspace(name: name, summary: summary, iconSystemName: icon, colorHex: color, sortOrder: order)
        workspace.defaultLawID = lawID
        context.insert(workspace)
        return workspace
    }

    private func agency(_ name: String, municipality: String, county: String, custodian: String,
                        email: String, phone: String, fax: String = "", website: String = "",
                        address: String = "", lawID: String = "") -> Agency {
        let agency = Agency(name: name, municipality: municipality, county: county, custodianName: custodian)
        agency.email = email
        agency.phone = phone
        agency.fax = fax
        agency.website = website
        agency.mailingAddress = address
        agency.defaultLawID = lawID
        context.insert(agency)
        return agency
    }

    private func contact(_ name: String, role: String, organization: String, email: String, phone: String, agency: Agency?) {
        let contact = Contact(name: name, role: role, organization: organization, email: email, phone: phone)
        contact.agency = agency
        context.insert(contact)
    }

    private func tag(_ name: String, color: String) -> Tag {
        let tag = Tag(name: name, colorHex: color)
        context.insert(tag)
        return tag
    }

    private func request(_ title: String, in workspace: Workspace?, agency: Agency, created: Date, text: String) -> RecordsRequest {
        let request = workflow.createRequest(title: title, in: workspace, agency: agency, context: context)
        request.requestText = text
        request.createdAt = created
        backdateLatestEvent(of: request, to: created)
        return request
    }

    private func submit(_ request: RecordsRequest, on date: Date, via method: SubmissionMethod, confirmation: String = "") {
        workflow.markSubmitted(request, on: date, method: method, confirmationNumber: confirmation, context: context)
    }

    private func status(_ request: RecordsRequest, _ status: BuiltInStatus, on date: Date, note: String = "") {
        workflow.changeStatus(request, to: status.rawValue, note: note, on: date, context: context)
    }

    private func respond(_ request: RecordsRequest, _ outcome: ResponseOutcome, summary: String, on date: Date) {
        workflow.recordResponse(request, outcome: outcome, summary: summary, on: date, context: context)
    }

    private func fee(_ request: RecordsRequest, _ amount: Decimal, _ kind: FeeKind, note: String, on date: Date) {
        let fee = workflow.addFee(amount: amount, kind: kind, note: note, to: request, context: context)
        fee.incurredAt = date
        backdateLatestEvent(of: request, to: date)
    }

    private func note(_ request: RecordsRequest, _ text: String, on date: Date) {
        let note = workflow.addNote(text, to: request, context: context)
        note.createdAt = date
        note.updatedAt = date
        backdateLatestEvent(of: request, to: date)
    }

    private func extend(_ request: RecordsRequest, tierID: String, noticeOn: Date, note: String) {
        guard let submitted = request.submittedAt,
              let law = environment.lawRegistry.law(id: request.lawID),
              let tier = law.extensionTiers.first(where: { $0.id == tierID }),
              let until = environment.deadlineEngine.extensionDueDate(forSubmissionOn: submitted, tier: tier, lawID: request.lawID, noticeOn: noticeOn)
        else { return }
        workflow.grantExtension(request, until: until, tier: tier, noticeOn: noticeOn, note: note, context: context)
        backdateLatestEvent(of: request, to: noticeOn)
    }

    private func exemption(_ request: RecordsRequest, _ code: String, on date: Date, detail: String = "") {
        let catalog = environment.lawRegistry.law(id: request.lawID)?.exemptionCatalog ?? []
        let name = catalog.first(where: { $0.id == code })?.name ?? code
        workflow.recordExemption(code: code, name: name, on: request, detail: detail, claimedOn: date, context: context)
    }

    private func appeal(_ request: RecordsRequest, venueID: String, deniedOn: Date, startedOn: Date, notes: String = "") -> Appeal {
        let venue = environment.lawRegistry.law(id: request.lawID)?.appealOptions.first(where: { $0.id == venueID })
            ?? AppealVenue(id: venueID, name: venueID, summary: "")
        let appeal = workflow.startAppeal(for: request, venue: venue, deniedOn: deniedOn, notes: notes, context: context)
        backdateLatestEvent(of: request, to: startedOn)
        return appeal
    }

    private func email(_ request: RecordsRequest, subject: String, from sender: String, to recipients: String,
                       at date: Date, direction: EmailDirection, preview: String) {
        let message = EmailMessage(subject: subject, sender: sender, recipients: recipients)
        message.sentAt = date
        message.addedAt = date
        message.direction = direction
        message.bodyPreview = preview
        message.request = request
        context.insert(message)
    }

    /// Writes a generated file straight into the (ephemeral) attachment
    /// store and files it on the request, already indexed.
    private func document(_ request: RecordsRequest, _ fileName: String, added: Date,
                          pdf: (data: Data, text: String)? = nil, png: Data? = nil, text: String = "") {
        guard let data = pdf?.data ?? png else { return }
        let folder = UUID().uuidString
        let directory = environment.attachmentStore.baseURL.appending(path: folder, directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: directory.appending(path: fileName), options: .atomic)
        } catch {
            return
        }
        let attachment = Attachment(fileName: fileName)
        attachment.relativePath = "\(folder)/\(fileName)"
        attachment.storageMode = .copied
        attachment.contentTypeIdentifier = (pdf != nil ? UTType.pdf : UTType.png).identifier
        attachment.byteCount = Int64(data.count)
        attachment.addedAt = added
        attachment.ocrText = pdf?.text ?? text
        attachment.ocrState = .completed
        attachment.request = request
        context.insert(attachment)
    }

    /// The services stamp most events "now"; move the newest back to the
    /// date it belongs to in the story.
    private func backdateLatestEvent(of request: RecordsRequest, to date: Date) {
        guard let latest = request.eventList.max(by: { $0.occurredAt < $1.occurredAt }),
              latest.occurredAt >= now else { return }
        latest.occurredAt = date
    }

    // MARK: Generated documents

    fileprivate func letterPDF(from organization: String, office: String, date: Date, reference: String,
                           paragraphs: [String]) -> (data: Data, text: String) {
        let dateText = date.formatted(date: .long, time: .omitted)
        let blocks: [PDFBlock] = [
            .heading(organization), .subheading(office), .rule, .body(dateText), .bold("Re: \(reference)"),
        ] + paragraphs.map(PDFBlock.body)
        return renderPDF(blocks)
    }

    private func budgetSummaryPDF() -> (data: Data, text: String) {
        renderPDF([
            .heading("TOWNSHIP OF EXAMPLE"),
            .subheading("2026 Adopted Budget — User-Friendly Summary"),
            .rule,
            .body("The 2026 budget holds the municipal tax rate flat while funding the Riverside Park renovation from the capital improvement fund."),
            .table([
                ["Appropriation", "2025", "2026"],
                ["General government", "$2,418,000", "$2,466,300"],
                ["Public safety", "$6,905,500", "$7,112,700"],
                ["Public works", "$3,744,200", "$3,821,900"],
                ["Parks and recreation", "$918,400", "$1,006,000"],
                ["Debt service", "$1,612,000", "$1,598,500"],
                ["Total", "$15,598,100", "$16,005,400"],
            ]),
            .body("Municipal tax rate per $100 of assessed value: 0.742 (unchanged)."),
            .body("Adopted by the Township Committee by Resolution 2026-061."),
        ])
    }

    private func inspectionPDF() -> (data: Data, text: String) {
        renderPDF([
            .heading("SAMPLETON MUNICIPAL UTILITIES AUTHORITY"),
            .subheading("Field Inspection Report — Riverside Park Pump Station 2"),
            .rule,
            .table([
                ["Item", "Status", "Notes"],
                ["Wet well excavation", "Complete", "Dewatering ended"],
                ["Concrete pour, base slab", "Complete", "Cylinders taken"],
                ["Force main, 300 ft", "In progress", "180 ft laid"],
                ["Electrical conduit", "Not started", "Awaiting submittal"],
            ]),
            .body("Weather: clear, 61°F. Contractor crew of six on site from 7:00 a.m. to 3:30 p.m."),
            .body("Observations: trench walls along the north path show soft clay at four feet. Contractor advised to shore the excavation before continuing."),
            .body("Inspector: K. Fieldman, P.E. (fictional)"),
        ])
    }

    private func invoicePDF() -> (data: Data, text: String) {
        renderPDF([
            .heading("EXAMPLE CONSTRUCTION CO."),
            .subheading("Invoice 2026-0381 — Riverside Park Renovation, Bid No. 2026-07"),
            .rule,
            .body("Bill to: Borough of Sampleton, 250 Main Street, Sampleton, NJ 07001"),
            .table([
                ["Description", "Qty", "Amount"],
                ["Site preparation and clearing", "1 LS", "$84,500.00"],
                ["Drainage pipe, 12-inch perforated", "420 LF", "$18,240.00"],
                ["Playground surfacing", "6,800 SF", "$61,200.00"],
                ["Retainage (2%)", "", "−$3,278.80"],
                ["Amount due", "", "$160,661.20"],
            ]),
            .body("Payment terms: net 30 days from approval by the Borough Engineer."),
        ])
    }

    private enum PDFBlock {
        case heading(String)
        case subheading(String)
        case bold(String)
        case body(String)
        case rule
        case table([[String]])
    }

    /// One US Letter page of simple, document-looking text.
    private func renderPDF(_ blocks: [PDFBlock]) -> (data: Data, text: String) {
        let page = CGRect(x: 0, y: 0, width: 612, height: 792)
        let data = NSMutableData()
        var mediaBox = page
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let pdf = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return (Data(), "") }

        pdf.beginPDFPage(nil)
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: pdf, flipped: true)
        pdf.translateBy(x: 0, y: page.height)
        pdf.scaleBy(x: 1, y: -1)

        let margin: CGFloat = 72
        let width = page.width - margin * 2
        var y: CGFloat = 72
        var text: [String] = []
        let ink = NSColor(calibratedWhite: 0.1, alpha: 1)

        func draw(_ string: String, font: NSFont, spacing: CGFloat, color: NSColor = ink) {
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = 2
            let attributed = NSAttributedString(string: string, attributes: [
                .font: font, .foregroundColor: color, .paragraphStyle: paragraph,
            ])
            let bounds = attributed.boundingRect(with: NSSize(width: width, height: 1000),
                                                 options: [.usesLineFragmentOrigin, .usesFontLeading])
            attributed.draw(with: NSRect(x: margin, y: y, width: width, height: ceil(bounds.height)),
                            options: [.usesLineFragmentOrigin, .usesFontLeading])
            y += ceil(bounds.height) + spacing
            text.append(string)
        }

        for block in blocks {
            switch block {
            case .heading(let string):
                draw(string, font: .systemFont(ofSize: 17, weight: .bold), spacing: 2,
                     color: NSColor(calibratedRed: 0.04, green: 0.12, blue: 0.25, alpha: 1))
            case .subheading(let string):
                draw(string, font: .systemFont(ofSize: 11, weight: .medium), spacing: 8, color: .darkGray)
            case .bold(let string):
                draw(string, font: .systemFont(ofSize: 11, weight: .semibold), spacing: 12)
            case .body(let string):
                draw(string, font: .systemFont(ofSize: 11), spacing: 12)
            case .rule:
                pdf.setStrokeColor(NSColor(calibratedRed: 0.18, green: 0.44, blue: 0.93, alpha: 1).cgColor)
                pdf.setLineWidth(1.5)
                pdf.move(to: CGPoint(x: margin, y: y))
                pdf.addLine(to: CGPoint(x: page.width - margin, y: y))
                pdf.strokePath()
                y += 16
            case .table(let rows):
                let columnWidth = width / CGFloat(rows.first?.count ?? 1)
                for (index, row) in rows.enumerated() {
                    if index == 0 {
                        pdf.setFillColor(NSColor(calibratedWhite: 0.92, alpha: 1).cgColor)
                        pdf.fill(CGRect(x: margin, y: y - 3, width: width, height: 20))
                    }
                    for (column, cell) in row.enumerated() {
                        let isEmphasized = index == 0 || (index == rows.count - 1 && row.first == "Total")
                        let font: NSFont = isEmphasized ? .systemFont(ofSize: 10, weight: .semibold) : .systemFont(ofSize: 10)
                        NSAttributedString(string: cell, attributes: [.font: font, .foregroundColor: ink])
                            .draw(at: NSPoint(x: margin + 6 + CGFloat(column) * columnWidth, y: y))
                    }
                    y += 20
                    pdf.setStrokeColor(NSColor(calibratedWhite: 0.8, alpha: 1).cgColor)
                    pdf.setLineWidth(0.5)
                    pdf.move(to: CGPoint(x: margin, y: y - 3))
                    pdf.addLine(to: CGPoint(x: page.width - margin, y: y - 3))
                    pdf.strokePath()
                    text.append(row.joined(separator: " "))
                }
                y += 14
            }
        }

        NSGraphicsContext.current = previous
        pdf.endPDFPage()
        pdf.closePDF()
        return (data as Data, text.joined(separator: "\n"))
    }

    /// A simple drawn site plan, so the library shows an image too.
    private func sitePlanPNG() -> Data {
        let size = NSSize(width: 1200, height: 900)
        let image = NSImage(size: size, flipped: true) { rect in
            NSColor(calibratedRed: 0.95, green: 0.94, blue: 0.90, alpha: 1).setFill()
            rect.fill()

            let lawn = NSBezierPath(roundedRect: NSRect(x: 120, y: 120, width: 960, height: 620), xRadius: 40, yRadius: 40)
            NSColor(calibratedRed: 0.62, green: 0.80, blue: 0.55, alpha: 1).setFill()
            lawn.fill()

            let river = NSBezierPath()
            river.move(to: NSPoint(x: 0, y: 820))
            river.curve(to: NSPoint(x: 1200, y: 780), controlPoint1: NSPoint(x: 400, y: 740), controlPoint2: NSPoint(x: 800, y: 880))
            river.lineWidth = 70
            NSColor(calibratedRed: 0.45, green: 0.66, blue: 0.86, alpha: 1).setStroke()
            river.stroke()

            let path = NSBezierPath()
            path.move(to: NSPoint(x: 160, y: 400))
            path.curve(to: NSPoint(x: 1040, y: 360), controlPoint1: NSPoint(x: 420, y: 220), controlPoint2: NSPoint(x: 760, y: 560))
            path.lineWidth = 18
            NSColor(calibratedWhite: 0.85, alpha: 1).setStroke()
            path.stroke()

            let features: [(String, NSRect, NSColor)] = [
                ("Playground", NSRect(x: 220, y: 180, width: 220, height: 150), NSColor(calibratedRed: 0.98, green: 0.78, blue: 0.40, alpha: 1)),
                ("Pump Station 2", NSRect(x: 820, y: 520, width: 160, height: 110), NSColor(calibratedWhite: 0.55, alpha: 1)),
                ("Pavilion", NSRect(x: 600, y: 200, width: 170, height: 120), NSColor(calibratedRed: 0.80, green: 0.55, blue: 0.45, alpha: 1)),
            ]
            for (label, frame, color) in features {
                color.setFill()
                NSBezierPath(roundedRect: frame, xRadius: 10, yRadius: 10).fill()
                NSAttributedString(string: label, attributes: [
                    .font: NSFont.systemFont(ofSize: 24, weight: .semibold), .foregroundColor: NSColor(calibratedWhite: 0.15, alpha: 1),
                ]).draw(at: NSPoint(x: frame.minX + 12, y: frame.maxY + 8))
            }
            NSAttributedString(string: "RIVERSIDE PARK — SITE PLAN (ILLUSTRATIVE)", attributes: [
                .font: NSFont.systemFont(ofSize: 30, weight: .bold), .foregroundColor: NSColor(calibratedRed: 0.04, green: 0.12, blue: 0.25, alpha: 1),
            ]).draw(at: NSPoint(x: 120, y: 50))
            return true
        }
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { return Data() }
        return png
    }
}

// MARK: - Import fixtures

/// Invented files for the Import screenshots: a messy tracking spreadsheet
/// and a folder of letters and email, written to a scratch folder.
@MainActor
private struct DemoImportFixtures {
    let environment: AppEnvironment
    private let folder = FileManager.default.temporaryDirectory.appending(path: "Custodian Demo Import", directoryHint: .isDirectory)

    func spreadsheet() -> URL {
        let rows = [
            "Subject,Sent to,Date sent,Tracking #,Status,Notes",
            "2027 preliminary budget worksheets,Twp. of Example,11/26/26,OPRA-2026-0412,acknowledged,",
            "Playground equipment purchase orders,Borough of Sampleton,10/02/26,,awaiting response,Ask about the spring order too",
            "Water main break repair invoices,Sampleton MUA,\"Sept 14, 2026\",SMUA-1187,Partially granted,Invoices only; no photos",
            "Body camera policy,Sample County Sheriff,8/3/26,,closed - records received,",
            "Superintendent employment contract,Example Board of Education,2026-07-21,,Denied,Appeal?",
            "Grant monitoring reports,Federal Example Agency,06/30/2026,FEA-2026-001902,pending,",
            "Snow removal overtime 2025,Township of Example,1/6/26,,submitted,",
        ]
        let url = folder.appending(path: "Requests tracker 2026.csv")
        write(Data(rows.joined(separator: "\n").utf8), to: url)
        return url
    }

    /// One folder of what came back: two letters that name their request,
    /// one that only describes it, and an email that belongs to nothing.
    func documentFiles() -> [URL] {
        let builder = DemoLibraryBuilder(environment: environment, now: .now)
        let mail = folder.appending(path: "From the clerks", directoryHint: .isDirectory)
        let day: (Int) -> Date = { Calendar.current.date(byAdding: .day, value: $0, to: .now) ?? .now }
        write(builder.letterPDF(
            from: "TOWNSHIP OF EXAMPLE", office: "Office of the Municipal Clerk", date: day(-1),
            reference: "OPRA request W-88314, overtime payroll summaries",
            paragraphs: [
                "The overtime payroll summaries you requested are enclosed, January 2025 through October 2026.",
                "A copying fee of $12.50 applies. Payment may be made by check to the Township of Example.",
            ]
        ).data, to: mail.appending(path: "W-88314 response.pdf"))
        write(builder.letterPDF(
            from: "FEDERAL EXAMPLE AGENCY", office: "FOIA Office", date: day(-24),
            reference: "FOIA request FEA-2027-000231",
            paragraphs: [
                "This acknowledges receipt of your Freedom of Information Act request for environmental review correspondence.",
                "Your request has been assigned tracking number FEA-2027-000231. Please cite it in any correspondence.",
            ]
        ).data, to: mail.appending(path: "FEA-2027-000231 acknowledgment.pdf"))
        write(builder.letterPDF(
            from: "BOROUGH OF SAMPLETON", office: "Borough Clerk", date: day(-3),
            reference: "Your records request",
            paragraphs: [
                "The bid tabulations for the Riverside Park renovation are attached.",
                "The contract award resolution will follow once Council adopts its minutes.",
            ]
        ).data, to: mail.appending(path: "Scan_0042.pdf"))
        let email = [
            "From: Sampleton Civic Association <news@civic.example>",
            "To: Jordan Sample <jordan@requester.example>",
            "Subject: December meeting agenda",
            "Date: \(rfc2822.string(from: day(-2)))",
            "Message-ID: <agenda-1202@civic.example>",
            "MIME-Version: 1.0",
            "Content-Type: text/plain; charset=utf-8",
            "",
            "The December meeting is on the 9th at 7 p.m. in the library annex.",
            "",
        ]
        write(Data(email.joined(separator: "\r\n").utf8), to: mail.appending(path: "December meeting agenda.eml"))
        return [mail]
    }

    private var rfc2822: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
        return formatter
    }

    private func write(_ data: Data, to url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url)
    }
}

#endif
