#!/usr/bin/env python3
# Builds Custodian/Resources/FederalAgencies.json (v2) from FOIA.gov
# agency_components pages + the curated v1 file + appeal research.
# Mirrors FOIAGovDirectoryMapper.swift. Usage:
#   python3 build.py PAGES_DIR CURATED_JSON APPEALS_JSON OUT_JSON RETRIEVED
import json, glob, os, re, sys

pages_dir, v1_path, appeals_path, out_path, retrieved = sys.argv[1:6]
RETIRED = ("foiaonline.gov", "foiaonline.regulations.gov")
GENERIC_FOIA_GOV = ("https://www.foia.gov/", "https://www.foia.gov")

def text(v):
    if isinstance(v, str):
        v = v.strip()
        return v or None
    return None

def uri(v):
    if isinstance(v, dict):
        return text(v.get("uri"))
    return text(v)

def days(v):
    if isinstance(v, (int, float)):
        return float(v)
    t = text(v)
    if t is None:
        return None
    if t.startswith("<"):
        return 0.5
    try:
        return float(t.replace(",", ""))
    except ValueError:
        return None

def parent_name(agency_name, title):
    if not agency_name or agency_name == title:
        return ""
    if agency_name.startswith("Department of"):
        return "U.S. " + agency_name
    return agency_name

def address(a):
    if not isinstance(a, dict):
        return ""
    lines = [text(a.get(k)) for k in ("address_line1", "address_line2", "address_line3")]
    lines = [l for l in lines if l]
    tail = " ".join(x for x in (text(a.get("administrative_area")), text(a.get("postal_code"))) if x)
    city = ", ".join(x for x in (text(a.get("locality")), tail) if x)
    return "\n".join(lines + ([city] if city else []))

def person_line(p):
    at = p.get("attributes", {})
    def first(v):
        if isinstance(v, list):
            return next((text(x) for x in v if text(x)), None)
        return text(v)
    parts = [text(at.get("title")), first(at.get("email")), first(at.get("phone"))]
    line = " · ".join(x for x in parts if x)
    return line or None

included, comps = {}, []
for f in sorted(glob.glob(os.path.join(pages_dir, "page_*.json"))):
    d = json.load(open(f))
    comps += d["data"]
    for i in d.get("included", []):
        included[(i["type"], i["id"])] = i

def related(rel):
    data = (rel or {}).get("data")
    if data is None:
        return []
    refs = data if isinstance(data, list) else [data]
    return [included[(r["type"], r["id"])] for r in refs if (r["type"], r["id"]) in included]

records = []
agency_abbr = {}
for c in comps:
    at, rel, cid = c["attributes"], c["relationships"], c["id"]
    title = text(at.get("title"))
    if not title or at.get("status") is False:
        continue
    ag = next(iter(related(rel.get("agency"))), None)
    ag_name = text(ag["attributes"].get("name")) if ag else None
    portal = uri(at.get("submission_web")) or ""
    if any(h in portal.lower() for h in RETIRED):
        portal = ""
    emails = at.get("email")
    email = (next((text(e) for e in emails if text(e)), None) if isinstance(emails, list) else text(emails)) or ""
    has_form = isinstance((rel.get("request_form") or {}).get("data"), dict)
    foia_gov = f"https://www.foia.gov/request/agency-component/{cid}/" if has_form else ""
    method = "portal" if (portal or foia_gov) else ("email" if email else "mail")
    rr = at.get("reading_rooms") or []
    r = {
        "name": title,
        "abbreviation": text(at.get("abbreviation")) or "",
        "parentOrganization": parent_name(ag_name, title),
        "submissionEmail": email,
        "portalURL": portal,
        "website": uri(at.get("website")) or "",
        "phone": text(at.get("telephone")) or "",
        "fax": text(at.get("submission_fax")) or "",
        "mailingAddress": address(at.get("submission_address")),
        "preferredSubmissionMethod": method,
        "notes": "",
        "source": f"https://www.foia.gov/agency-search.html?id={cid}&type=component",
        "foiaGovID": cid,
        "foiaGovRequestURL": foia_gov,
        "portalOnly": False,
        "publicLiaison": next((p for p in (person_line(x) for x in related(rel.get("public_liaisons"))) if p), ""),
        "readingRoomURL": next((u for u in (uri(x) for x in rr) if u), "") if isinstance(rr, list) else "",
        "appealContact": "",
        "appealRule": "",
        "regulationCitation": "",
        "processingDataYear": text(at.get("request_data_year")) or "",
    }
    for key, attr in (("medianDaysSimple", "request_data_simple_median_days"),
                      ("medianDaysComplex", "request_data_complex_median_days"),
                      ("medianDaysExpedited", "request_data_expedited_median_days")):
        v = days(at.get(attr))
        if v is not None:
            r[key] = v
    agency_abbr[cid] = text(ag["attributes"].get("abbreviation")) if ag else None
    records.append(r)

