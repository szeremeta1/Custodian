# Adding a Jurisdiction

Custodian keeps everything jurisdiction-specific in **law providers**: one
type per public-records law, conforming to `PublicRecordsLaw`
(`Custodian/Core/LawEngine/PublicRecordsLaw.swift`). Custodian ships the
federal FOIA, every state and the District of Columbia, and the United
Kingdom's Freedom of Information Act 2000; a law with two clocks is
registered twice, with two ids. "No fixed deadline" means the statute
sets none, so Custodian computes no due date for it. A request no
statute governs (an archive, a company, a foreign body) has the law id
`other` and no provider: it gets no due date either.

**How every clock is counted.** The day the agency receives the request
is day zero; a request that arrives on a weekend, a holiday or a day the
office is closed is received on the next business day. Weekends, the
law's holidays and the agency's own closed days (`Agency.closedDays`)
are not business days. The response is due by the end of the due date,
so a request is overdue, and may be chased, from the next business day.
A provider supplies only the period and the calendar; these rules are
the engine's, and `DeadlineCorrectnessTests` checks them for every
registered law.

| Provider | `id` | Clock | Holiday calendar |
| --- | --- | --- | --- |
| `NewJerseyOPRA` | `us-nj-opra` | 7 business days | `NewJerseyHolidayProvider` |
| `FederalFOIA` | `us-foia` | 20 working days | `FederalHolidayProvider` |
| `AlaskaPRA` | `us-ak-apra`, `us-ak-apra-other` | 10 working days (executive agencies); none (others) | `RuleBasedHolidayProvider.alaska` |
| `ArizonaPRL` | `us-az-prl` | No fixed deadline ("promptly") | `RuleBasedHolidayProvider.arizona` |
| `CaliforniaCPRA` | `us-ca-cpra` | 10 calendar days | `RuleBasedHolidayProvider.californiaJudicial` |
| `ColoradoCORA` | `us-co-cora` | 3 working days | `RuleBasedHolidayProvider.colorado` |
| `HawaiiUIPA` | `us-hi-uipa` | 10 business days | `RuleBasedHolidayProvider.hawaii` |
| `IdahoPRA` | `us-id-pra`, `us-id-pra-nonresident` | 3 working days (residents); 21 days (nonresidents) | `RuleBasedHolidayProvider.idaho` |
| `MontanaRightToKnow` | `us-mt-rtk`, `us-mt-rtk-local` | 5 business days to acknowledge (state); none (local) | `RuleBasedHolidayProvider.montana` |
| `NevadaNPRA` | `us-nv-npra` | 5 business days | `RuleBasedHolidayProvider.nevada` |
| `NewMexicoIPRA` | `us-nm-ipra` | 15 calendar days | `RuleBasedHolidayProvider.newMexico` |
| `OregonPRL` | `us-or-prl` | 5 business days to acknowledge | `RuleBasedHolidayProvider.oregon` |
| `UtahGRAMA` | `us-ut-grama` | 10 business days | `RuleBasedHolidayProvider.utah` |
| `WashingtonPRA` | `us-wa-pra` | 5 business days | `RuleBasedHolidayProvider.washington` |
| `WyomingPRA` | `us-wy-pra` | 30 calendar days | `RuleBasedHolidayProvider.wyoming` |
| `ConnecticutFOIA` | `us-ct-foia` | 4 business days | `RuleBasedHolidayProvider.connecticut` |
| `DelawareFOIA` | `us-de-foia` | 15 business days | `RuleBasedHolidayProvider.delaware` |
| `DistrictOfColumbiaFOIA` | `us-dc-foia` | 15 business days | `RuleBasedHolidayProvider.districtOfColumbia` |
| `MaineFOAA` | `us-me-foaa` | 5 business days to acknowledge | `RuleBasedHolidayProvider.maine` |
| `MarylandPIA` | `us-md-pia` | 30 calendar days | `RuleBasedHolidayProvider.maryland` |
| `MassachusettsPRL` | `us-ma-prl` | 10 business days | `RuleBasedHolidayProvider.massachusetts` |
| `NewHampshireRTK` | `us-nh-rtk` | 5 business days | `RuleBasedHolidayProvider.newHampshire` |
| `NewYorkFOIL` | `us-ny-foil` | 5 business days | `RuleBasedHolidayProvider.newYork` |
| `PennsylvaniaRTKL` | `us-pa-rtkl` | 5 business days | `RuleBasedHolidayProvider.pennsylvania` |
| `RhodeIslandAPRA` | `us-ri-apra` | 10 business days | `RuleBasedHolidayProvider.rhodeIsland` |
| `VermontPRA` | `us-vt-pra` | 3 business days | `RuleBasedHolidayProvider.vermont` |
| `AlabamaOpenRecordsLaw` | `us-al-orl` | 10 calendar days to acknowledge | `AlabamaOpenRecordsLaw.holidays` |
| `ArkansasFOIA` | `us-ar-foia` | 3 working days | `ArkansasFOIA.holidays` |
| `FloridaPublicRecordsAct` | `us-fl-pra` | No fixed deadline ("promptly") | `FloridaPublicRecordsAct.holidays` |
| `GeorgiaOpenRecordsAct` | `us-ga-ora` | 3 business days | `GeorgiaOpenRecordsAct.holidays` |
| `KentuckyOpenRecordsAct` | `us-ky-ora` | 5 business days | `KentuckyOpenRecordsAct.holidays` |
| `LouisianaPublicRecordsLaw` | `us-la-prl` | 3 business days (records in use) | `LouisianaPublicRecordsLaw.holidays` |
| `MississippiPublicRecordsAct` | `us-ms-pra` | 7 working days | `MississippiPublicRecordsAct.holidays` |
| `NorthCarolinaPRL` | `us-nc-prl` | No fixed deadline ("as promptly as possible") | `NorthCarolinaPRL.holidays` |
| `OklahomaOpenRecordsAct` | `us-ok-ora` | No fixed deadline ("prompt, reasonable access") | `OklahomaOpenRecordsAct.holidays` |
| `SouthCarolinaFOIA` | `us-sc-foia` | 10 business days | `SouthCarolinaFOIA.holidays` |
| `TennesseePublicRecordsAct` | `us-tn-tpra` | 7 business days | `TennesseePublicRecordsAct.holidays` |
| `TexasPublicInformationAct` | `us-tx-pia` | 10 business days (outer limit) | `TexasPublicInformationAct.holidays` |
| `VirginiaFOIA` | `us-va-foia` | 5 working days | `VirginiaFOIA.holidays` |
| `WestVirginiaFOIA` | `us-wv-foia` | 5 business days | `WestVirginiaFOIA.holidays` |
| `IllinoisFOIA` | `us-il-foia` | 5 business days | `RuleBasedHolidayProvider.illinois` |
| `IndianaAPRA` | `us-in-apra` | 7 calendar days | `RuleBasedHolidayProvider.indiana` |
| `IowaOpenRecords` | `us-ia-open-records` | No fixed deadline | `RuleBasedHolidayProvider.iowa` |
| `KansasKORA` | `us-ks-kora` | 3 business days | `RuleBasedHolidayProvider.kansas` |
| `MichiganFOIA` | `us-mi-foia` | 5 business days | `RuleBasedHolidayProvider.michigan` |
| `MinnesotaDataPractices` | `us-mn-mgdpa`, `us-mn-mgdpa-subject` | None (public data); 10 business days (data about you) | `RuleBasedHolidayProvider.minnesota` |
| `MissouriSunshineLaw` | `us-mo-sunshine` | 3 business days | `RuleBasedHolidayProvider.missouri` |
| `NebraskaPublicRecords` | `us-ne-public-records` | 4 business days | `RuleBasedHolidayProvider.nebraska` |
| `NorthDakotaOpenRecords` | `us-nd-open-records` | No fixed deadline ("reasonable time") | `RuleBasedHolidayProvider.northDakota` |
| `OhioPublicRecordsAct` | `us-oh-pra` | No fixed deadline ("reasonable period") | `RuleBasedHolidayProvider.ohio` |
| `SouthDakotaOpenRecords` | `us-sd-open-records` | 10 business days | `RuleBasedHolidayProvider.southDakota` |
| `WisconsinPublicRecordsLaw` | `us-wi-prl` | No fixed deadline ("as soon as practicable") | `RuleBasedHolidayProvider.wisconsin` |
| `UnitedKingdomFOIA` | `uk-foia` | 20 working days | `UnitedKingdomHolidayProvider` |

