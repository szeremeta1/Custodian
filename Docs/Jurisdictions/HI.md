# Hawaii — Uniform Information Practices Act (Modified) (UIPA)

- **Citation:** HRS chapter 92F (§§ 92F-1 to 92F-43). Short title in HRS § 92F-1.
- **Implementing rules:**
  - **HAR chapter 2-71**, "Agency Procedures and Fees for Processing Government Record Requests" (eff. Feb. 26, 1999).
  - **HAR chapter 2-73**, "Administrative Appeal Procedures" (eff. Dec. 31, 2012).
  - Both are issued by the Office of Information Practices (OIP).
- **Research date:** 2026-11-30.
- **Sources read:** Statute text came from the Legislature's official HRS server (data.capitol.hawaii.gov/hrscurrent; directories dated 1/6/2026). Rule text came from OIP's official pages (ags.hawaii.gov/oip). Holiday dates came from the Department of Human Resources Development (DHRD) state-holiday list. Court opinions came from the Hawaii Judiciary site. Source numbers in brackets point to § 12.
- **Overall confidence:** **High** for the clock, extensions, fees, appeals and holidays, which are all quoted from current official text. **Medium** for submission channels: there is no central portal.

> **Pending rule change — watch this.**
> - OIP has proposed to **repeal HAR chs. 2-71 and 2-73 and replace them with HAR chs. 3-200 and 3-201**. The new numbers follow OIP's July 1, 2016 administrative move from the Lieutenant Governor's office to the Department of Accounting and General Services (DAGS).
> - The **public hearing is December 1, 2026** (the day after this research date). [8]
> - In the proposed text, the response deadlines (10 / 5 / 20 business days) are **unchanged**. The fees would rise:
>   - search: $2.50 → **$5** per 15 minutes;
>   - review and segregation: $5 → **$10** per 15 minutes;
>   - fees not assessed: first $30 → **first $60**;
>   - prepayment threshold: $30 → **$60**;
>   - public-interest waiver: $60 → **100% of the fees, unless "unduly burdensome"**. [9]
> - **Until adoption, filing with the Lieutenant Governor and the effective date, HAR 2-71 and 2-73 remain in force.** Re-check after December 2026. A Custodian implementation should keep the rule citations behind one constant so the rename to 3-200 / 3-201 is a one-line change.
>
> **No UIPA amendments in 2026.** The Legislative Reference Bureau's 2026 Acts list shows no 2026 Act amending ch. 92F. The latest amendment reflected in the current HRS § 92F-12 history is L 2020, c 47. [1][12]

---

## 1. Statute and scope

- **Right of access.** "All government records are open to public inspection unless access is restricted or closed by law." — HRS § 92F-11(a). "Except as provided in section 92F-13, each agency upon request by any person shall make government records available for inspection and copying during regular business hours." — § 92F-11(b). [1] (verified 2026-11-30)
- **Who may request.** "Any person" — § 92F-11(b). "Person" means "an individual, corporation, government, or governmental subdivision or agency, business trust, estate, trust, partnership, association, or any other legal entity" — § 92F-3. **No residency requirement.** [1]
- **No purpose requirement.** The contents of a formal request (HAR § 2-71-12(b)) do not include a purpose. A purpose and identity statement is needed only to support a fee waiver (§ 2-71-12(b)(3)). [3]
- **Who is covered.** "Agency" means "any unit of government in this State, any county, or any combination of counties; department; institution; board; commission; district; council; bureau; office; governing authority; other instrumentality of state or county government; or corporation or other establishment owned, operated, or managed by or on behalf of this State or any county".
  - Excluded: "the nonadministrative functions of the courts of this State" — § 92F-3.
  - The Legislature is covered, subject to the legislative exception in § 92F-13(5). [1]
  - **State and county agencies follow the same OIP rules.** Unlike Alaska, county agencies are under HAR 2-71 too (§ 92F-26 for Part III; § 92F-42(12)–(13)).
- **Government record:** "information maintained by an agency in written, auditory, visual, electronic, or other physical form" — § 92F-3. [1]
- **No duty to compile.** "Unless the information is readily retrievable by the agency in the form in which it is requested, an agency shall not be required to prepare a compilation or summary of its records." — § 92F-11(c). [1]
- **Required disclosures.** § 92F-12(a) lists record types that must be made available "any other provision in this chapter to the contrary notwithstanding". Examples:
  - final opinions and orders;
  - purchasing information, including bid results;
  - certain public employee information (§ 92F-12(a)(14)).
  - These records must be disclosed within 10 business days (HAR § 2-71-13(a)). [1][3]