# Curated records whose FOIA.gov name differs from the curated one.
MANUAL_MATCHES = {
    "VA Central Office FOIA Service": "573c302d-0fbb-43d1-a233-2cb9d3d090b5",
    "Privacy Office": "058763ca-3db1-4794-a952-e37824dfc9ef",
    "Environmental Protection Agency": "f629547b-3bef-4658-961a-21ad6168218a",
    "National Archives and Records Administration": "e40c0bf7-f95b-4737-93b8-29c091d74d7e",
}

# Curated overlay: matched by FOIA.gov id (field or source URL), else by name.
v1 = json.load(open(v1_path))
by_id = {r["foiaGovID"]: r for r in records}
def norm(s):
    return re.sub(r"[^a-z0-9]", "", s.lower())
unmatched = []
for cur in v1["agencies"]:
    m = re.search(r"id=([0-9a-f-]{36})", cur["source"])
    cur_id = cur.get("foiaGovID") or MANUAL_MATCHES.get(cur["name"]) or (m.group(1) if m else "")
    target = by_id.get(cur_id) if cur_id else None
    if target is None:
        cands = [r for r in records if norm(r["name"]) == norm(cur["name"])
                 and (norm(r["parentOrganization"]) == norm(cur["parentOrganization"])
                      or (not cur["parentOrganization"] and norm(r["parentOrganization"]) in ("", norm(cur["name"]))))]
        if not cands and cur["abbreviation"]:
            cands = [r for r in records if r["abbreviation"] == cur["abbreviation"]
                     and norm(r["parentOrganization"]) == norm(cur["parentOrganization"])]
        target = cands[0] if len(cands) == 1 else None
    if target is None:
        unmatched.append(cur["name"])
        rec = dict(cur)
        for k, v in {"foiaGovID": "", "foiaGovRequestURL": "", "portalOnly": False, "publicLiaison": "",
                     "readingRoomURL": "", "appealContact": "", "appealRule": "", "regulationCitation": "",
                     "processingDataYear": ""}.items():
            rec.setdefault(k, v)
        records.append(rec)
        continue
    # Curated identity and judgment win; FOIA.gov fills the gaps.
    for k in ("name", "parentOrganization", "notes", "preferredSubmissionMethod"):
        target[k] = cur[k]
    for k in ("abbreviation", "submissionEmail", "website", "phone", "fax", "mailingAddress"):
        if cur[k]:
            target[k] = cur[k]
    if cur["portalURL"] and cur["portalURL"].rstrip("/") + "/" not in GENERIC_FOIA_GOV:
        target["portalURL"] = cur["portalURL"]
    elif cur["portalURL"] and not target["portalURL"] and not target["foiaGovRequestURL"]:
        target["portalURL"] = cur["portalURL"]
    target["source"] = cur["source"]

# DHS: portal or FOIA.gov only since January 22, 2026 (90 FR 59945).
for r in records:
    if norm(r["parentOrganization"]) == norm("U.S. Department of Homeland Security"):
        r["portalOnly"] = True
        r["submissionEmail"] = ""
        r["preferredSubmissionMethod"] = "portal"

# Appeal rules by department, with component-level exceptions.
appeals = json.load(open(appeals_path))
appeals = appeals.get("agencies", appeals)
component_appeals = {"IRS": "IRS", "ARMY": "Army", "Army": "Army", "DON": "Navy", "Navy": "Navy",
                     "USN": "Navy", "AF": "USAF", "USAF": "USAF", "DIA": "DIA", "NSA": "NSA", "DISA": "DISA"}
applied = 0
for r in records:
    key = component_appeals.get(r["abbreviation"]) if r["abbreviation"] in component_appeals else None
    if key is None:
        key = agency_abbr.get(r["foiaGovID"]) if r["foiaGovID"] else None
        if key is None and not r["parentOrganization"]:
            key = r["abbreviation"]
    a = appeals.get(key) if key else None
    if a:
        r["regulationCitation"] = a["reg"]
        r["appealRule"] = a["rule"]
        r["appealContact"] = a["contact"]
        applied += 1

# Unique identity: (parent, name).
seen, final = set(), []
for r in sorted(records, key=lambda r: (r["parentOrganization"], r["name"])):
    k = (r["parentOrganization"], r["name"])
    if k in seen:
        continue
    seen.add(k)
    final.append(r)

out = {"version": 2, "retrievedAt": retrieved, "lawID": "us-foia", "agencies": final}
with open(out_path, "w") as f:
    json.dump(out, f, ensure_ascii=False, indent=1)
    f.write("\n")
print("records", len(final), "appeals applied", applied, "v1 unmatched", unmatched)
print("with FOIA.gov form", sum(1 for r in final if r["foiaGovRequestURL"]),
      "portalOnly", sum(1 for r in final if r["portalOnly"]))
