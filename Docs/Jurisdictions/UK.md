# United Kingdom: Freedom of Information Act 2000

Provider: `UnitedKingdomFOIA` (`uk-foia`). Calendar: `UnitedKingdomHolidayProvider`.

Covers public authorities in England, Wales and Northern Ireland and UK-wide bodies (government departments, Parliament, The National Archives, regulators). Scottish public authorities answer under the Freedom of Information (Scotland) Act 2002, which is not modelled; a request to one can be tracked under `other`.

## Sources
- Freedom of Information Act 2000: https://www.legislation.gov.uk/ukpga/2000/36/contents
  - s. 1 (right of access; s. 1(3) clarification), s. 8 (a valid request), s. 9 (fees), s. 10 (time for compliance), s. 17 (refusal notice), s. 45 (code of practice), s. 50 (complaint to the Commissioner), s. 57 (appeal to the Tribunal).
- Section 45 Code of Practice (Cabinet Office, 2018), part 5 (internal reviews): https://www.gov.uk/government/publications/freedom-of-information-code-of-practice
- Information Commissioner's Office, "Time limits for compliance under the Freedom of Information Act (section 10)": https://ico.org.uk/for-organisations/foi/freedom-of-information-and-environmental-information-regulations/time-limits-for-compliance-under-the-freedom-of-information-act-section-10/
- Bank holidays (England and Wales, Scotland, Northern Ireland): https://www.gov.uk/bank-holidays and https://www.gov.uk/bank-holidays.json
- Banking and Financial Dealings Act 1971: https://www.legislation.gov.uk/ukpga/1971/80

## Deadline
- **20 working days.** An authority must comply "promptly and in any event not later than the twentieth working day following the date of receipt" (s. 10(1)).
- **Working day** means "any day other than a Saturday, a Sunday, Christmas Day, Good Friday or a day which is a bank holiday under the Banking and Financial Dealings Act 1971 in any part of the United Kingdom" (s. 10(6)). A Scottish or Northern Irish bank holiday is therefore not a working day for an authority in England: St Andrew's Day (30 November), 2 January, St Patrick's Day, the Battle of the Boyne, and Scotland's own summer bank holiday.
- **Day zero** is the day of receipt; the first working day after it is day 1. A request received on a non-working day is treated as received on the next working day (ICO guidance).
- Two real acknowledgements from 2026 agree with this count, both leaving out St Andrew's Day: received Friday 13 November, due Monday 14 December; received Monday 16 November, due Tuesday 15 December. A third authority gave a date one working day earlier than this count (it counted 30 November); Custodian keeps the later date, so nothing is chased early.

## Extensions and stops
- **Public interest test** (s. 10(3)): the authority may take longer, "reasonable in the circumstances", to weigh the public interest under a qualified exemption, but must say so and name the exemption within the 20 working days (s. 17(1)). The ICO's guidance is that the whole response should take no more than 40 working days. Tier `uk-public-interest`.
- **Clarification** (s. 1(3)) and **fees notice** (s. 9): the clock stops until the requester answers or pays. Record with Stop Clock / `pause_clock`.

## Challenging a refusal
1. **Internal review.** Ask within 40 working days of the response (Code of Practice, 5.3). The authority should answer in 20 working days, 40 at most.
2. **Information Commissioner** (s. 50). Without undue delay; the ICO may decline complaints made more than six weeks after the review.
3. **First-tier Tribunal (Information Rights)** (s. 57): 28 days from the decision notice.

## Holidays
Published list for 2025 through 2028 in `PublishedHolidayTables.unitedKingdom`, including substitute days and Scotland's one-off holiday on 15 June 2026. Other years are computed from the standing rules (`UnitedKingdomHolidayProvider.ruleBased`), which a test holds to the published years; a one-off holiday proclaimed for a later year has to be added to the table.

## Not modelled
- Freedom of Information (Scotland) Act 2002 (20 working days, Scottish bank holidays only, review then the Scottish Information Commissioner).
- Environmental Information Regulations 2004 (20 working days, extendable to 40 for complex and voluminous requests).
- Subject access requests under the UK GDPR (one calendar month).