- **Personal records (Part III) are a separate track.** An individual's request for *their own* "personal record" follows §§ 92F-21 to -28. There:
  - the agency must permit review and copying "within ten working days following the date of receipt";
  - it may extend "for an additional twenty working days" by giving a written explanation of unusual circumstances within the initial ten working days — § 92F-23. [1]
  - *Modeling:* use the same 10 + 20 shape as the Part II clock.

## 2. Response deadline (Part II, public requests)

- **Text (HAR § 2-71-13):**
  - (a) A record required to be disclosed under § 92F-12, or "available for public access in its entirety": "The agency shall disclose the record within a reasonable time not to exceed ten business days."
  - (b) All other records, "including records that will be segregated": the agency shall "(1) Provide a notice in accordance with section 2-71-14 within ten business days; and (2) Disclose the requested record within five business days after providing notice or, when applicable, after receiving a prepayment under section 2-71-19; provided that the agency may disclose incrementally when authorized under section 2-71-15." [3] (verified 2026-11-30)
- **Day type:** **business days.** "'Business day' means a government agency business day within the office hours set forth in section 80-1, HRS, excluding Saturdays, Sundays, and state holidays observed pursuant to chapter 8, HRS" — HAR § 2-71-2. [3]
- **Acknowledgment vs. production.** There are two deadlines:
  1. a **notice** deadline: 10 business days, stating grant or denial, fees, prepayment and timing (§ 2-71-14);
  2. a **disclosure** deadline: 5 business days after the notice or after prepayment.
  - For a § 92F-12 or fully-public record, the 10 business days is a **production** deadline.
  - *Custodian:* model the response period as `businessDays(10)` for the notice. Add a follow-on "disclosure due" of `businessDays(5)` from the notice date or prepayment date. [3]
- **Day-zero rule:** HAR 2-71 does not define a counting convention. The general statute, HRS § 1-29, applies: "computed by excluding the first day and including the last, unless the last day is a Sunday or holiday and then it is also excluded" [5]. **The day of receipt is not counted.** For OIP appeals, HAR § 2-73-3 says the same: "the day of the act or event … shall not be included, but the last day of the period shall be included". Periods are measured in business days. [4]
- **Last-day rule:** Business-day counts always end on a business day.
  - For *calendar*-day periods, HRS § 1-29 excludes a Sunday or holiday last day. **A Saturday last day is excluded only "when so provided by the rules of court."** For a non-court calendar period that ends on a Saturday, the statute does not roll the deadline forward. [5]
  - **Caveat:** The HRS annotation to § 1-29 cites a 2017 Hawaii Supreme Court case (139 H. 386) that treated **Columbus Day, a federal holiday, as a "holiday" for § 1-29 purposes** [5]. This may affect *calendar*-day computations (for example, court windows). It does not affect "business day" under HAR 2-71, which is tied to ch. 8 state holidays.
- **Wrong unit within an agency.** The request must be forwarded to the department head, and "the duties of this section do not commence until the head receives the request" — § 2-71-13(d)–(e). [3]
- **Silence.** No rule says "deemed denied". However:
  - (i) OIP appeals may be filed when "the agency does not provide a written response to the request", counting from "the last day of the time period provided for the agency's written response" — HAR § 2-73-12(a)(1)(C) [4];
  - (ii) the official HRS case note to § 92F-15 states that "access is withheld by agency's non-response" (83 H. 378, 927 P.2d 386) [1].
  - *Custodian:* treat silence after day 10 as an **appealable denial**. It is not an automatic statutory denial.
- **Informal requests** (any form, including oral) get a response "in a reasonably timely manner", with **no fixed clock**. If fees will be $15 or more, the agency must tell the requester the amount or an estimate first. A dissatisfied requester may file a formal request — HAR § 2-71-11. [3]
- **Abandonment.** The requester must pay fees, make inspection arrangements or clarify within **20 business days** after the postmark date of the notice or the date records were made available. Otherwise the request is "presumed to have been abandoned" — HAR § 2-71-16(b). OIP's guidance says "postmarked or emailed". [3][7]

## 3. Extensions ("extenuating circumstances")

| Track | Length | Day type | Measured from | Notice | Citation |
|---|---|---|---|---|---|
| `hi-extenuating-ack` | Notice due ≤ **20 business days** after receipt, instead of 10 | business | **date agency received the request** | Optional written **acknowledgment within the first 10 business days**, stating that the notice will be sent within 20 business days. Disclosure is still due 5 business days after notice or prepayment. | HAR § 2-71-13(c) [3] |
| `hi-incremental` | Each increment within **20 business days** | business | the prior increment (single prepayment), or receipt of each incremental prepayment | Must be stated in the § 2-71-14 notice ("the agency's intent to disclose the records incrementally"). Only when extenuating circumstances exist **and** records are voluminous. Continues until all records are disclosed or the request is abandoned. | HAR § 2-71-15(b)–(c); § 2-71-14(a)(5) [3] |
| `hi-personal-record` (Part III only) | +20 **working** days | working | end of the initial 10 working days | Written explanation of unusual circumstances within the initial 10 working days | HRS § 92F-23 [1] |