Providers are grouped by region: `Custodian/Core/LawEngine/Northeast/`,
`States/` (the South), `Midwest/` and `West/`. The Northeast, Midwest and
Western calendars live in the matching folders under
`Custodian/Core/DeadlineEngine/`; each Southern provider carries its own
calendar as a static `holidays`. Shared draft checks are in
`CommonRequestChecks` and the regional helpers (`NortheastLawChecks`,
`MidwestLawChecks`, `WesternLawChecks`). Each state's sourced research
brief is `Docs/Jurisdictions/<ST>.md`, with anything not confirmed from a
primary source marked unverified.

Adding another law (a territory, a city ordinance, a foreign statute)
means writing one provider (and usually one holiday calendar),
registering it. The any-law letters (request, follow-up, appeal) read the
provider too, so a new law has letters at once; seeding templates of its
own is optional. Deadlines, the extension sheet, the exemption
ledger, appeal venues, the request linter and the governing-law pickers
all read the provider, so most of the app needs no change.

This guide walks through it with a made-up "Example State Public Records
Act". Its numbers are placeholders, not law.

## 1. Research and cite first

Write down, with sources, before writing code:

- the response period, and whether it counts business or calendar days,
- the legal holidays that stop the clock, and how weekend holidays are
  observed,
- extension tracks, how long each runs, and whether the agency must give
  notice inside the original window,
