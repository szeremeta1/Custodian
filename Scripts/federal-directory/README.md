# Federal agency directory

`Custodian/Resources/FederalAgencies.json` is built, not hand-edited:

1. `./fetch.sh /tmp/foia-pages` downloads FOIA.gov's public agency list
   (needs a free api.data.gov key in `~/.config/custodian/foia-gov-api-key`).
2. `python3 build.py /tmp/foia-pages ../../Custodian/Resources/FederalAgencies.json appeals.json ../../Custodian/Resources/FederalAgencies.json YYYY-MM-DD`
   (pages, curated input, appeal rules, output, retrieval date)
   lays the curated records already in the file over FOIA.gov's data and
   adds each agency's appeal rule from `appeals.json`.

Curated values (names, portals, notes, preferred method) always win over
FOIA.gov's, because some of its links are stale (several still point at
FOIAonline, retired in 2023). `FOIAGovDirectoryMapper.swift` applies the
same rules when a user refreshes from Settings → Agencies; keep the two in
step. `appeals.json` records each agency's appeal deadline in its own
regulation's words, with sources; Custodian still counts the statutory
90-day floor.
