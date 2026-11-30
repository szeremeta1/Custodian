# Federal FOIA — Research Brief & Design

Research conducted 2026-07-08 against primary sources. Everything below is
either cited or explicitly flagged as unsettled. This document is the
basis for Custodian's `FederalFOIA` law provider; the provider's code
comments cite back to the subsections here.

---

## Part 1 — Research brief

### 1. Response clock

**20 working days.** An agency must "determine within 20 days (excepting
Saturdays, Sundays, and legal public holidays) after the receipt of any
such request whether to comply" — 5 U.S.C. § 552(a)(6)(A)(i). This maps
exactly onto Custodian's `ResponsePeriod.businessDays(20)` with a federal
holiday calendar. The same 20-working-day clock governs the agency's
decision on an administrative appeal (§ 552(a)(6)(A)(ii)).

**"Unusual circumstances" extension.** The agency may extend either clock
by written notice, but "no such notice shall specify a date that would
result in an extension for more than ten working days" without giving the
requester an opportunity to modify or arrange an alternative timeframe —
§ 552(a)(6)(B). Unlike OPRA's open-ended discretionary extension, this is
a bounded, one-shot statutory right. *Modeling decision:* Custodian's
existing Grant Extension flow already records agency extensions with an
arbitrary date; the 10-working-day bound is enforced socially via a
practice note, not mechanically — agencies do exceed it by agreement, so
hard-coding the cap would fight reality.

**Multi-track processing.** Statutory, not folklore: § 552(a)(6)(D)
authorizes agencies to promulgate regulations "providing for multitrack
processing" based on the amount of work/time involved (simple / complex /
expedited tracks in practice), including offering requesters a chance to
narrow scope to qualify for a faster track. *Modeling decision:* practice
note, not request state — the assigned track is agency-internal, often
undisclosed, and has no deadline consequence Custodian could compute.

### 2. Fee categories

§ 552(a)(4)(A)(ii) defines three charging regimes:

| Category | May be charged |
| --- | --- |
| Commercial use | search + duplication + review |
| Educational / noncommercial scientific / news media | duplication only |
| All other requesters | search + duplication |

Non-commercial requesters get "the first two hours of search time" and
"the first one hundred pages of duplication" free — § 552(a)(4)(A)(iv).
Fee waivers are available where disclosure "is in the public interest
because it is likely to contribute significantly to public understanding
of the operations or activities of the government" (§ 552(a)(4)(A)(iii)).

*Modeling decision:* the requester's category is a real, per-request fact
that belongs in a proper request letter and affects fees — it becomes a
stored field on `RecordsRequest` (empty for OPRA requests), surfaced in
the UI only for FOIA-law requests, and a generator token.

### 3. Expedited processing

§ 552(a)(6)(E): granted on "compelling need" — (I) imminent threat to
life or physical safety, or (II) for "a person primarily engaged in
disseminating information, urgency to inform the public concerning actual
or alleged Federal Government activity" — with the agency required to
decide the expedite request "within 10 days." *Modeling decision:* a
stored boolean on the request (drives a letter section and a validation
reminder that the justification must be certified), plus practice notes.
No separate 10-day timer — the value is in the letter and the record, not
another clock.

### 4. Exemptions & exclusions

Nine (b) exemptions (national security; internal personnel rules;
statutory; trade secrets/confidential commercial; deliberative process;
personal privacy; law-enforcement records with six harm categories;
financial-institution examination; geological well data) and three (c)
exclusions (active criminal enforcement secrecy; informant identity; FBI
foreign-intelligence classification). *Modeling decision:* denials record
the cited exemptions as free text in the existing response-summary field
(searchable, feeds the {{DENIAL_REASON}} token). Exemption combinations
like "(b)(6)/(b)(7)(C)" are too messy for an enum, and the text flows
straight into appeal letters where it's actually used.

### 5. Referrals & consultations

Requests are routinely referred to another agency/component when
responsive records originated elsewhere; the receiving agency responds
directly to the requester. No OPRA analogue. *Modeling decision:* one new
built-in status, **Referred to Another Agency** — open (still active
work), deadline clock stopped (the original agency's clock is no longer
the operative one), with its own timeline event kind. The status catalog
was built to be extended; seeding gap-fills it into existing stores.

### 6. Appeals — three venues

1. **Administrative appeal to the agency.** The FOIA Improvement Act of
   2016 set the statutory floor: requesters get "not less than 90 days
   after the date of such adverse determination" to appeal —
   § 552(a)(6)(A)(i)(III)(aa). Most agencies use exactly 90 calendar
   days. Modeled as `filingWindow: .calendarDays(90)` with a practice
   note that individual agency regulations may allow more (never less).
2. **OGIS mediation.** The Office of Government Information Services
   (National Archives) is the statutory FOIA ombudsman (§ 552(h)).
   Participation "is voluntary and the office has no binding authority"
   (archives.gov/ogis). No filing deadline; OGIS response letters "cannot
   be used in any subsequent proceedings." Structurally identical to how
   `NewJerseyOPRA` models the GRC: `filingWindow: nil`. The practice note
   warns that seeking mediation does not stop or extend any other clock.