- appeal venues and their filing windows,
- the exemptions agencies cite most, with their citations,
- what the agency's official is called, and what a denial is called,
- accepted submission channels and any required forms.

[Docs/FOIA.md](FOIA.md) is the model: every rule the FOIA provider encodes
is traced to the statute, a regulation, or agency guidance, and the
genuinely unsettled points (such as the district-court window) are
described as unsettled rather than given false precision. Put the new brief
next to the state briefs, e.g. `Docs/Jurisdictions/EX.md`, and mark
anything you couldn't confirm from a primary source UNVERIFIED.

## 2. The holiday calendar

`BusinessDayCalculator` is the only place that counts days. It asks a
`HolidayProvider` for the holidays observed in a year:

```swift
nonisolated protocol HolidayProvider: Sendable {
    var regionName: String { get }
    func holidays(observedIn year: Int, calendar: Calendar) -> [Holiday]
}
```

Reuse `FederalHolidayProvider` if the state follows the federal calendar.
Otherwise the usual route is a `RuleBasedHolidayProvider` rule table, as
every state calendar is (see `DeadlineEngine/Northeast/` for examples);
its `regionName` must be unique, because the business-day cache is keyed
by it. For rules a table can't express, write a `HolidayProvider` using
the helpers in the protocol extension (`makeDate`, `nthWeekday`,
`lastWeekday`, `observedDate`, `easterSunday`). Return dates normalized to
the start of day, and handle observations that cross a year boundary (New
Year's Day on a Saturday observed on December 31): compute the surrounding
years and filter, as `FederalHolidayProvider` does. Weekends are always
Saturday and Sunday, whatever the Mac's region.

## 3. The provider

Create `Custodian/Core/LawEngine/ExampleStatePRA.swift`:

```swift
import Foundation

nonisolated struct ExampleStatePRA: PublicRecordsLaw {
    /// Persisted on workspaces, requests, templates, agencies and
    /// exemption claims. Never change it once shipped.
    static let lawID = "us-ex-pra"

    var id: String { Self.lawID }
    var displayName: String { "Example State PRA" }
    /// The full name a letter cites. Leave it out when `displayName`
    /// already is that name.
    var statuteName: String { "Example State Public Records Act" }
    var citation: String { "Ex. Stat. § 1-101 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-EX", name: "Example State", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "PRA",
            requestNoun: "PRA Request",
            custodianTitle: "Open Records Officer",
            denialTerm: "Denial",
            appealVenues: ["Office of Open Records", "Court of Common Pleas"]
        )
    }

    var responsePeriod: ResponsePeriod { .businessDays(5) }
    var holidayProvider: any HolidayProvider { ExampleStateHolidayProvider() }
    var submissionMethods: [SubmissionMethod] { [.email, .portal, .mail, .fax, .inPerson] }

    var forms: [FormDescriptor] {
        [FormDescriptor(id: "ex-pra-request-form", name: "Standard Request Form",
                        summary: "The state's uniform request form.", isRequired: false)]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(id: "ex-oor", name: "Office of Open Records",
                        summary: "Administrative appeal of a denial.",
                        filingWindow: .businessDays(15)),
            AppealVenue(id: "ex-court", name: "Court of Common Pleas",
                        isCourt: true,
                        summary: "Judicial review of the appeals officer's decision.",
                        filingWindow: .calendarDays(30)),
        ]
    }

    var appealGuidance: String { "A denial can be appealed to the Office of Open Records…" }
    var practiceNotes: [String] { ["Address the request to the agency's Open Records Officer."] }

    var extensionTiers: [ExtensionTier] {
        [ExtensionTier(id: "ex-thirty-day", name: "30-day extension", totalBusinessDays: 35,
                       citation: "Ex. Stat. § 1-105", note: "Notice must state the reason.")]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [ExemptionDescriptor(id: "ex-pra-deliberative", name: "Deliberative material",
                             citation: "Ex. Stat. § 1-102(b)(10)")]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if draft.agencyName.isEmpty {
            issues.append(ValidationIssue(severity: .error, message: "No agency is selected.",
                                          suggestion: "Requests go to a specific agency's Open Records Officer."))
        }
        return issues
    }
}
```

What each requirement drives:

| Requirement | Used by |
| --- | --- |
| `id` | Persisted keys everywhere. Stable forever; never reuse one. |
| `displayName`, `citation`, `jurisdiction` | Law pickers, badges, letters, reports |
| `statuteName` | The statute's full name in letters (`{{LAW_NAME}}`); defaults to `displayName` |
| `terminology` | Wording in the editor, inspector, generator and appeal views, and the `{{REQUEST_NOUN}}`, `{{CUSTODIAN_TITLE}}`, `{{DENIAL_TERM}}` and `{{LAW_SHORT_NAME}}` letter tokens |
| `responsePeriod`, `holidayProvider` | `responseDueDate(forSubmissionOn:)` and every deadline assessment |
| `submissionMethods` | Method pickers when marking a request submitted |
| `forms` | Form metadata for the law (the files themselves live in Forms) |
| `appealOptions` | The Appeal sheet's venues; `filingWindow` feeds `DeadlineEngine.appealFilingDeadline` (nil = no fixed window). Set `isCourt: true` on a court, suit or writ: the appeal-letter draft is offered only for the other venues |
| `appealGuidance`, `practiceNotes` | Guidance on denial and pointers in the request editor |
| `appealPacketProfile(for:)` | The appeal packet's wording for a venue: the filing's name, what the two sides are called, the provision. Optional: the default builds "<statute> Appeal", Requester against `terminology.custodianTitle`. Override it when a venue has its own words (the GRC's Complainant and Custodian of Record) |
| `extensionTiers` | The Grant Extension sheet's reasons; `requiresNoticeWithinOriginalWindow` drives the sheet's late-notice warning (note that `RecordsRequest.extensionNoticeWasLate`, which flags the timeline and inspector, applies to every tier) |
| `tollingRules` | The Record Tolling sheet's grounds (FOIA: request for information, fee clarification); empty hides the action |
| `exemptionCatalog` | The Exemptions Cited menu and the dashboard's win rates (free-form codes still work without it) |
| `officialResources` | The inspector's Official Links: portals, the statute, forms, guidance and appeal bodies. Build each with `LawResource(id:title:link:kind:)`, which drops anything that isn't https, and `compactMap` the list |
| `validate(_:)` | The request editor's linter. Takes a plain `RequestDraft`; never touches SwiftData |

`extensionTiers`, `tollingRules`, `exemptionCatalog` and `officialResources` have empty defaults, so a provider
can start without them.

Calendar-day windows (`.calendarDays`) apply the last-day rule: a window
that ends on a weekend or legal holiday runs to the next business day.

## 4. Register it

Add the provider to `LawRegistry.standard()`
(`Custodian/Core/LawEngine/LawRegistry.swift`), the single registration
point, in its region's block:

```swift
static func standard() -> LawRegistry {
    LawRegistry(laws: [
        NewJerseyOPRA(),
        FederalFOIA(),
        // Northeast
        ConnecticutFOIA(),
        …
        ExampleStatePRA(),
    ])
}
```

Governing-law pickers list `lawRegistry.all` in registration order.

## 5. Seed its templates (optional)

Every registered law already has a request letter, a follow-up and an
appeal letter: the three any-law templates (`lawID:
RequestTemplate.anyLawID`) take their wording from the provider through
`LawLetterContext`. Seed a template of the law's own only when its
procedure needs different text, as the GRC complaint and the FOIA appeal
do; `RequestGeneratorService.preferredTemplate` then picks it ahead of the
any-law one. Built-in templates live in `SeedService.templateSpecs`
(`Custodian/Core/Persistence/SeedService.swift`). Add specs with a stable
`identifier` (prefixed with the law, e.g. `us-ex-pra-standard-request`),
the `kind`, the body with `{{TOKEN}}` placeholders, and
`lawID: ExampleStatePRA.lawID`. Seeding gap-fills new built-ins on the next
launch of an existing library, matches them by identifier, and never
overwrites a user's edits. The tokens a letter can fill are listed in
the template editor and built by `RequestGeneratorService`.

## 6. Places that still name a law

Most of the app is law-agnostic, but a few spots branch on a specific law
or default to OPRA. Check each when adding a law:

- **FOIA-only UI.** `RequestEditorView` and `RequestInspectorView` show the
  fee-category and expedited-processing controls only when the law is
  `FederalFOIA.lawID`. A new law with similar concepts needs its own
  section there.
- **OPRA as the fallback default.** New workspaces
  (`WorkspaceEditorView`), the request editor and the request list default
  to `NewJerseyOPRA.lawID` when no workspace default applies, and
  `RecordsRequest.lawID` and `Workspace.defaultLawID` default to it in the
  schema. A new law is chosen through a workspace's or agency's default.
- **Federal agency directory.** Only for federal laws:
  `Custodian/Resources/FederalAgencies.json` and `FederalAgencyDirectory`.

## 7. Tests

Add a suite under `CustodianTests/`, following `LawEngineTests`,
`DeadlineEngineTests`, `FederalFOIATests` and `OPRA2024Tests`:

- the holiday calendar for several years, including weekend observation
  and year-boundary shifts,
- response due dates across holidays (Thanksgiving and the year end are
  good stress tests),
- each extension tier and appeal window, including the last-day rule,
- every `validate(_:)` rule, firing and not firing,
- that `LawRegistry.standard()` resolves the new `id`.

Run the full suite (see [CONTRIBUTING.md](../CONTRIBUTING.md#build-and-test))
and keep it green.

## 8. Document it

- This page: a row in the table above.
- README: only if the summary under "Law engine" changes (a new kind of
  jurisdiction, say).
- `CHANGELOG.md`: an entry under Unreleased.
- The research brief from step 1 in `Docs/Jurisdictions/`.

## What not to do

- Don't compute a deadline anywhere but the deadline engine.
- Don't change an existing `id`, venue `id`, tier `id` or exemption `id`:
  they are persisted.
- Don't store law-specific values as new enum cases in the schema; laws
  are keyed by string so the catalog can grow without a migration.