**"Extenuating circumstances" exist when** (§ 2-71-15(a)):
1. the agency must consult another person on whether an exemption applies;
2. the request requires extensive search, review or segregation;
3. the agency needs more time to avoid unreasonable interference with its other duties;
4. a natural disaster or other situation beyond its control intervenes. [3] (verified 2026-11-30)

**OIP's plain-language guidance** describes the extension as "usually not more than 10 additional business days" [7]. This matches 20 business days measured from receipt.

## 4. Fees

- **Copy costs (statute).** A copy is furnished "upon the payment of the reasonable cost of reproducing such copy". The cost "shall not be less than 5 cents per page, sheet, or fraction thereof", except as provided in § 91-2.5 and except for GIS data — HRS § 92-21. Each agency sets its own per-page rate. **No statewide fixed rate exists.** [6]
- **Search, review and segregation fees (current HAR § 2-71-31(a)):**
  - search: **$2.50 per 15 minutes** or fraction;
  - review and segregation: **$5 per 15 minutes** or fraction;
  - actual third-party charges for search help.
  - "The agency shall not assess the first $30 in total amount of the fees under paragraphs (1) and (2)."
  - Agencies whose statutes require actual-cost recovery may set fees by rule, after OIP review — § 2-71-31(b)–(c).
  - No search, review or segregation fee is charged when none of that work is needed — § 2-71-31(d). [3] (verified 2026-11-30)
- **Public-interest waiver (current HAR § 2-71-32).** An agency "shall waive **$60** of the fees" when all of the following hold:
  1. the request includes a statement of facts, including the requester's identity;
  2. the record pertains to agency operations or activities, without regard to its "relative importance";
  3. it is not readily available in the public domain;
  4. the requester has "the primary intention and the actual ability to widely disseminate" the information to the general public. [3]
  - In total, a qualifying requester pays nothing for the first $90 of search, review and segregation fees ($30 not assessed + $60 waived). This is arithmetic from §§ 2-71-31 and -32, not a rule text.
- **Prepayment (HAR § 2-71-19(b)).** The agency may require:
  - **50%** of estimated search, review and segregation fees when the estimate **exceeds $30**;
  - **100%** of other costs (copying, transmission);
  - **100%** of unpaid fees from prior requests, including abandoned ones. [3]
- **Fees for withheld records.** Search and review fees may be charged even if the record ends up withheld, if the agency reasonably believed it was disclosable — § 2-71-33. [3]
- **Commercial use:** no separate tier. Commercial requesters may not meet the dissemination test for the waiver.
- **Proposed (not in force):** see the pending-change box above. Proposed HAR § 3-200-31 sets $5 / $10 per 15 minutes with the first $60 not assessed. § 3-200-32 sets a full waiver unless "unduly burdensome". § 3-200-19 sets the prepayment threshold at $60. [9]

## 5. Exemptions — most commonly cited

HRS § 92F-13 has **five** exceptions. § 92F-14 gives examples of "significant privacy interests". The agency bears the burden of proof (§ 92F-15(c)). [1]