3. **Federal district court.** § 552(a)(4)(B) grants jurisdiction, but
   **FOIA itself specifies no limitations period.** Courts apply the
   general 6-year catch-all for civil actions against the United States,
   28 U.S.C. § 2401(a), with genuinely unsettled accrual questions
   (constructive-exhaustion accrual; the interaction with recent
   accrual case law). *Modeling decision:* `filingWindow: nil` — encoding
   "6 years" as a computed deadline would assert false precision. The
   venue summary and appeal guidance state the 6-year analogy, flag the
   uncertainty, and advise confirming current law before relying on it.
   When an agency misses its deadline the requester is deemed to have
   exhausted administrative remedies (§ 552(a)(6)(C)(i)) and may sue
   directly, unless the agency answers before suit is filed (*Oglesby v.
   Department of the Army*, 920 F.2d 57 (D.C. Cir. 1990)).

**Per-agency appeal windows (verified 2026-11-30).** The 90-day floor is
the minimum. DHS and SBA allow 90 working days; DOI counts 90 workdays
from receipt; several agencies count from the date they receive the
appeal rather than the postmark; a few regulations are older than the
2016 amendments and still say less, but the statute controls. Custodian
keeps the conservative 90 calendar days from the letter and shows each
agency's own rule from the directory.

**Fee limitation (§ 552(a)(4)(A)(viii)).** An agency that misses its time
limit (including the extended date, unless its unusual-circumstances
notice was late) may not charge search fees, or, for news-media and
educational requesters, duplication fees. `FOIAFeeLimitation` computes
which fees are barred from the stored deadline and the first
determination on the timeline.

### 7. Federal holiday calendar

The 11 legal public holidays (5 U.S.C. § 6103; OPM): New Year's Day,
MLK Jr. Day (3rd Mon Jan), Washington's Birthday (3rd Mon Feb), Memorial
Day (last Mon May), **Juneteenth (June 19 — the actual date, unlike New
Jersey's third-Friday observance)**, Independence Day, Labor Day (1st Mon
Sep), Columbus Day (2nd Mon Oct), Veterans Day (Nov 11), Thanksgiving
(4th Thu Nov), Christmas. Observation shifts: Saturday → preceding
Friday, Sunday → following Monday (OPM "in lieu of" rules). No Good
Friday, no Election Day — both NJ-only.

**Inauguration Day** (Jan 20 every fourth year) is a holiday *only* for
federal employees in the DC area, and when it coincides with MLK Day no
separate in-lieu-of day exists. *Modeling decision:* excluded from the
calendar; the app has no per-locality holiday concept, the day affects
only DC-area offices, and skipping it at most makes a computed deadline
one day conservative once every four years. Documented in the provider.

### 8. Submission landscape

- FOIAonline (the old multi-agency portal) shut down September 30, 2023;
  its 11 remaining partner agencies moved to their own systems.
- foia.gov is the national portal; agencies must remain interoperable
  with it (OMB/DOJ M-19-10), and it can route requests to most agencies.
- Portal-only intake is spreading: **effective January 22, 2026, DHS and
  all its components stopped accepting mail and email FOIA requests
  entirely** (SecureRelease portal or foia.gov only — dhs.gov). The FBI's
  electronic intake is its eFOIPA portal. State runs its own portal.
- First-party requests (records about yourself — "FOIPA" in FBI usage)
  are processed under FOIA and the Privacy Act together and generally
  require identity verification (DOJ components use Form DOJ-361,
  Certification of Identity).

*Modeling decision:* Custodian's `SubmissionMethod.portal` already
exists; the agency directory records each agency's portal URL and
preferred channel. Custodian deliberately has no direct portal/API
submission integration — email hand-off stays native (mailto /
NSSharingService), and for portal-only agencies the app opens the portal
in the browser with the generated request text on the clipboard.

FOIA.gov has no public submission API: its request form checks a reCAPTCHA
on the server, and no agency publishes a status API. Each component with
a request form has a stable deep link,
`https://www.foia.gov/request/agency-component/<uuid>/`, which the
directory records. The **Filing Helper** builds on that: a `FilingPacket`
splits the request into the boxes FOIA.gov and the common portals (PAL,
SecureRelease, GovQA) ask for, each with a Copy button, and
`FilingDestination` opens the FOIA.gov form first, then the agency's own
portal, then email. Nothing is submitted for the requester.

### 9. Agency directory

foia.gov exposes the authoritative agency/component directory through
its public API (`https://api.foia.gov/api/agency_components`, JSON:API,
api.data.gov key). The starter set shipped with Custodian is curated from
that API and/or each agency's official FOIA page, with a per-record
`source` URL and retrieval date; fields that couldn't be verified are
left empty rather than guessed.

Since 1.3.1 the bundled directory is the full component list (409
records) generated by `Scripts/federal-directory/build.py` from a
complete API sweep (about 12 pages of 50). Curated records keep their
names, channels and notes; FOIA.gov fills empty contacts and adds the
form link, public liaison, reading room and FY median processing days.
`appeals.json` adds each agency's appeal rule and office from its FOIA
regulations (319 records). FOIA.gov's `submission_web` data is partly
stale (some entries still point at FOIAonline), so retired hosts are
dropped and curated portals win.