| id | Name | Citation | Summary |
|---|---|---|---|
| `hi-uipa-privacy` | Clearly unwarranted invasion of personal privacy | HRS § 92F-13(1); § 92F-14(a) | Balancing test: disclosure is *not* clearly unwarranted "if the public interest in disclosure outweighs the privacy interest of the individual". [1] |
| `hi-uipa-privacy-medical` | Medical / psychological information | § 92F-14(b)(1) | Significant privacy interest example. [1] |
| `hi-uipa-privacy-criminal-investigation` | Criminal investigation information | § 92F-14(b)(2) | Information "identifiable as part of an investigation into a possible violation of criminal law", except as needed to prosecute or investigate. [1] |
| `hi-uipa-privacy-personnel` | Personnel file / applications | § 92F-14(b)(4) | A personnel file is private **except** for: § 92F-12(a)(14) information; and, for misconduct leading to **suspension or discharge**, the employee's name, the nature of the misconduct, the summary of allegations, findings and conclusions, and the discipline. That disclosure follows the final grievance step and a written decision, plus **30 calendar days** (or **90 days for county police officers**). [1] |
| `hi-uipa-privacy-finances` | Personal finances | § 92F-14(b)(6) | Income, assets, liabilities, creditworthiness and the like. [1] |
| `hi-uipa-privacy-social-services` | Social services / welfare eligibility | § 92F-14(b)(3) | [1] |
| `hi-uipa-privacy-licensing` | License-fitness inquiries | § 92F-14(b)(7) | Information compiled on fitness to obtain or keep a license, with statutory exceptions. [1] |
| `hi-uipa-litigation` | Litigation records not discoverable | § 92F-13(2) | Records pertaining to the prosecution or defense of an action the State or a county "is or may be a party" to, "to the extent that such records would not be discoverable". [1] |
| `hi-uipa-frustration` | Frustration of a legitimate government function | § 92F-13(3) | Records "that, by their nature, must be confidential in order for the government to avoid the frustration of a legitimate government function". Requires an **individualized** showing. In *Peer News LLC v. City & County of Honolulu*, SCAP-16-0000114 (Haw. Dec. 21, 2018), the Hawaii Supreme Court held that a blanket **deliberative process privilege** "is clearly irreconcilable with the plain language and legislative history" of the UIPA, and that OIP "palpably erred". [1][10] |
| `hi-uipa-confidential-by-law` | Protected by state/federal law or court order | § 92F-13(4) | Records protected "pursuant to state or federal law including an order of any state or federal court". This is the gateway for confidentiality statutes and privileges. [1] |
| `hi-uipa-legislative` | Legislative working papers | § 92F-13(5) | Inchoate and draft working papers of legislative committees, work product, closed investigating-committee records, and legislators' personal files. [1] |
| `hi-uipa-no-deliberative-privilege` | *(Not an exemption — validation hint)* | *Peer News* (2018) | Flag denials that cite a categorical "deliberative process privilege" without an individualized frustration analysis. [10] |

## 6. Appeals and enforcement

| id | Venue | Window | Measured from | Exhaustion? | Notes / citation |
|---|---|---|---|---|---|
| `hi-oip-rfa` | **OIP Request for Assistance (RFA)** | none stated | after 10 business days pass with no or incomplete response | No | Informal. OIP writes to the agency reminding it of its duties. Not used to decide whether a denial was justified (OIP guidance). Model form available. [7] |
| `hi-oip-appeal` | **Appeal to OIP** (administrative review; free, optional) | **1 year** | Receipt of the agency's written denial or partial denial. If there is no written response, the **last day of the agency's response period** under ch. 92F / HAR 2-71. | **No.** OIP review "shall be optional and without prejudice to rights of judicial enforcement" (§ 92F-42(1)). Appealing to OIP does not prejudice a later circuit court suit (§ 92F-15.5(a)). | HAR § 2-73-12(a)(1). Must identify the records and include a copy of the written denial or a statement that the agency failed to respond. OIP may accept appeals without documentation — § 2-73-12(c). Agency response due 10 business days after notice of the appeal. Reconsideration must be requested within 10 business days of the final decision (§ 2-73-3 business-day convention). [1][4] |
| `hi-circuit-court` | **Circuit court action to compel disclosure** | **2 years** | "after the agency denial" | No | § 92F-15(a). De novo review; OIP opinions are precedent unless "palpably erroneous". If OIP upheld the denial, that OIP ruling is reviewed de novo — § 92F-15(b). Agency bears the burden — § 92F-15(c). Expedited docket — § 92F-15(f). Venue: the circuit where the request was made, the record is kept, or the agency is headquartered — § 92F-15(e). The filer must notify OIP in writing at filing — § 92F-15.3. [1] |
| `hi-agency-appeal-of-oip` | Agency appeal of an OIP decision | 30 days | date of OIP decision | — | Agency only. "Palpably erroneous" standard; record review. A requester cannot appeal under § 92F-43; their remedy is § 92F-15. If the agency does not appeal, it cannot later challenge OIP's disclosure decision — § 92F-15(b). [1] |

- **Fee-shifting.** "If the complainant prevails in an action brought under this section, the court **shall** assess against the agency reasonable attorney's fees and all other expenses reasonably incurred in the litigation." — § 92F-15(d). This is **mandatory** for a prevailing requester. [1]
- **Non-response and the 2-year window: UNSETTLED.** For a request that got no answer, the start of the 2-year window is not fixed by statute. The 1996 case note treats non-response as "withholding" [1], and HAR 2-73 uses the end of the response period for OIP appeals [4]. *Custodian:* measure from the response deadline, conservatively, and show a caution.
- **Criminal and immunity provisions:** § 92F-17 (intentional *unlawful* disclosure is a misdemeanor) and § 92F-16 (good-faith immunity). [1]