**Refresh from FOIA.gov** (Settings → Agencies) repeats the sweep inside
the app, only when the user presses it, with FOIA.gov's `DEMO_KEY` (about
50 calls a day per IP) or the user's own api.data.gov key from the
Keychain. It caches the merged result in Application Support and can
revert to the bundled copy. It is the one approved network feature beyond
Sparkle; there is no status scraping and no automated submission.

### Sources

- 5 U.S.C. § 552 — https://www.law.cornell.edu/uscode/text/5/552
  (response clock, extension, expedite, fees, exemptions, exclusions,
  90-day appeal floor, multitrack: (a)(6)(D))
- FOIA.gov: https://www.foia.gov/how-to.html, /faq.html, /developer/
- OGIS: https://www.archives.gov/ogis/mediation-program (+ FAQs)
- 28 U.S.C. § 2401(a) & FOIA SoL discussion —
  https://foia.wiki/wiki/Statute_of_Limitations,
  https://www.justice.gov/archive/oip/courtdecisions/statute-limitations.html
- OPM federal holidays & in-lieu-of rules —
  https://www.opm.gov/policy-data-oversight/pay-leave/federal-holidays/,
  /pay-administration/fact-sheets/holidays-work-schedules-and-pay/
- FOIAonline sunset — https://www.muckrock.com/news/archives/2023/sep/26/foiaonline-shutting-down/,
  https://foia.blogs.archives.gov/2023/09/07/
- DHS portal-only policy (eff. 2026-01-22) & component contacts —
  https://www.dhs.gov/foia-contact-information (retrieved 2026-07-08)

---

## Part 2 — Design

The design as planned for the first FOIA release. Where the build went
another way, a note says so.

1. **Agency identity** — additive, optional-by-default fields on the
   existing `Agency` model (no fork): `parentOrganization` ("U.S.
   Department of Justice" over a component named "Federal Bureau of
   Investigation"), `portalURL` (FOIA submission portal, distinct from
   the general `website`), `appealOfficeContact` (free-form; many
   agencies' appeal office differs from intake), and `defaultLawID`
   (empty = inherit the workspace default). `defaultLawID` is what makes
   tracking "automatic and intuitive": pick the FBI and the request
   becomes a FOIA request with FOIA deadlines, no manual law selection.
   `municipality`/`county` simply stay empty for federal agencies.
2. **`FederalFOIA: PublicRecordsLaw`** (id `us-foia`) +
   **`FederalHolidayProvider: HolidayProvider`**, registered in
   `LawRegistry.standard()`. 20 business days; terminology: "FOIA
   Request", "FOIA Officer", "Adverse Determination"; submission methods
   portal/email/mail/fax; forms: fee-waiver justification, expedite
   justification, DOJ-361 Certification of Identity descriptor;
   validation: reasonable-description checks, first-party identity
   reminder, expedite-certification warning, fee-category guidance.
3. **Appeal venues** — three `AppealVenue`s (agency appeal 90 calendar
   days; OGIS nil; district court nil + uncertainty-honest prose). The
   existing `Appeal`/`AppealStatus`/`AppealOutcome` machinery fits
   unchanged; the appeals module was built venue-generic.
4. **Schema changes** — Agency: `parentOrganization`, `portalURL`,
   `appealOfficeContact`, `defaultLawID` (strings, default "").
   RecordsRequest: `feeCategoryRaw` (string, default ""),
   `expeditedRequested` (bool, default false). All additive with
   defaults, CloudKit-safe, same lightweight-migration class as the 1.1
   fax field and the appeals model. *As built:* these fields became
   `CustodianSchemaV2`, with a lightweight V1 → V2 stage and an on-disk
   migration test, the pattern every later schema change follows.
   New `BuiltInStatus.referred` + `TimelineEventKind.referred` are seed
   data, not schema. NJ OPRA behavior untouched.
5. **Templates** — three seeded FOIA templates (identifier-keyed
   gap-fill, like the GRC complaint): standard FOIA request letter,
   FOIA administrative appeal, fee-waiver justification. *As built:* a
   fourth, the Still-Interested response, came with the correspondence
   tripwire. New tokens:
   `{{FEE_CATEGORY_STATEMENT}}`, `{{EXPEDITED_SECTION}}` (rendered from
   the stored fields), reusing `{{DENIAL_DATE}}`/`{{DENIAL_REASON}}` for
   appeals.
6. **Agency directory delivery** — `Custodian/Resources/
   FederalAgencies.json` bundled as data (per-record `source` +
   `retrievedAt`), imported **only** through an explicit "Add Federal
   Agencies…" browser in the Agencies section: checkbox list, skips
   agencies already present (by name), never auto-seeds. New agencies
   are a JSON edit, never a Swift change. *As built:* the file is
   generated from FOIA.gov's full component list (409 records) by
   `Scripts/federal-directory/build.py`, and can be refreshed in the app
   on request (section 9).