## 7. State legal holidays

**Statute:** HRS § 8-1 ("set apart and established as state holidays") [5]. Observance: **HRS § 8-2**. "If any of the State's legal holidays fall on Sunday, the following Monday shall be observed as a holiday. If the day falls on Saturday, the preceding Friday shall be observed as a holiday." [5] (verified 2026-11-30)

| Holiday | Rule | Notes |
|---|---|---|
| New Year's Day | Jan 1 | Sat→Fri (may land on Dec 31 of the prior year), Sun→Mon |
| Dr. Martin Luther King, Jr., Day | 3rd Monday in January | |
| Presidents' Day | 3rd Monday in February | |
| **Prince Jonah Kūhiō Kalanianaʻole Day** | **March 26** | Fixed date; Sat→Fri, Sun→Mon |
| **Good Friday** | **Friday preceding Easter Sunday** | Use `easterSunday` − 2. In 2027 it falls on Mar 26, the same day as Kūhiō Day. DHRD lists both on Fri Mar 26, 2027 with **no substitute day** [11]. |
| Memorial Day | last Monday in May | |
| **King Kamehameha I Day** | **June 11** | Fixed date; Sat→Fri, Sun→Mon |
| Independence Day | July 4 | 2026: observed Fri Jul 3; 2027: observed Mon Jul 5 [11] |
| **Statehood Day** | **3rd Friday in August** | |
| Labor Day | 1st Monday in September | |
| Veterans' Day | November 11 | |
| Thanksgiving Day | 4th Thursday in November | The Friday after is **not** a holiday. |
| Christmas Day | December 25 | 2027: observed Fri Dec 24 [11] |
| **General Election Day** | **Even-numbered years only**: the Tuesday after the first Monday in November | § 8-1: "All election days, except primary and special election days, in the county wherein the election is held". The general election is statewide, so it applies to all counties. DHRD cites the Hawaii Constitution art. II, § 8 for the date and lists Tue **Nov 3, 2026** [11]. Constitution text **UNVERIFIED** (not fetched). |
| Proclaimed holidays | Any day proclaimed by the President or the Governor | Ad hoc. |

- **Not state holidays (by statute):**
  - Juneteenth: § 8-32, "is not and shall not be construed to be a state holiday" (L 2021, c 53).
  - Indigenous Peoples' Day: § 8-37 (L 2023, c 152).
  - Discoverers' Day: § 8-1.5.
  - Columbus Day: not listed.
  - Primary and special election days: excluded by § 8-1.
  - Many other commemorative days in §§ 8-3.4 to 8-42 are expressly non-holidays. [5]
- **No recent additions.** The § 8-1 history shows no amendment since L 2001, c 65. [5]
- **Local agencies.** Counties follow the same § 8-1 list for "business day" purposes under HAR 2-71 (definition tied to ch. 8). Individual county calendars are not covered here.

## 8. Submission channels and official portals

There is **no statewide central request portal.** Requests go directly to the agency that maintains the record. **OIP does not accept or forward requests for other agencies' records.** [7]

| Resource | URL | Status (2026-11-30) |
|---|---|---|
| OIP home | https://oip.hawaii.gov/ (canonical content now at https://ags.hawaii.gov/oip/) | HTTP 200 |
| OIP "How to Request a Record" | https://ags.hawaii.gov/oip/how-to-request-a-record/ | HTTP 200 |
| OIP UIPA forms page | https://ags.hawaii.gov/oip/uipa-forms/ | HTTP 200 |
| Model form: Request to Access a Government Record (Apr. 2026) | https://ags.hawaii.gov/oip/files/2014/05/Request-to-Access-a-Government-Record-April-2026.pdf | HTTP 200 |
| Model form: Request for Assistance to OIP (Apr. 2026) | https://ags.hawaii.gov/oip/files/2026/04/Request-for-Assistance-to-OIP-Revised-April-2026.pdf | HTTP 200 |
| HAR 2-71 (HTML) | https://ags.hawaii.gov/oip/uipa-rules/ | HTTP 200 |
| HAR 2-73 (HTML) | https://ags.hawaii.gov/oip/appeal-rules/ | HTTP 200 |
| Proposed HAR 3-200 / 3-201 and hearing notice | https://ags.hawaii.gov/oip/draft-hawaii-administrative-rules-har/ | HTTP 200 |
| OIP contact (appeals, RFAs, OIP's own records) | email `oip@hawaii.gov`; 250 S. Hotel St., Suite 107, Honolulu, HI 96813; tel. (808) 586-1400; fax (808) 586-1412 | from [7][8] |

- **Formal request:** "in written, electronic, or other physical form" — HAR § 2-71-2. It must contain:
  1. contact information;
  2. a reasonable description of the record;
  3. any fee-waiver request, with supporting facts and the requester's identity;
  4. whether the requester wants to inspect or copy, and the preferred delivery means — § 2-71-12(b). [3]
- **Email** is accepted, since "electronic" is a formal-request form. **Informal requests** may be "in any form", including oral or phone, but they have no fixed clock — § 2-71-11. [3]
- **Form not required.** OIP's form says "Use of this form is optional." [7]
- **ID not required.** The model form accepts "Requester's Name **or Alias**". Contact information is required so the agency can respond. [7]
- **Delivery by mail, fax or other means.** Agencies must make "a reasonable effort to transmit the copy of the record in the manner sought by the requester" — § 2-71-18(c). [3]

## 9. Official terminology

- **Request noun:** "record request". The rules use "formal request" and "informal request" (HAR § 2-71-2). OIP says "UIPA request".
- **Official:** No statutory title. OIP materials refer to the "agency". Agencies commonly designate a "UIPA coordinator" or "records custodian" (practice; **UNVERIFIED** as an official title).
- **Agency responses:** "Notice to Requester" (§ 2-71-14; OIP model form name) and "Acknowledgment to Requester" (§ 2-71-13(c)).
- **Denial:** "denial of access" (HRS § 92F-15(a), § 92F-15.5). The rules also use "written denial of access" and "written partial denial of access" (HAR § 2-73-12).
- **Appeal venue:** "Office of Information Practices (OIP)". The OIP head is the "director".

## 10. Practice notes

1. **Use a *formal* written request** with all four § 2-71-12(b) elements. Informal requests have no clock. [3]
2. **Two deadlines: a notice at 10 business days, then disclosure 5 business days after the notice or prepayment.** An extension makes the notice due at 20 business days from receipt. [3]
3. **Answer agency notices within 20 business days.** This covers paying the prepayment and clarifying. Otherwise the request is presumed abandoned. [3]
4. **Ask for the public-interest waiver in the request itself.** State your identity and how you will widely disseminate the information. Under current rules this covers $60 on top of the $30 never charged. A proposed rule would make the waiver 100%. [3][9]
5. **If there is no response by day 10, use OIP's free Request for Assistance first.** For a substantive denial, appeal to OIP within **1 year**, or sue in circuit court within **2 years**. OIP is optional. Attorney fees are mandatory if you win in court. [1][4][7]
6. **Challenge blanket "deliberative process" denials.** *Peer News* (2018) requires an individualized showing under § 92F-13(3). [10]
7. **Police discipline records** (suspension or discharge) become public after the grievance process ends plus 90 days. For other employees, it is 30 calendar days. [1]

## 11. Provider spec

```
lawID: us-hi-uipa
displayName: Hawaii UIPA
citation: HRS ch. 92F; HAR chs. 2-71, 2-73 (proposed renumbering to HAR chs. 3-200, 3-201 — hearing 2026-12-01)
statuteShortName: UIPA
requestNoun: UIPA Record Request          # rules: "formal request"
custodianTitle: Agency UIPA Coordinator    # no statutory title (UNVERIFIED as official)
denialTerm: Denial of Access
jurisdiction: US-HI, "Hawaii", .state      # covers state AND county agencies

responsePeriod: businessDays(10)           # HAR § 2-71-13(a)/(b)(1); day of receipt excluded (HRS § 1-29)
  meaning: production deadline for § 92F-12 / fully-public records; NOTICE deadline otherwise
  follow-on: disclosure due businessDays(5) after notice or after prepayment received (§ 2-71-13(b)(2))
  informal (oral/any form) requests: noFixedDeadline ("reasonably timely") (§ 2-71-11)
  silence: appealable as denial after the response period (HAR § 2-73-12(a)(1)(C)); not a statutory "deemed denial"
  requester abandonment: 20 business days after notice postmark / availability (§ 2-71-16(b))
  personal-record (Part III) requests: businessDays(10) + 20 working-day extension (HRS § 92F-23)

extensionTiers:
  hi-extenuating-ack | Extenuating-circumstances acknowledgment | notice due ≤ 20 business days total | from date agency received request | YES — written acknowledgment within original 10 business days | HAR § 2-71-13(c), § 2-71-15(a)
  hi-incremental | Incremental disclosure (voluminous + extenuating) | each increment ≤ 20 business days | from prior increment or each incremental prepayment | stated in § 2-71-14 notice | HAR § 2-71-15(b)
  hi-personal-record | Part III personal record extension | +20 working days | from end of initial 10 working days | YES — written explanation within initial 10 working days | HRS § 92F-23

appealVenues:
  hi-oip-rfa | OIP Request for Assistance | none | after 10 business days w/o proper response | informal letter to agency | OIP guidance
  hi-oip-appeal | Office of Information Practices (appeal) | 1 year (365 days; UNVERIFIED whether "one year" uses calendar-year anniversary) | receipt of written (partial) denial, or last day of agency response period | optional, free, no exhaustion | HAR § 2-73-12(a)(1); HRS §§ 92F-15.5, 92F-42(1)
  hi-circuit-court | Circuit Court (action to compel) | 2 years | after agency denial (non-response start point UNSETTLED) | de novo; agency burden; mandatory fees to prevailing complainant; notify OIP on filing | HRS §§ 92F-15, 92F-15.3

exemptions:
  hi-uipa-privacy | Clearly unwarranted invasion of personal privacy | HRS § 92F-13(1), § 92F-14 | balancing test
  hi-uipa-privacy-medical | Medical/psychological information | § 92F-14(b)(1) |
  hi-uipa-privacy-criminal-investigation | Criminal investigation information | § 92F-14(b)(2) |
  hi-uipa-privacy-personnel | Personnel files (misconduct carve-out) | § 92F-14(b)(4) | 30 days / 90 days (county police) after final grievance decision
  hi-uipa-privacy-finances | Personal finances | § 92F-14(b)(6) |
  hi-uipa-privacy-social-services | Social-services eligibility | § 92F-14(b)(3) |
  hi-uipa-privacy-licensing | License fitness inquiries | § 92F-14(b)(7) |
  hi-uipa-litigation | Non-discoverable litigation records | § 92F-13(2) |
  hi-uipa-frustration | Frustration of legitimate government function | § 92F-13(3) | individualized; no blanket deliberative privilege (Peer News 2018)
  hi-uipa-confidential-by-law | Protected by state/federal law or court order | § 92F-13(4) |
  hi-uipa-legislative | Legislative working papers | § 92F-13(5) |

submissionMethods: email, mail, fax, inPerson
  portal: none statewide (individual agencies may run their own; not catalogued)
  oral/phone: accepted only as an "informal request" with no fixed deadline (HAR § 2-71-11)

forms:
  hi-oip-request | Request to Access a Government Record (OIP model, Apr. 2026) | not required | https://ags.hawaii.gov/oip/files/2014/05/Request-to-Access-a-Government-Record-April-2026.pdf
  hi-oip-rfa | Request for Assistance to OIP (Apr. 2026) | not required | https://ags.hawaii.gov/oip/files/2026/04/Request-for-Assistance-to-OIP-Revised-April-2026.pdf

validationRules:
  - error:   formal request must be written/electronic (HAR § 2-71-2, § 2-71-12)
  - error:   must include contact information for the requester (§ 2-71-12(b)(1))
  - error:   must reasonably describe the record (name, subject, date, location if known) (§ 2-71-12(b)(2))
  - warning: should state inspect vs. copy and preferred delivery means (§ 2-71-12(b)(4))
  - info:    fee waiver request must include requester identity + facts on dissemination (§ 2-71-12(b)(3), § 2-71-32)
  - info:    alias acceptable; no ID or purpose required (OIP model form)
  - error:   send to the agency that maintains the record; OIP will not forward (OIP guidance)
  - warning: when filing suit, written notice to OIP is required at filing (HRS § 92F-15.3)

holidays:   (HRS § 8-1; observance § 8-2: Sat→preceding Fri, Sun→following Mon, applies to every listed holiday)
  New Year's Day | Jan 1 | Sat→Fri, Sun→Mon | all | § 8-1
  Dr. Martin Luther King, Jr., Day | 3rd Mon Jan | — | all | § 8-1
  Presidents' Day | 3rd Mon Feb | — | all | § 8-1
  Prince Jonah Kuhio Kalanianaole Day | Mar 26 | Sat→Fri, Sun→Mon | all | § 8-1
  Good Friday | Easter − 2 days | — | all | § 8-1
  Memorial Day | last Mon May | — | all | § 8-1
  King Kamehameha I Day | Jun 11 | Sat→Fri, Sun→Mon | all | § 8-1
  Independence Day | Jul 4 | Sat→Fri, Sun→Mon | all | § 8-1
  Statehood Day | 3rd Fri Aug | — | all | § 8-1
  Labor Day | 1st Mon Sep | — | all | § 8-1
  General Election Day | Tue after 1st Mon Nov | — | EVEN years only | § 8-1 (Haw. Const. art. II § 8 per DHRD)
  Veterans' Day | Nov 11 | Sat→Fri, Sun→Mon | all | § 8-1
  Thanksgiving Day | 4th Thu Nov | — | all | § 8-1
  Christmas Day | Dec 25 | Sat→Fri, Sun→Mon | all | § 8-1
  Proclaimed holidays | ad hoc | — | — | § 8-1
  # NOT holidays: Juneteenth (§ 8-32), Indigenous Peoples' Day (§ 8-37), Discoverers'/Columbus Day (§ 8-1.5), primary election day.
  # Coincidence: Kuhio Day and Good Friday both Fri 2027-03-26 — no substitute day (DHRD 2026–2027 list).
```

## 12. Sources

1. HRS ch. 92F (all sections, incl. official case-note annotations), official HRS server: https://data.capitol.hawaii.gov/hrscurrent/Vol02_Ch0046-0115/HRS0092F/ (e.g. `HRS_0092F-0015.htm`). The www.capitol.hawaii.gov mirror returned 403 to scripted fetch; the data.capitol mirror returned 200. (verified 2026-11-30)
2. HRS § 92F-41 and § 92F-42 (OIP within DAGS; OIP powers), in [1].
3. HAR ch. 2-71 (HTML, official OIP page): https://ags.hawaii.gov/oip/uipa-rules/ . Official PDF: https://ags.hawaii.gov/oip/files/2026/04/HAR-2-71-REM.pdf (both HTTP 200, verified 2026-11-30). Supports §§ 2–4, 8.
4. HAR ch. 2-73 (HTML): https://ags.hawaii.gov/oip/appeal-rules/ ; PDF: https://ags.hawaii.gov/oip/wp-content/blogs.dir/11/files/2026/03/Appeals_Rules_HAR_Chapter-2-73ada.pdf (verified 2026-11-30). Supports the OIP appeal window, the computation-of-time rule and reconsideration.
5. HRS §§ 1-29, 1-32 (computation of time), §§ 8-1, 8-1.5, 8-2, 8-32, 8-37 (holidays): https://data.capitol.hawaii.gov/hrscurrent/Vol01_Ch0001-0042F/HRS0001/HRS_0001-0029.htm ; https://data.capitol.hawaii.gov/hrscurrent/Vol01_Ch0001-0042F/HRS0008/HRS_0008-0001.htm ; https://data.capitol.hawaii.gov/hrscurrent/Vol01_Ch0001-0042F/HRS0008/HRS_0008-0002.htm (verified 2026-11-30)
6. HRS § 92-21 (copy costs): https://data.capitol.hawaii.gov/hrscurrent/Vol02_Ch0046-0115/HRS0092/HRS_0092-0021.htm (verified 2026-11-30)
7. OIP, How to Request a Record: https://ags.hawaii.gov/oip/how-to-request-a-record/ ; UIPA forms: https://ags.hawaii.gov/oip/uipa-forms/ ; model forms listed in § 8 (all HTTP 200, verified 2026-11-30)
8. OIP, Draft HAR page and Public Hearing Notice (hearing Dec. 1, 2026): https://ags.hawaii.gov/oip/draft-hawaii-administrative-rules-har/ ; https://ags.hawaii.gov/oip/files/2026/10/Final-Rules-Hearing-Notice-12.01.2026.pdf (verified 2026-11-30)
9. Proposed HAR ch. 3-200 (standard format): https://ags.hawaii.gov/oip/files/2026/09/2.-Repeal-of-Chapter-2-71-and-Adoption-of-Chapter-3-200.pdf ; proposed ch. 3-201: https://ags.hawaii.gov/oip/files/2026/09/5.-Repeal-of-Chapter-2-73-and-Adoption-of-Chapter-3-201.pdf (verified 2026-11-30; **proposed only**)
10. *Peer News LLC v. City & County of Honolulu*, SCAP-16-0000114 (Haw. Dec. 21, 2018), Hawaii Judiciary: https://www.courts.state.hi.us/wp-content/uploads/2018/12/SCAP-16-0000114.pdf (verified 2026-11-30)
11. DHRD, State Holidays 2026 and 2027 (created 01/12/2026): https://dhrd.hawaii.gov/wp-content/uploads/2026/06/State-Holidays-2026-2027.pdf (verified 2026-11-30)
12. Legislative Reference Bureau, 2026 Acts list: https://lrb.hawaii.gov/wp-content/uploads/2026_Acts.pdf . No Act amending ch. 92F found; the "Relating to Records" Act 79 (SB3067) amends ch. 502 (land court), checked at https://data.capitol.hawaii.gov/sessions/session2026/bills/SB3067_CD1_.HTM (verified 2026-11-30)
