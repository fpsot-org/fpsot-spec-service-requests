# SPDX-License-Identifier: Apache-2.0
"""Checks the example files of the FPSOT service requests specification.

Usage: python3 -I examples/check-examples.py [ROOT]

ROOT is the repository root, by default the parent of this folder. The check reads
model/service-requests.yaml with its imports, profiles/, vocabularies/, registry/events/,
openapi/open311-facade.yaml and examples/. It needs the Python standard library and PyYAML
(examples/requirements.txt).

It runs three kinds of checks, and reports every failure with the rule it breaks.

- Schema checks: each file against its class of the LinkML model, through a small reader of the
  parts of LinkML that the model uses (class attributes, required slots, ranges, types, patterns,
  enumerations, lists and closed classes). It is not a LinkML validator; examples/test-examples.sh
  also runs linkml-validate when it is installed. Events are checked against the JSON Schemas of
  their types, and the Open311 fixtures against the schemas of the OpenAPI description, with a
  small reader of the keywords that they use. The concept schemes in vocabularies/ must hold the
  same codes as the enumerations of the model.
- Integrity: no file names MD5 or SHA-1; links and telephone numbers in the examples are synthetic,
  apart from the texts of law that the profiles cite; no file stores a device id.
- Structural checks of the rules: the core profile holds no value of a law, and every other
  profile cites its sources; categories take every legal value from their profiles; an emergency
  or a redirect category creates no request; requests have a public id apart from their reference;
  each issue has a request, whose receipt opens it; issues move only along the moves of SRQ-041,
  have one owner from their opening, carry the stale and overdue flags when they apply, judged on a
  last act derived from the records, close with one reason of the closed list and with the proof
  that the reason needs (SRQ-044), and notify each reporter and follower of each closure; a
  completed closure is verified and closed by staff, and never follows a visit or a work order that
  found nothing; a merge keeps every request and moves each one with a record; a transfer never
  starts a clock again; every clock starts at the first request and is met at its stop event; a
  referral closes its issue at once; a handed-off issue stays in progress and closes when its record
  ends, and passes no confidential source; a contest reopens its issue, or links an issue that the
  contester reported; suspensions lie within their operation and name their notices, and the due
  date counts the suspended time; the expected date says what it is; open data and the facade hold
  only the whitelist, with one location per issue, generalized by category to the least distance
  of its method, and never hold a private category, reporter data, a street number or a reference;
  a media address is a moderated rendition; the facade maps each state to open or closed, gives the
  closure reason in status_notes, takes no key from a query and accepts jurisdiction_id on every
  read; statistics count every open issue, and the open data counts what it withholds; a claims
  page is on the domain of the body; events name their actor and hold no personal value; the
  English and French features match.
"""
import glob
import json
import math
import os
import re
import sys
import urllib.parse
from datetime import datetime, timedelta, timezone

import yaml

BUILTIN = {"string", "integer", "boolean", "uri", "date", "datetime", "double", "float"}
URI = re.compile(r"^(https?://|mailto:|tel:)\S+$")
CROCKFORD = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
CHECK_SYMBOLS = CROCKFORD + "*~$=U"
REFERENCE = re.compile(r"^[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z*~$=U]$")
UUID4 = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")
WEAK_DIGEST = re.compile(r"(?i)(md5|sha-?1)(?![0-9])")
DEVICE = re.compile(r'"(device_id|deviceId|account_id|accountId)"\s*:')
SYNTHETIC_HOST = re.compile(r"(^|\.)(example\.(org|com|net)|[a-z0-9-]+\.example)$")
# The namespace of Open311, which the discovery document names. The hosts of the texts of law that the
# fixtures may name come from the sources of the profiles, never from this script (SRQ-012).
OPEN311_HOST = "wiki.open311.org"

# Moves between issue states (SRQ-041). None is the opening of an issue.
MOVES = {None: {"submitted"},
         "submitted": {"triaged", "assigned", "closed"},
         "triaged": {"assigned", "on-hold", "closed"},
         "assigned": {"scheduled", "in-progress", "on-hold", "closed"},
         "scheduled": {"assigned", "in-progress", "on-hold", "closed"},
         "in-progress": {"assigned", "scheduled", "on-hold", "closed"},
         "on-hold": {"triaged", "assigned", "scheduled", "in-progress", "closed"},
         "closed": {"triaged"}}
# What a reporter sees (SRQ-049).
LABELS = {"submitted": "received", "triaged": "received", "assigned": "in-progress", "in-progress": "in-progress",
          "scheduled": "scheduled", "on-hold": "on-hold", "closed": "closed"}
START_EVENTS = {"first-request-received"}
STOP_EVENTS = {"closed-completed", "first-inspection", "handed-off"}
LEVELS = ["exact", "segment", "area", "none"]
NOTE_FREE = {"completed"}
# Channels where an agent keys in the request for a caller (SRQ-039).
ASSISTED = {"assisted-digital", "counter", "telephone", "paper"}
# Handoffs whose record continues the work of the issue (SRQ-057).
CONTINUING = {"case", "application", "booking", "inspection"}
# The refresh values of an open-data export that has no period (SRQ-084, INT-092).
APERIODIC_REFRESH = {"as-needed", "irregular", "not-planned"}
# An ISO 8601 duration under DAT-020, as the data types model writes it.
ISO_DURATION = re.compile(r"P(?:[0-9]+W|(?=[0-9]|T[0-9])(?:[0-9]+Y)?(?:[0-9]+M)?(?:[0-9]+D)?"
                          r"(?:T(?=[0-9])(?:[0-9]+H)?(?:[0-9]+M)?(?:[0-9]+S)?)?)")
# The fields that never appear in a public output (SRQ-080, SRQ-105, SRQ-106).
FORBIDDEN_OPEN311 = {"email", "phone", "first_name", "last_name", "device_id", "account_id", "address_id", "zipcode",
                     "token"}
# Values of a law that only a jurisdiction profile may hold (SRQ-012).
LAW_KEYS = ("sources", "jurisdiction", "calendars", "emergencyContacts", "shortCodes", "claimsRoutes", "referralRules",
            "languages", "languageRules", "confidentialSourceBases", "retentionRules", "generalizationMethods",
            "openDataMappings", "queryLimits", "rules")
CORE_DEFAULTS = {"anonymity": "allowed", "generalizationMethod": "segment-midpoint-45m", "generalizationMinDistanceMeters": 20,
                 "publishText": False,
                 "publishMedia": False, "confidentialSourceWhenEnforcement": True, "referralStrength": "should",
                 "duplicateAction": "warn", "queryLimits": {"maxDays": 90, "maxResults": 1000}}

failures = []


def fail(where, message, rule):
    failures.append(f"FAIL: {where}: {message} ({rule})")


def load(path):
    with open(path, encoding="utf-8") as f:
        if path.endswith((".yaml", ".yml")):
            return yaml.safe_load(f)
        return json.load(f)


def instant(s):
    return datetime.strptime(s[:19], "%Y-%m-%dT%H:%M:%S").replace(tzinfo=timezone.utc)


def duration(iso):
    """An ISO 8601 duration of days, hours and minutes (DAT-020), as a timedelta; None for months or years."""
    m = re.fullmatch(r"P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?", iso or "")
    if not m or not any(m.groups()):
        return None
    w, d, h, mi, s = (int(g or 0) for g in m.groups())
    return timedelta(weeks=w, days=d, hours=h, minutes=mi, seconds=s)


def distance_m(a, b):
    """The distance in meters between two points [longitude, latitude], on a sphere."""
    lon1, lat1, lon2, lat2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    h = math.sin((lat2 - lat1) / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin((lon2 - lon1) / 2) ** 2
    return 2 * 6371008.8 * math.asin(math.sqrt(h))


def reference_ok(ref):
    m = re.fullmatch(r"([0-9A-HJKMNP-TV-Z]{4})-([0-9A-HJKMNP-TV-Z]{4})-(.)", ref or "")
    if not m:
        return False
    v = 0
    for ch in m.group(1) + m.group(2):
        v = v * 32 + CROCKFORD.index(ch)
    return CHECK_SYMBOLS[v % 37] == m.group(3)


class Model:
    """The parts of a LinkML schema that the check reads."""

    def __init__(self, path):
        self.types, self.classes, self.enums = {}, {}, {}
        self.seen = set()
        self._read(path)

    def _read(self, path):
        path = os.path.normpath(path)
        if path in self.seen:
            return
        self.seen.add(path)
        schema = load(path)
        for imp in schema.get("imports") or []:
            if not imp.startswith("linkml:"):
                # LinkML resolves an import against the folder of the schema that imports it.
                self._read(os.path.join(os.path.dirname(path), imp + ".yaml"))
        for key, store in (("types", self.types), ("classes", self.classes), ("enums", self.enums)):
            for name, spec in (schema.get(key) or {}).items():
                if name in store:
                    old, new = dict(store[name] or {}), dict(spec or {})
                    old.pop("description", None)
                    new.pop("description", None)
                    if old != new:
                        fail(path, f"{name} is defined twice, in this schema and in an import", "SRQ-005")
                store.setdefault(name, spec)

    def attrs(self, cls):
        chain, c = [], cls
        while c:
            chain.append(c)
            c = self.classes[c].get("is_a")
        merged = {}
        for c in reversed(chain):
            for name, slot in (self.classes[c].get("attributes") or {}).items():
                merged[name] = dict(slot or {})
            for name, usage in (self.classes[c].get("slot_usage") or {}).items():
                merged.setdefault(name, {}).update(usage or {})
        return merged

    def identifier(self, cls):
        for slot in self.attrs(cls).values():
            if slot.get("identifier"):
                return slot
        return None

    def base(self, rng):
        patterns = []
        while rng not in BUILTIN:
            t = self.types[rng]
            if t.get("pattern"):
                patterns.append(t["pattern"])
            rng = t["typeof"]
        return rng, patterns

    def check(self, obj, cls, where, rule, path="$"):
        spec = self.classes[cls]
        if spec.get("class_uri") == "linkml:Any":
            return
        if not isinstance(obj, dict):
            fail(where, f"{path} must be an object of class {cls}", rule)
            return
        attrs = self.attrs(cls)
        for key in obj:
            if key not in attrs and not spec.get("extra_slots"):
                fail(where, f"{path}.{key} is not a slot of {cls}", rule)
        for name, slot in attrs.items():
            if name not in obj:
                if slot.get("required") or slot.get("identifier"):
                    fail(where, f"{path}.{name} is required in {cls}", rule)
                continue
            value = obj[name]
            if slot.get("multivalued"):
                if not isinstance(value, list) or not value:
                    fail(where, f"{path}.{name} must be a list with at least one item", rule)
                    continue
                for i, item in enumerate(value):
                    self.value(item, slot, where, rule, f"{path}.{name}[{i}]")
            else:
                self.value(value, slot, where, rule, f"{path}.{name}")

    def value(self, v, slot, where, rule, path):
        rng = slot.get("range", "string")
        if rng in self.enums:
            if v not in (self.enums[rng].get("permissible_values") or {}):
                fail(where, f"{path} has {v!r}, which is not a value of {rng}", rule)
            return
        if rng in self.classes:
            ident = self.identifier(rng)
            if slot.get("inlined") or slot.get("inlined_as_list") or ident is None:
                self.check(v, rng, where, rule, path)
            else:
                self.value(v, ident, where, rule, path)
            return
        base, patterns = self.base(rng)
        if slot.get("pattern"):
            patterns.append(slot["pattern"])
        ok = {"integer": isinstance(v, int) and not isinstance(v, bool),
              "boolean": isinstance(v, bool),
              "double": isinstance(v, (int, float)) and not isinstance(v, bool),
              "uri": isinstance(v, str) and bool(URI.match(v))}.get(base, isinstance(v, str))
        if not ok:
            fail(where, f"{path} has {v!r}, which is not a {rng}", rule)
            return
        for p in patterns:
            if isinstance(v, str) and not re.search(p, v):
                fail(where, f"{path} has {v!r}, which does not match the pattern of {rng}", rule)
        for key, cmp in (("minimum_value", lambda a, b: a < b), ("maximum_value", lambda a, b: a > b)):
            limit = slot.get(key, (self.types.get(rng) or {}).get(key))
            if limit is not None and cmp(v, limit):
                fail(where, f"{path} is out of the range of {rng}", rule)


def json_schema_check(value, schema, where, path, rule, defs=None):
    """The keywords that the event schemas and the OpenAPI description use."""
    if "$ref" in schema:
        schema = defs[schema["$ref"].rsplit("/", 1)[-1]]
    t = schema.get("type")
    kinds = {"object": dict, "string": str, "array": list, "boolean": bool, "integer": int, "number": (int, float)}
    if t in kinds and (not isinstance(value, kinds[t]) or (t in ("integer", "number") and isinstance(value, bool))):
        fail(where, f"{path} must be of type {t}", rule)
        return
    if "enum" in schema and value not in schema["enum"]:
        fail(where, f"{path} has {value!r}, which the schema does not allow", rule)
    if "pattern" in schema and isinstance(value, str) and not re.search(schema["pattern"], value):
        fail(where, f"{path} does not match the pattern of the schema", rule)
    if isinstance(value, str) and len(value) > schema.get("maxLength", len(value)):
        fail(where, f"{path} is longer than the schema allows", rule)
    if t == "array":
        if len(value) > schema.get("maxItems", len(value)) or len(value) < schema.get("minItems", 0):
            fail(where, f"{path} has {len(value)} items, which the schema does not allow", rule)
        for i, item in enumerate(value):
            json_schema_check(item, schema.get("items") or {}, where, f"{path}[{i}]", rule, defs)
    if t == "object":
        for k in schema.get("required") or []:
            if k not in value:
                fail(where, f"{path}.{k} is required by the schema", rule)
        for k, v in value.items():
            if k in (schema.get("properties") or {}):
                json_schema_check(v, schema["properties"][k], where, f"{path}.{k}", rule, defs)
            elif schema.get("additionalProperties") is False:
                fail(where, f"{path}.{k} is not allowed by the schema", rule)


# ---------------------------------------------------------------------------------------------
# Profiles and concept schemes


def check_profile(model, p, where):
    model.check(p, "ServiceRequestProfile", where, "SRQ-010")
    code = p.get("code")
    ids = {s.get("id") for s in p.get("sources") or []}
    if code == "core":
        # The core profile holds no value of a law (SRQ-012, SRQ-014).
        for key in LAW_KEYS:
            if p.get(key):
                fail(where, f"the core profile holds {key}, a value of a law", "SRQ-012, SRQ-014")
        if (p.get("defaults") or {}) != CORE_DEFAULTS:
            fail(where, "the defaults of core are not those of SRQ-014", "SRQ-014")
        return
    if p.get("defaults"):
        fail(where, "only the core profile sets defaults", "SRQ-014")
    if not p.get("jurisdiction"):
        fail(where, "a jurisdiction profile names its jurisdiction", "SRQ-010")
    if not ids:
        fail(where, "a jurisdiction profile lists its sources", "SRQ-010")
    for s in p.get("sources") or []:
        if s.get("verification") == "read" and not s.get("date"):
            fail(where, f"source {s.get('id')} is read, so it states the date of the text in force", "SRQ-010")

    def cites(sids, what):
        if not sids:
            fail(where, f"{what} cites no source", "SRQ-011")
        for sid in sids or []:
            if sid not in ids:
                fail(where, f"{what} cites {sid}, which is not a source of the profile", "SRQ-011")

    for key in ("shortCodes", "claimsRoutes", "referralRules", "languageRules", "retentionRules", "generalizationMethods",
                "rules"):
        for r in p.get(key) or []:
            cites(r.get("sourceIds"), f"{key} {r.get('code')}")
    for key in ("emergencyContacts", "confidentialSourceBases", "openDataMappings", "languages"):
        for r in p.get(key) or []:
            cites([r.get("sourceId")], f"{key} {r.get('code') or r.get('field') or r.get('language')}")


def check_profiles(model, root):
    profiles = {}
    for path in sorted(glob.glob(os.path.join(root, "profiles", "*.yaml"))):
        p = load(path)
        check_profile(model, p, os.path.relpath(path, root))
        profiles[p.get("code")] = p
    if "core" not in profiles:
        fail("profiles", "the core profile is missing", "SRQ-014")
    return profiles


def check_vocabularies(model, root):
    labels = {}
    for path in sorted(glob.glob(os.path.join(root, "vocabularies", "*.jsonld"))):
        where = os.path.relpath(path, root)
        # Each release is Turtle, its source, and JSON-LD and CSV generated from it (VOC-050 to VOC-052).
        for ext in (".ttl", ".csv"):
            if not os.path.exists(path[:-len(".jsonld")] + ext):
                fail(where, f"has no {ext} file of the same release", "VOC-050, VOC-052")
        graph = load(path).get("@graph") or []
        scheme = [g for g in graph if g.get("@type") == "skos:ConceptScheme"]
        if len(scheme) != 1:
            fail(where, "holds one concept scheme", "VOC-001")
            continue
        notes = scheme[0].get("skos:scopeNote") or []
        notes = notes if isinstance(notes, list) else [notes]
        if sorted(n.get("@language") for n in notes if "minor" in n.get("@value", "") or "mineure" in n.get("@value", "")) != ["en", "fr"]:
            fail(where, "does not say whether a minor release can add concepts", "VOC-037")
        sid = scheme[0]["@id"]
        codes = []
        for g in graph:
            if g.get("@type") != "skos:Concept":
                continue
            code = g.get("skos:notation")
            codes.append(code)
            if g.get("@id") != f"{sid}/concepts/{code}":
                fail(where, f"concept {code} has the URI {g.get('@id')}", "VOC-003")
            pref = {x.get("@language"): x.get("@value") for x in g.get("skos:prefLabel") or []}
            if sorted(pref) != ["en", "fr"]:
                fail(where, f"concept {code} has no label in English and in French", "VOC-010")
            labels.setdefault(sid.rsplit("/", 1)[-1], {})[code] = pref
        enums = [n for n, e in model.enums.items() if sid in (e.get("see_also") or [])]
        if len(enums) != 1:
            fail(where, "no enumeration of the model names this scheme in see_also", "VOC-061")
            continue
        values = list((model.enums[enums[0]].get("permissible_values") or {}).keys())
        if sorted(values) != sorted(codes):
            fail(where, f"the enumeration {enums[0]} does not hold the codes of the scheme", "VOC-060, VOC-062")
    return labels


# ---------------------------------------------------------------------------------------------
# One example


class Ctx:
    def __init__(self, where, folder, doc, profiles, labels):
        self.where, self.folder, self.doc, self.profiles, self.labels = where, folder, doc, profiles, labels
        self.cats = {c["code"]: c for c in doc.get("categories") or []}
        self.reqs = {r["id"]: r for r in doc.get("requests") or []}
        self.issues = {i["id"]: i for i in doc.get("issues") or []}
        self.merges = {m["id"]: m for m in doc.get("merges") or []}
        self.transfers = {t["id"]: t for t in doc.get("transfers") or []}
        self.referrals = {r["id"]: r for r in doc.get("referrals") or []}
        self.attempts = {a["id"]: a for a in doc.get("attempts") or []}
        self.contests = {c["id"]: c for c in doc.get("contests") or []}
        self.followers = {f["id"]: f for f in doc.get("followers") or []}
        self.reporters = {r["id"]: r for r in doc.get("reporters") or []}
        self.media = {m["id"]: m for m in doc.get("media") or []}
        self.notices = doc.get("notices") or []
        self.operations = {o["id"]: o for o in doc.get("operations") or []}
        self.exported = instant(doc.get("exportedAt", "2026-01-01T00:00:00Z"))

    def cat_profiles(self, cat):
        out = []
        for ref in (cat or {}).get("profiles") or []:
            p = self.profiles.get(ref.get("code"))
            if p is None or p.get("version") != ref.get("version"):
                fail(self.where, f"category {cat.get('code')} names the profile {ref.get('code')} {ref.get('version')}, which does not exist", "SRQ-010")
                continue
            out.append(p)
        return out

    def items(self, cat, key):
        return [x for p in self.cat_profiles(cat) for x in p.get(key) or []]

    def requests_of(self, issue_id):
        """The requests that belong to the issue now, or that a merge moved away from it."""
        return [r for r in self.reqs.values() if r.get("issueId") == issue_id
                or any(m.get("fromIssueId") == issue_id for m in r.get("issueHistory") or [])]

    def language(self, cat):
        langs = self.items(cat, "languages")
        return langs[0]["language"] if langs else "en"


def check_categories(c):
    for code, cat in c.cats.items():
        w = f"{c.where}: category {code}"
        if "core" not in [r.get("code") for r in cat.get("profiles") or []]:
            fail(w, "names core among its profiles", "SRQ-014")
        if cat.get("status") == "active":
            # A category waits for the values of a law that it needs (SRQ-013).
            if cat.get("emergencyRedirect") and not c.items(cat, "emergencyContacts"):
                fail(w, "is active and flagged emergencyRedirect, but no profile gives an emergency number", "SRQ-013, SRQ-024")
            if cat.get("damageClaimRelevant"):
                routes = {r.get("code") for r in c.items(cat, "claimsRoutes")}
                if cat.get("claimsRoute") not in routes:
                    fail(w, "is active and flagged damageClaimRelevant, but names no claims route of its profiles", "SRQ-013, SRQ-025")
                # The route is a page of the body, on its own domain; the examples publish the scheme of
                # each body on that domain (SRQ-020), so its host is the domain of the body.
                url = cat.get("claimsRouteUrl")
                body = urllib.parse.urlparse(cat.get("scheme", "")).hostname
                if not url:
                    fail(w, "is active and flagged damageClaimRelevant, but names no page of the body for its claims route", "SRQ-013, SRQ-025")
                elif urllib.parse.urlparse(url).hostname != body:
                    fail(w, f"gives a claims route on {urllib.parse.urlparse(url).hostname}, which is not a domain of the body", "SRQ-025, APP-086")
            for t in cat.get("targets") or []:
                if t.get("calendar") and t["calendar"] not in {k.get("code") for k in c.items(cat, "calendars")}:
                    fail(w, f"target {t.get('code')} counts on the calendar {t['calendar']}, which no profile holds", "SRQ-013, SRQ-060")
        if cat.get("anonymity") != "allowed" and not cat.get("anonymityReason"):
            fail(w, "asks for a contact or an account and does not say why", "SRQ-072")
        if cat.get("redirectOnly") and not cat.get("redirectMessage"):
            fail(w, "is redirectOnly with no redirect message", "SRQ-026")
        if cat.get("tiedToDwelling") and cat.get("publicationLevel") == "exact":
            fail(w, "is tied to a dwelling, so its publication level is segment or less precise", "SRQ-081")
        orders = [a.get("order") for a in cat.get("attributes") or []]
        if len(orders) != len(set(orders)):
            fail(w, "gives two questions the same order", "SRQ-022")
        for a in cat.get("attributes") or []:
            if a.get("datatype") in ("singlevaluelist", "multivaluelist") and not a.get("values"):
                fail(w, f"question {a.get('code')} is a list with no values", "SRQ-022")
        for t in cat.get("targets") or []:
            if t.get("startEvent") not in START_EVENTS or t.get("stopEvent") not in STOP_EVENTS:
                fail(w, f"target {t.get('code')} has a start or stop event outside SRQ-060", "SRQ-060")


def check_requests(c):
    seen_public = {}
    for r in c.reqs.values():
        w = f"{c.where}: request {r['id']}"
        cat = c.cats.get(r.get("categoryCode"))
        if cat is None or cat.get("version") != r.get("categoryVersion"):
            fail(w, f"names the category {r.get('categoryCode')} {r.get('categoryVersion')}, which the example does not declare", "SRQ-030")
            continue
        if cat.get("emergencyRedirect"):
            fail(w, f"belongs to the category {cat['code']}, flagged emergencyRedirect: such a category creates no request", "SRQ-024")
        if cat.get("redirectOnly"):
            fail(w, f"belongs to the category {cat['code']}, flagged redirectOnly: such a category creates no request", "SRQ-026")
        if cat.get("status") != "active":
            fail(w, f"arrived in the category {cat['code']}, which is not active", "SRQ-021")
        if not UUID4.match(r.get("publicId", "")):
            fail(w, "its public id is not a random version 4 UUID", "SRQ-033")
        if r.get("publicId") == r.get("reference") or r.get("publicId") in seen_public:
            fail(w, "its public id is its reference, or the id of another request", "SRQ-033")
        seen_public[r.get("publicId")] = r["id"]
        if not reference_ok(r.get("reference")):
            fail(w, f"its reference {r.get('reference')} has a wrong check character", "APP-045, SRQ-033")
        if r.get("issueId") not in c.issues:
            fail(w, "belongs to no issue of the example", "SRQ-035")
        loc = r.get("location") or {}
        if not any(loc.get(k) for k in ("point", "address", "addressId", "asset")):
            fail(w, "records no location of the condition", "SRQ-034")
        if r.get("description") and not r.get("descriptionModeration"):
            fail(w, "holds a description with no moderation state", "SRQ-082")
        cl = r.get("classification") or {}
        if cl.get("by") == "automated" and not cl.get("confirmedBy"):
            fail(w, "took an automated category that no person confirmed", "SRQ-028")
        if r.get("reporterId") and r["reporterId"] not in c.reporters:
            fail(w, "names a reporter record that the example does not hold", "SRQ-070")
        if cat.get("anonymity") != "allowed" and not r.get("reporterId"):
            fail(w, f"has no reporter, while the category {cat['code']} asks for a contact", "SRQ-072")
        if cat.get("enforcementCapable") and r.get("reporterId") in c.reporters \
                and not c.reporters[r["reporterId"]].get("confidentialSource"):
            fail(w, "its reporter is not a confidential source, in a category flagged enforcementCapable", "SRQ-073")
        langs = {x.get("language") for x in c.items(cat, "languages")}
        if langs and r.get("language") not in langs:
            fail(w, f"its language {r.get('language')} is not a language of its profiles", "SRQ-093")
        # A reporter served in a language other than the first rests on a language rule (SRQ-093).
        rep = c.reporters.get(r.get("reporterId")) or {}
        if langs and rep and rep.get("language") != c.language(cat):
            rules = {x.get("code") for x in c.items(cat, "languageRules")}
            if rep.get("languageBasis") not in rules:
                fail(w, f"its reporter is served in {rep.get('language')}, not the first language {c.language(cat)} of its profiles, "
                        "and names no language rule of those profiles as its basis", "SRQ-093")
        for m in r.get("issueHistory") or []:
            if (m.get("actor") or {}).get("role") != "staff":
                fail(w, "moved to another issue by an actor who is not a person of the staff", "SRQ-037")
            if m.get("mergeId") and m["mergeId"] not in c.merges:
                fail(w, "names a merge that the example does not hold", "SRQ-037")


def check_issue(c, i):
    w = f"{c.where}: issue {i['id']}"
    cat = c.cats.get(i.get("categoryCode")) or {}
    hist = i.get("stateHistory") or []
    if not UUID4.match(i.get("publicId", "")):
        fail(w, "its public id is not a random version 4 UUID", "SRQ-033")
    prev = None
    for h in hist:
        if h.get("state") not in MOVES.get(prev, set()):
            fail(w, f"moves from {prev} to {h.get('state')}, which SRQ-041 does not allow", "SRQ-041")
        if h.get("state") == "closed" and not h.get("closureReason"):
            fail(w, f"closes at {h.get('at')} with no closure reason", "SRQ-042")
        sub = h.get("subState")
        if sub:
            if "refer" in sub:
                fail(w, f"shows the sub-state {sub}: a referral closes the issue and never stands as a state", "SRQ-040, SRQ-054")
            if sub not in {s.get("code") for s in cat.get("subStates") or [] if s.get("state") == h.get("state")}:
                fail(w, f"uses the sub-state {sub}, which its category does not define under {h.get('state')}", "SRQ-040")
        prev = h.get("state")
    if hist and hist[-1].get("state") != i.get("state"):
        fail(w, "its state is not the last state of its history", "SRQ-041")
    if any(instant(b["at"]) < instant(a["at"]) for a, b in zip(hist, hist[1:])):
        fail(w, "its history is not in order", "SRQ-041")
    # One owner at all times while open (SRQ-052): from the opening, with no gap, and the last entry.
    owners = i.get("ownerHistory") or []
    if i.get("state") != "closed" and not i.get("owner"):
        fail(w, "is open and has no owner", "SRQ-052")
    if owners and hist and instant(owners[0]["at"]) > instant(hist[0]["at"]):
        fail(w, f"has no owner from {hist[0]['at']} to {owners[0]['at']}", "SRQ-052")
    if any(instant(b["at"]) < instant(a["at"]) for a, b in zip(owners, owners[1:])):
        fail(w, "its owner history is not in order", "SRQ-052")
    if i.get("state") != "closed" and owners and i.get("owner") != owners[-1].get("owner"):
        fail(w, "its owner is not the last entry of its owner history", "SRQ-052")
    # Each issue has a request, and the first of them opens it (SRQ-035).
    reqs = c.requests_of(i["id"])
    current = [r for r in c.reqs.values() if r.get("issueId") == i["id"]]
    if not reqs:
        fail(w, "has no request", "SRQ-035")
    else:
        first = min(instant(r["receivedAt"]) for r in reqs)
        referred_in = any(r.get("source") == "partner-body" for r in reqs)
        if instant(i["firstReceivedAt"]) > first or (not referred_in and instant(i["firstReceivedAt"]) != first):
            fail(w, "its first received instant is not the receipt of its first request", "SRQ-035")
    # Closures (SRQ-042 to SRQ-047).
    closures = i.get("closures") or []
    closing = [h for h in hist if h.get("state") == "closed"]
    if len(closing) != len(closures):
        fail(w, "does not keep one closure for each move to closed", "SRQ-042, SRQ-047")
    for h, cl in zip(closing, closures):
        if h.get("closureReason") != cl.get("reason") or h.get("at") != cl.get("at"):
            fail(w, "a closure does not match its move to closed", "SRQ-042")
    for n, cl in enumerate(closures):
        reason = cl.get("reason")
        cw = f"{w}: closure {cl.get('at')}"
        if instant(cl["at"]) < instant(i["firstReceivedAt"]):
            fail(cw, "comes before the first request of the issue", "SRQ-042")
        if reason not in NOTE_FREE and not cl.get("publicNote"):
            fail(cw, f"closes as {reason} with no public note for the reporters", "SRQ-043")
        before = [a for a in c.attempts.values() if a.get("issueId") == i["id"] and instant(a["at"]) <= instant(cl["at"])]
        move = next((h for h in hist if h.get("state") == "closed" and h.get("at") == cl.get("at")), {})
        if reason == "completed":
            v = cl.get("verification")
            if not v:
                fail(cw, "closes as completed with no verification record", "SRQ-044")
            else:
                if (v.get("verifiedBy") or {}).get("role") != "staff":
                    fail(cw, "is verified by an actor who is not a person of the staff", "SRQ-044")
                method = v.get("method")
                need = {"inspection": "attemptId", "work-order-completion": "workOrder", "photo": "mediaId",
                        "handoff-outcome": "handoffRecordId"}.get(method)
                if need and not v.get(need):
                    fail(cw, f"verifies by {method} and names no {need}", "SRQ-044")
                if method == "crew-report" and not (v.get("attemptId") or v.get("workOrder")):
                    fail(cw, "verifies by crew-report and names no visit and no work order", "SRQ-044")
                if v.get("workOrder"):
                    if not v.get("workOrderOutcome") or not v.get("workOrderResult"):
                        fail(cw, "names a work order with no outcome of the outside system", "SRQ-044")
                    elif v["workOrderResult"] != "found":
                        fail(cw, f"rests on a work order whose outcome means {v['workOrderResult']}", "SRQ-044")
                a = c.attempts.get(v.get("attemptId"))
                if v.get("attemptId") and (a is None or a.get("issueId") != i["id"] or a.get("result") != "found"):
                    fail(cw, "closes as completed on a visit that found nothing or had no access", "SRQ-044")
                if v.get("mediaId") and v["mediaId"] not in c.media:
                    fail(cw, "names a photo that the example does not hold", "SRQ-044")
                if method == "handoff-outcome" and not any(
                        h.get("id") == v.get("handoffRecordId") and h.get("endedAt") and instant(h["endedAt"]) <= instant(cl["at"])
                        for h in i.get("handoffs") or []):
                    fail(cw, "verifies by handoff-outcome and names no ended handoff of the issue", "SRQ-044, SRQ-057")
            if (move.get("actor") or {}).get("role") != "staff":
                fail(cw, "closes as completed by an actor who is not a person of the staff", "SRQ-044, SRQ-028")
            # The latest visit before the closure found the condition, whatever the method (SRQ-044).
            if before and max(before, key=lambda a: a["at"]).get("result") != "found":
                fail(cw, "closes as completed while its last visit found nothing or had no access", "SRQ-044")
        if reason == "withdrawn-by-reporter":
            if any(not r.get("withdrawnAt") or instant(r["withdrawnAt"]) > instant(cl["at"])
                   or (r.get("withdrawnBy") or {}).get("role") != "reporter" for r in current):
                fail(cw, "closes as withdrawn-by-reporter, while a request of the issue was not withdrawn by its reporter", "SRQ-044")
            if any(f.get("issueId") == i["id"] and instant(f["since"]) <= instant(cl["at"])
                   and (not f.get("endedAt") or instant(f["endedAt"]) > instant(cl["at"])) for f in c.followers.values()):
                fail(cw, "closes as withdrawn-by-reporter, while a follower still follows the issue", "SRQ-044")
        if reason == "entered-in-error":
            keyed = all(r.get("source") == "internal-patrol" or r.get("channel") in ASSISTED for r in current)
            acked = any(n.get("issueId") == i["id"] and n.get("kind") == "acknowledgment" for n in c.notices)
            if not keyed or acked:
                fail(cw, "closes as entered-in-error an issue that a member of the public reported or that was acknowledged", "SRQ-044")
        if reason == "not-actionable":
            photo = any(m.get("issueId") == i["id"] and not m.get("requestId") and instant(m["createdAt"]) <= instant(cl["at"])
                        for m in c.media.values())
            if not any(a.get("result") == "found" for a in before) and not photo:
                fail(cw, "closes as not-actionable with no visit that found the condition and no photo of the staff", "SRQ-044")
        if reason in ("not-responsible", "no-further-action"):
            subs = {x.get("code") for x in c.items(cat, "closureSubReasons") if x.get("reason") == reason}
            if cl.get("subReason") not in subs:
                fail(cw, f"closes as {reason} with no sub-reason of its profiles", "SRQ-044")
        if reason == "unable-to-locate":
            atts = [c.attempts.get(x) for x in cl.get("attemptIds") or []]
            if not atts or any(a is None or a.get("issueId") != i["id"] or a.get("result") not in ("not-found", "no-access")
                               or instant(a["at"]) > instant(cl["at"]) for a in atts):
                fail(cw, "closes as unable-to-locate with no recorded attempt that found nothing", "SRQ-045")
        if reason == "duplicate":
            m = c.merges.get(cl.get("mergeId"))
            if not cl.get("duplicateOfIssueId") or m is None or m.get("absorbedIssueId") != i["id"] \
                    or m.get("survivingIssueId") != cl.get("duplicateOfIssueId"):
                fail(cw, "closes as duplicate with no merge into its surviving issue", "SRQ-037, SRQ-046")
        if reason == "referred-externally":
            rf = c.referrals.get(cl.get("referralId"))
            if rf is None or rf.get("issueId") != i["id"]:
                fail(cw, "closes as referred-externally and names no referral", "SRQ-046, SRQ-054")
        if cl.get("reopenedAt") and not cl.get("reopenReason"):
            fail(cw, "was reopened with no reason", "SRQ-047")
        # Each reporter and each follower hears of each closure (SRQ-046, SRQ-091).
        told = {(x.get("recipientId"), x.get("closureReason")) for x in c.notices
                if x.get("issueId") == i["id"] and x.get("kind") in ("closure", "merged")
                and instant(x["sentAt"]) >= instant(cl["at"])}
        people = {r.get("reporterId") for r in reqs if r.get("reporterId")}
        people |= {f.get("reporterId") for f in c.followers.values() if f.get("issueId") == i["id"]
                   and instant(f["since"]) <= instant(cl["at"]) and not f.get("endedAt")}
        for p in sorted(people):
            if (p, reason) not in told:
                fail(cw, f"closes as {reason} and never tells the reporter or follower {p}", "SRQ-046, SRQ-091")
    if i.get("state") == "closed" and not closures:
        fail(w, "is closed with no closure record", "SRQ-042")
    check_clocks(c, i, cat)
    check_flags(c, i, cat)
    if i.get("expectedAt"):
        kind = i.get("expectedKind")
        if kind == "planned" and i.get("plannedAt") != i["expectedAt"]:
            fail(w, "says that its expected date is planned, and it is not the planned date", "SRQ-063")
        if kind == "target":
            # The main target stops at closed-completed, or is the only target of its category; of several
            # that stop at closed-completed, the one whose due date comes first (SRQ-063).
            targets = cat.get("targets") or []
            main = [t.get("code") for t in targets if t.get("stopEvent") == "closed-completed"]
            if not main and len(targets) == 1:
                main = [targets[0].get("code")]
            due = sorted(k.get("dueAt") for k in i.get("clocks") or [] if k.get("targetCode") in main and k.get("dueAt"))
            if not due or i["expectedAt"] != due[0]:
                fail(w, "says that its expected date is a target, and it is not the due date of its main target", "SRQ-063")
        if not kind:
            fail(w, "gives an expected date and does not say whether it is a target or a planned date", "SRQ-063")
    decisions = {d["id"]: d for d in c.doc.get("disclosureDecisions") or []}
    for h in i.get("handoffs") or []:
        if h.get("kind") == "work-order" and not h.get("externalId"):
            fail(w, "hands off a work order with no identifier of the outside system", "SRQ-038")
        if h.get("kind") != "work-order" and not h.get("id"):
            fail(w, f"hands off a {h.get('kind')} with no id", "SRQ-038")
        # A confidential source never travels with a handoff, unless a confidentiality order or a
        # decision to disclose covers it (SRQ-077).
        if cat.get("enforcementCapable") and h.get("reporterPassed"):
            dd = decisions.get(h.get("disclosureDecisionId")) or {}
            ordered = h.get("confidentialityOrderId") and h.get("kind") == "case"
            decided = dd.get("outcome") in ("disclosed", "partly-disclosed") and instant(dd["decidedAt"]) <= instant(h["at"])
            if not (ordered or decided):
                fail(w, "passes the reporter record of a confidential source with no confidentiality order and no disclosure decision", "SRQ-077")
        # A handed-off issue stays in progress while the record runs, and closes when it ends (SRQ-057).
        if h.get("kind") in CONTINUING and i.get("state") != "closed":
            if h.get("endedAt") and instant(h["endedAt"]) <= c.exported:
                fail(w, f"its handoff {h['kind']} ended at {h['endedAt']}, and the issue is still open", "SRQ-057")
            elif not h.get("endedAt") and i.get("state") != "in-progress":
                fail(w, f"has an open handoff {h['kind']} and is not in-progress", "SRQ-057")
        if h.get("endedAt") and not h.get("outcome"):
            fail(w, f"its handoff {h.get('kind')} ended with no outcome", "SRQ-057")
    rules = {r.get("code"): r for r in c.items(cat, "retentionRules")}
    for part in (i.get("retention") or {}).get("parts") or []:
        rule = rules.get(part.get("ruleCode"))
        if rule is None or rule.get("part") != part.get("part"):
            fail(w, f"keeps its {part.get('part')} under {part.get('ruleCode')}, which no profile of its category sets for that part", "SRQ-076")


def check_clocks(c, i, cat):
    w = f"{c.where}: issue {i['id']}"
    targets = {t["code"]: t for t in cat.get("targets") or []}
    clocks = {k.get("targetCode"): k for k in i.get("clocks") or []}
    if sorted(clocks) != sorted(targets):
        fail(w, "does not keep one clock for each target of its category", "SRQ-061")
    transfers = [t for t in c.transfers.values() if t.get("issueId") == i["id"]]
    for code, k in clocks.items():
        t = targets.get(code)
        if t is None:
            continue
        kw = f"{w}: clock {code}"
        changes = (k.get("history") or {}).get("changes") or []
        starts = [ch for ch in changes if ch.get("change") == "started"]
        # Every clock starts at the first request of the issue (SRQ-060, SRQ-061).
        if instant(k["startedAt"]) != instant(i["firstReceivedAt"]):
            fail(kw, f"starts at {k.get('startedAt')}, not at the first request of {i['firstReceivedAt']}", "SRQ-061")
        if k.get("metAt"):
            met = instant(k["metAt"])
            stop = t.get("stopEvent")
            atts = sorted(instant(a["at"]) for a in c.attempts.values() if a.get("issueId") == i["id"])
            hands = sorted(instant(h["at"]) for h in i.get("handoffs") or [] if h.get("kind") in CONTINUING)
            ok = {"closed-completed": any(cl.get("reason") == "completed" and instant(cl["at"]) == met for cl in i.get("closures") or []),
                  "first-inspection": bool(atts) and atts[0] == met,
                  "handed-off": bool(hands) and hands[0] == met}.get(stop, False)
            if not ok:
                fail(kw, f"is met at {k['metAt']}, which is not the instant of its stop event", "SRQ-061")
            if any(cl.get("contestId") and instant(cl["at"]) == met for cl in i.get("closures") or []):
                fail(kw, "is met at a closure that a contest reopened", "SRQ-048, SRQ-064")
        if len(starts) != 1 or starts[0].get("at") != k.get("startedAt"):
            fail(kw, "starts more than once, or not at its start instant", "SRQ-061")
        for tr in transfers:
            if instant(k["startedAt"]) >= instant(tr["at"]) or any(instant(s["at"]) >= instant(tr["at"]) for s in starts):
                fail(kw, f"starts again at or after the transfer of {tr['at']}: a transfer never restarts a clock", "SRQ-053, SRQ-061")
        susp = k.get("suspensions") or []
        total = timedelta()
        for s in susp:
            op = c.operations.get(s.get("operationId"))
            if op is None:
                fail(kw, "is suspended for an operation that the example does not declare", "SRQ-062")
            else:
                # A suspension lies within its operation, for one of its categories (SRQ-062).
                if i.get("categoryCode") not in (op.get("categoryCodes") or []):
                    fail(kw, f"is suspended for an operation that does not cover the category {i.get('categoryCode')}", "SRQ-062")
                s_end = instant(s["endedAt"]) if s.get("endedAt") else c.exported
                op_end = instant(op["endedAt"]) if op.get("endedAt") else c.exported
                if instant(s["startedAt"]) < instant(op["declaredAt"]) or s_end > op_end:
                    fail(kw, "has a suspension that lies outside the period of its operation", "SRQ-062")
            for nid in s.get("noticeIds") or []:
                if not any(x.get("id") == nid and x.get("kind") == "suspension" for x in c.notices):
                    fail(kw, f"names the notice {nid}, which is not a notice of suspension of the example", "SRQ-062")
            kinds = [(ch.get("change"), ch.get("at")) for ch in changes]
            if ("suspended", s.get("startedAt")) not in kinds or (s.get("endedAt") and ("resumed", s["endedAt"]) not in kinds
                                                                and ("stopped", s["endedAt"]) not in kinds):
                fail(kw, "has a suspension that its clock history does not show", "SRQ-062")
            end = instant(s["endedAt"]) if s.get("endedAt") else c.exported
            total += end - instant(s["startedAt"])
        if [ch for ch in changes if ch.get("change") == "suspended"] and not susp:
            fail(kw, "stops for a while with no suspension on record", "SRQ-062")
        period = duration(t.get("target"))
        if k.get("dueAt") and period is not None and not t.get("calendar"):
            want = instant(k["startedAt"]) + period + total
            if instant(k["dueAt"]) != want:
                fail(kw, f"is due at {k['dueAt']}, while its period and its suspended time give {want:%Y-%m-%dT%H:%M:%SZ}", "SRQ-062")


def check_flags(c, i, cat):
    w = f"{c.where}: issue {i['id']}"
    # The last act is derived: a move, a visit, a handoff or a progress report of a handoff. A change
    # of owner or a note alone is not an act (SRQ-055).
    acts = [h["at"] for h in i.get("stateHistory") or []]
    acts += [a["at"] for a in c.attempts.values() if a.get("issueId") == i["id"]]
    for h in i.get("handoffs") or []:
        acts += [h["at"]] + [x["at"] for x in h.get("progressHistory") or []]
    last = max(acts, key=instant) if acts else None
    if last and instant(i["lastActAt"]) != instant(last):
        fail(w, f"its lastActAt {i['lastActAt']} is not the instant of its last act, {last}", "SRQ-055")
    if i.get("state") == "closed":
        return
    open_flags = {f.get("kind") for f in i.get("flags") or [] if not f.get("clearedAt")}
    stale = duration(cat.get("staleAfter"))
    if stale is not None and last and c.exported - instant(last) > stale and "stale" not in open_flags:
        fail(w, f"had no act since {last}, past the staleAfter of its category, and carries no stale flag", "SRQ-055")
    for k in i.get("clocks") or []:
        for s in k.get("suspensions") or []:
            op = c.operations.get(s.get("operationId")) or {}
            if not s.get("endedAt") and op.get("endedAt") and instant(op["endedAt"]) < c.exported and "stale" not in open_flags:
                fail(w, "stays suspended after its operation ended, and carries no stale flag", "SRQ-055")
    late = [k for k in i.get("clocks") or [] if k.get("dueAt") and not k.get("metAt") and instant(k["dueAt"]) < c.exported]
    if late and "overdue" not in open_flags:
        fail(w, "is past the due date of a target and carries no overdue flag", "SRQ-055")


def check_merges(c):
    for m in c.merges.values():
        w = f"{c.where}: merge {m['id']}"
        if m.get("survivingIssueId") not in c.issues or m.get("absorbedIssueId") not in c.issues:
            fail(w, "names an issue that the example does not hold: a merge deletes nothing", "SRQ-037")
            continue
        if (m.get("actor") or {}).get("role") != "staff":
            fail(w, "was decided by an actor who is not a person of the staff", "SRQ-037")
        for rid in m.get("movedRequestIds") or []:
            r = c.reqs.get(rid)
            if r is None:
                fail(w, f"moved the request {rid}, which the example no longer holds: a merge deletes no request", "SRQ-037")
                continue
            if not any(x.get("mergeId") == m["id"] for x in r.get("issueHistory") or []):
                fail(w, f"moved the request {rid} with no move on its record", "SRQ-037")
            if r.get("reporterId") and not any(f.get("reporterId") == r["reporterId"] and f.get("issueId") == m["survivingIssueId"]
                                               for f in c.followers.values()):
                fail(w, f"leaves the reporter of {rid} out of the followers of the surviving issue", "SRQ-037")
        absorbed = c.issues[m["absorbedIssueId"]]
        if not any(cl.get("reason") == "duplicate" and cl.get("mergeId") == m["id"] for cl in absorbed.get("closures") or []):
            fail(w, "does not close the absorbed issue as duplicate", "SRQ-037, SRQ-046")


def check_transfers_and_referrals(c):
    for t in c.transfers.values():
        w = f"{c.where}: transfer {t['id']}"
        i = c.issues.get(t.get("issueId"))
        if i is None:
            fail(w, "names an issue that the example does not hold", "SRQ-053")
            continue
        if not any(o.get("transferId") == t["id"] for o in i.get("ownerHistory") or []):
            fail(w, "is not an entry of the owner history of its issue", "SRQ-052, SRQ-053")
        closed_at = [h["at"] for h in i.get("stateHistory") or [] if h.get("state") == "closed"]
        if any(instant(x) == instant(t["at"]) for x in closed_at):
            fail(w, "closes its issue: a transfer keeps the issue open", "SRQ-053")
    for rf in c.referrals.values():
        w = f"{c.where}: referral {rf['id']}"
        i = c.issues.get(rf.get("issueId"))
        if i is None:
            fail(w, "names an issue that the example does not hold", "SRQ-054")
            continue
        if not any(cl.get("reason") == "referred-externally" and cl.get("referralId") == rf["id"] and cl.get("at") == rf.get("at")
                   for cl in i.get("closures") or []):
            fail(w, "leaves its issue open, or closes it at another instant: a referral closes the issue at once", "SRQ-054")


def check_others(c):
    for a in c.attempts.values():
        if a.get("issueId") not in c.issues:
            fail(f"{c.where}: attempt {a['id']}", "names an issue that the example does not hold", "SRQ-045")
    for k in c.contests.values():
        w = f"{c.where}: contest {k['id']}"
        i = c.issues.get(k.get("issueId")) or {}
        cl = [x for x in i.get("closures") or [] if x.get("at") == k.get("closureAt")]
        cat = c.cats.get(i.get("categoryCode")) or {}
        if not cl or cl[0].get("reason") != "completed":
            fail(w, "contests a closure that is not a closure as completed", "SRQ-048")
        window = duration(cat.get("contestWindow"))
        if window is not None and instant(k["contestedAt"]) > instant(k["closureAt"]) + window:
            fail(w, "comes after the contest window of the category", "SRQ-048")
        if k.get("result") == "linked-issue":
            # A linked issue is another condition, which the reporter who contests reports anew.
            who = (c.reqs.get(k.get("requestId")) or {}).get("reporterId")
            if k.get("linkedIssueId") not in c.issues or not who or not any(
                    r.get("issueId") == k["linkedIssueId"] and r.get("reporterId") == who
                    and instant(r["receivedAt"]) >= instant(k["contestedAt"]) for r in c.reqs.values()):
                fail(w, "names a linked issue with no request of the reporter who contests", "SRQ-048")
        if k.get("result") == "reopened" and not (cl and cl[0].get("reopenedAt") and cl[0].get("contestId") == k["id"]):
            fail(w, "says that it reopened the issue, and the closure was not reopened by this contest", "SRQ-048")
    for f in c.followers.values():
        w = f"{c.where}: follower {f['id']}"
        if f.get("reporterId") not in c.reporters or f.get("issueId") not in c.issues:
            fail(w, "names a reporter record or an issue that the example does not hold", "SRQ-036")
        if instant(f["consentAt"]) > instant(f["since"]):
            fail(w, "follows before giving consent", "SRQ-036")
    for d in c.doc.get("disclosureDecisions") or []:
        w = f"{c.where}: disclosure decision {d['id']}"
        rec = c.reporters.get(d.get("reporterId"))
        if rec is None:
            fail(w, "names a reporter record that the example does not hold", "SRQ-073")
            continue
        cats = {c.cats.get(r.get("categoryCode"), {}).get("code"): c.cats.get(r.get("categoryCode"))
                for r in c.reqs.values() if r.get("reporterId") == d["reporterId"]}
        bases = {b.get("code") for cat in cats.values() if cat for b in c.items(cat, "confidentialSourceBases")}
        if d.get("legalBasis") not in bases:
            fail(w, f"rests on {d.get('legalBasis')}, which no profile of the category gives as a basis", "SRQ-073")
        if (d.get("decidedBy") or {}).get("role") != "staff":
            fail(w, "was decided by an actor who is not a person of the staff", "SRQ-073")
    for m in c.media.values():
        w = f"{c.where}: media item {m['id']}"
        for r in m.get("renditions") or []:
            if not r.get("metadataStripped"):
                fail(w, f"has a public rendition {r.get('id')} with its metadata", "SRQ-083")
        if m.get("moderation") == "published" and not any(x.get("state") == "published" and (x.get("actor") or {}).get("role") == "staff"
                                                          for x in m.get("moderationHistory") or []):
            fail(w, "is published with no approval of a person", "SRQ-082")
    for n in c.notices:
        w = f"{c.where}: notice {n['id']}"
        if n.get("recipientId") not in c.reporters:
            fail(w, "goes to a reporter record that the example does not hold", "SRQ-092")
        if n.get("kind") in ("closure", "merged") and not n.get("closureReason"):
            fail(w, "tells of a closure and gives no reason", "SRQ-091")
        i = c.issues.get(n.get("issueId")) or {}
        cat = c.cats.get(i.get("categoryCode")) or {}
        if n.get("kind") == "acknowledgment" and cat.get("damageClaimRelevant") and not n.get("includesClaimsNote"):
            fail(w, "acknowledges a request of a category flagged damageClaimRelevant with no claims note", "SRQ-025, SRQ-090")
    for x in c.doc.get("intakeRedirects") or []:
        w = f"{c.where}: intake redirect {x['id']}"
        cat = c.cats.get(x.get("categoryCode")) or {}
        if x.get("kind") == "emergency":
            if not cat.get("emergencyRedirect"):
                fail(w, "redirects to the emergency number for a category not flagged emergencyRedirect", "SRQ-024")
            if x.get("shownContact") not in {e.get("number") for e in c.items(cat, "emergencyContacts")}:
                fail(w, "shows a number that is not the emergency number of the profiles of the category", "SRQ-024")
        elif not cat.get("redirectOnly"):
            fail(w, "redirects for a category not flagged redirectOnly", "SRQ-026")
    for p in c.doc.get("statusProjections") or []:
        w = f"{c.where}: status projection of {p.get('requestId')}"
        r = c.reqs.get(p.get("requestId"))
        if r is None:
            fail(w, "names a request that the example does not hold", "SRQ-049")
            continue
        i = c.issues.get(r["issueId"]) or {}
        if p.get("label") != LABELS.get(i.get("state")):
            fail(w, f"shows {p.get('label')} for the state {i.get('state')}", "SRQ-049")
        if i.get("state") == "closed" and p.get("closureReason") != ((i.get("closures") or [{}])[-1]).get("reason"):
            fail(w, "shows closed without the closure reason of its issue", "SRQ-049")


def points_of(c, issue_id):
    pts = []
    i = c.issues.get(issue_id) or {}
    for loc in [i.get("location")] + [r.get("location") for r in c.requests_of(issue_id)]:
        if loc and loc.get("point"):
            pts.append([round(x, 6) for x in loc["point"]["coordinates"][:2]])
    return pts


def methods(c, cat):
    return {m.get("code") for m in c.items(cat, "generalizationMethods")} | {c.profiles.get("core", {}).get("defaults", {}).get("generalizationMethod")}


def min_distance(c, cat, code=None):
    """The least distance of a method of the profiles of the category, or of the method of core."""
    mine = {m.get("code"): m.get("minDistanceMeters") for m in c.items(cat, "generalizationMethods")}
    core = c.profiles.get("core", {}).get("defaults", {})
    if code in mine:
        return mine[code]
    if mine:
        return next(iter(mine.values()))
    return core.get("generalizationMinDistanceMeters")


def check_public_point(c, w, cat, issue, point, level, method, exact_message):
    """A public point follows the level of its category (SRQ-081)."""
    pt = [round(x, 6) for x in point[:2]]
    given = points_of(c, issue.get("id"))
    if level == "exact":
        # At the level exact, the point is the location that staff placed for the issue, such as the
        # position of an asset, never a point that a reporter gave as it came.
        loc = issue.get("location") or {}
        placed = [round(x, 6) for x in ((loc.get("point") or {}).get("coordinates") or [])[:2]]
        if loc.get("precision") not in ("asset", "staff-placed") or pt != placed:
            fail(w, "publishes at the level exact a point that is not the location that staff placed for the issue", "SRQ-081")
        return
    if pt in given:
        fail(w, exact_message, "SRQ-081")
        return
    least = min_distance(c, cat, method)
    if given and least:
        near = min(distance_m(pt, g) for g in given)
        if near < least:
            fail(w, f"gives a point {near:.0f} m from a point given, closer than the {least} m of its method", "SRQ-081")


def check_open_data(c, root):
    rows = c.doc.get("openData") or []
    if not rows:
        return
    # The export declares its license, its refresh and its generalization method (SRQ-084).
    decl = c.doc.get("openDataExport")
    if not decl:
        fail(f"{c.where}: open data", "publishes rows with no declaration of its license, its refresh and its generalization method", "SRQ-084")
    else:
        refresh = decl.get("refresh") or ""
        if refresh not in APERIODIC_REFRESH and not ISO_DURATION.fullmatch(refresh):
            fail(f"{c.where}: open data", f"declares the refresh {refresh!r}, neither a duration nor as-needed, irregular or not-planned", "SRQ-084")
    by_public = {r.get("publicId"): r for r in c.reqs.values()}
    points = {}
    for o in rows:
        w = f"{c.where}: open-data row {o.get('publicId')}"
        r = by_public.get(o.get("publicId"))
        if r is None:
            fail(w, "names a request that the example does not hold, or a reference instead of a public id", "SRQ-033, SRQ-084")
            continue
        cat = c.cats.get(r["categoryCode"]) or {}
        i = c.issues.get(r["issueId"]) or {}
        if cat.get("visibility") != "public":
            fail(w, f"publishes a request of the {cat.get('visibility')} category {cat.get('code')}", "SRQ-080")
        if o.get("issuePublicId") != i.get("publicId"):
            fail(w, "does not give the public id of the issue of the request", "SRQ-084")
        lvl = o.get("publicationLevel")
        if LEVELS.index(lvl) < LEVELS.index(cat.get("publicationLevel", "exact")):
            fail(w, f"publishes at the level {lvl}, more precise than the level {cat.get('publicationLevel')} of its category", "SRQ-081")
        if lvl == "none" and o.get("location"):
            fail(w, "publishes a location at the level none", "SRQ-081")
        elif o.get("location"):
            check_public_point(c, w, cat, i, o["location"]["coordinates"], lvl, o.get("generalizationMethod"),
                               "publishes the exact point that the reporter gave: the location is not generalized")
            points.setdefault(o.get("issuePublicId"), set()).add(tuple(round(x, 6) for x in o["location"]["coordinates"][:2]))
            if lvl != "exact" and o.get("generalizationMethod") not in methods(c, cat):
                fail(w, f"names the method {o.get('generalizationMethod')}, which neither its profiles nor core give", "SRQ-081")
        if o.get("state") != i.get("state"):
            fail(w, "shows another state than its issue", "SRQ-084")
        last = (i.get("closures") or [{}])[-1]
        if i.get("state") == "closed" and o.get("closureReason") != last.get("reason"):
            fail(w, "shows a closed issue without its closure reason", "SRQ-080")
    for issue, pts in points.items():
        if len(pts) > 1:
            fail(f"{c.where}: open data", f"publishes two points for the issue {issue}: one issue has one public location", "SRQ-081")
    published = {o.get("publicId") for o in rows}
    withheld = {}
    for r in c.reqs.values():
        cat = c.cats.get(r["categoryCode"]) or {}
        if cat.get("visibility") == "public" and r.get("publicId") not in published:
            fail(f"{c.where}: open data", f"leaves out the request {r['publicId']}, whose category is public", "SRQ-084, SRQ-065")
        if cat.get("visibility") != "public":
            withheld[cat.get("code")] = withheld.get(cat.get("code"), 0) + 1
    counts = {x.get("categoryCode"): x.get("requests") for x in c.doc.get("withheldCounts") or []}
    for code, n in sorted(withheld.items()):
        if counts.get(code) != n:
            fail(f"{c.where}: open data", f"withholds {n} requests of the category {code} and does not publish their count", "SRQ-084")
    for s in c.doc.get("statistics") or []:
        w = f"{c.where}: statistics of {s.get('categoryCode')}"
        if s.get("excludesOpen") is not False:
            fail(w, "leave out open issues", "SRQ-065")
        open_issues = [i for i in c.issues.values() if i.get("categoryCode") == s.get("categoryCode") and i.get("state") != "closed"]
        if s.get("openAtEnd") != len(open_issues):
            fail(w, f"count {s.get('openAtEnd')} open issues, while the example holds {len(open_issues)}", "SRQ-065")
    # Each GeoJSON file of the example is named after the code of the standard that a profile maps
    # the export to (SRQ-084); the code itself is data of the profile.
    for geo in sorted(glob.glob(os.path.join(root, "examples", c.folder, "*.geojson"))):
        name = os.path.basename(geo)
        standard = name[:-len(".geojson")]
        fc = load(geo)
        maps = [m for p in c.profiles.values() for m in p.get("openDataMappings") or [] if m.get("standard") == standard]
        if not maps:
            fail(f"{c.folder}/{name}", f"no profile maps the standard {standard}", "SRQ-084")
            continue
        point_fields = {m["field"] for m in maps if m["fromField"] == "location"}
        fields = {m["field"] for m in maps} - point_fields
        rows_by_id = {o.get("publicId"): o for o in rows}
        for n, f in enumerate(fc.get("features") or []):
            w = f"{c.folder}/{name}: feature {n}"
            props = f.get("properties") or {}
            if set(props) != fields:
                fail(w, f"holds the fields {sorted(props)}, not those of the mapping of the profile", "SRQ-084")
            o = rows_by_id.get(props.get("ID"))
            if o is None:
                fail(w, "names no row of the open-data export", "SRQ-084")
            elif f.get("geometry") != o.get("location"):
                fail(w, "places the request elsewhere than the generalized location of the export", "SRQ-081, SRQ-084")


# ---------------------------------------------------------------------------------------------
# The Open311 facade


def check_open311(c, root, api):
    folder = os.path.join(root, "examples", c.folder, "open311")
    if not os.path.isdir(folder):
        return
    defs = api["components"]["schemas"]
    rel = lambda p: os.path.relpath(p, root)
    for path in sorted(glob.glob(os.path.join(folder, "**", "*.json"), recursive=True)):
        if DEVICE.search(open(path, encoding="utf-8").read()):
            fail(rel(path), "holds a device id or an account id", "SRQ-105")
    query_of = lambda name: load(os.path.join(folder, name)) if os.path.exists(os.path.join(folder, name)) else {}
    # No key in a query: the facade takes api_key in the body of a POST only (SRQ-102, API-091).
    for path in sorted(glob.glob(os.path.join(folder, "*.query.json"))):
        if "api_key" in load(path):
            fail(rel(path), "passes api_key in a query", "SRQ-102, API-091")
    public = {k: v for k, v in c.cats.items() if v.get("status") == "active" and v.get("visibility") == "public"
              and not v.get("emergencyRedirect") and not v.get("redirectOnly")}
    some = next(iter(c.cats.values()), {})
    lang = (query_of("services.query.json").get("locale") or c.language(some))[:2]
    path = os.path.join(folder, "discovery.json")
    if os.path.exists(path):
        d = load(path)
        json_schema_check(d, defs["Discovery"], rel(path), "$", "SRQ-101", defs)
        if not any("application/json" in e.get("formats", []) for e in d.get("endpoints") or []):
            fail(rel(path), "offers no JSON endpoint", "SRQ-100")
    path = os.path.join(folder, "services.json")
    if os.path.exists(path):
        s = load(path)
        json_schema_check(s, {"type": "array", "items": {"$ref": "#/components/schemas/Service"}}, rel(path), "$", "SRQ-103", defs)
        codes = [x.get("service_code") for x in s]
        if sorted(codes) != sorted(public):
            fail(rel(path), f"lists {sorted(codes)}, not the active public categories {sorted(public)}", "SRQ-103")
        for x in s:
            cat = c.cats.get(x.get("service_code")) or {}
            if not cat:
                continue
            if x.get("service_name") != cat["label"].get(lang):
                fail(rel(path), f"names {x.get('service_code')} {x.get('service_name')!r}, not its label in {lang}", "SRQ-103")
            if x.get("metadata") != bool(cat.get("attributes")):
                fail(rel(path), f"gives {x.get('service_code')} a metadata flag that does not match its questions", "SRQ-103")
    for path in sorted(glob.glob(os.path.join(folder, "services", "*.json"))):
        s = load(path)
        json_schema_check(s, defs["ServiceDefinition"], rel(path), "$", "SRQ-104", defs)
        cat = c.cats.get(s.get("service_code")) or {}
        mine = {a["code"]: a for a in cat.get("attributes") or []}
        for a in s.get("attributes") or []:
            q = mine.get(a.get("code"))
            if q is None:
                fail(rel(path), f"serves the attribute {a.get('code')}, which is no question of the category", "SRQ-104")
                continue
            for k in ("variable", "datatype", "required", "order"):
                if a.get(k) != q.get(k):
                    fail(rel(path), f"serves {k} of {a.get('code')} as {a.get(k)!r}, not as the question says", "SRQ-104")
            if [v.get("key") for v in a.get("values") or []] != [v.get("key") for v in q.get("values") or []]:
                fail(rel(path), f"serves other values for {a.get('code')}", "SRQ-104")
        if sorted(mine) != sorted(a.get("code") for a in s.get("attributes") or []):
            fail(rel(path), "does not serve one attribute per question", "SRQ-104")
    by_public = {r.get("publicId"): r for r in c.reqs.values()}
    by_ref = {r.get("reference") for r in c.reqs.values()}
    path = os.path.join(folder, "post-response.json")
    if os.path.exists(path):
        p = load(path)
        json_schema_check(p, {"type": "array", "minItems": 1, "maxItems": 1, "items": {"$ref": "#/components/schemas/PostResponse"}},
                          rel(path), "$", "SRQ-105", defs)
        for x in p:
            sid = x.get("service_request_id")
            if sid in by_ref or REFERENCE.match(str(sid)):
                fail(rel(path), "gives the reference as service_request_id", "SRQ-033, SRQ-105")
            elif sid not in by_public:
                fail(rel(path), "gives a service_request_id that is the public id of no request", "SRQ-105")
            elif not by_public[sid].get("clientId"):
                fail(rel(path), "answers a POST whose request records no client application", "SRQ-105")
    form = os.path.join(folder, "post-request.form")
    if os.path.exists(form):
        params = dict(urllib.parse.parse_qsl(open(form, encoding="utf-8").read().strip()))
        posted = [r for r in c.reqs.values() if r.get("clientId")]
        for r in posted:
            if r.get("reporterId") and params.get("email") and c.reporters.get(r["reporterId"], {}).get("email") != params["email"]:
                fail(c.where, "keeps the email of the POST anywhere but the reporter record", "SRQ-070, SRQ-105")
            if params.get("description") and r.get("description") != params["description"]:
                fail(c.where, "does not keep the description of the POST as written", "SRQ-105")
    path = os.path.join(folder, "requests.json")
    if os.path.exists(path):
        q = query_of("requests.query.json")
        lang = (q.get("locale") or c.language(some))[:2]
        lst = load(path)
        json_schema_check(lst, {"type": "array", "items": {"$ref": "#/components/schemas/Request"}}, rel(path), "$", "SRQ-106", defs)
        limits = dict(CORE_DEFAULTS["queryLimits"])
        for cat in c.cats.values():
            for p in c.cat_profiles(cat):
                for k, v in (p.get("queryLimits") or {}).items():
                    limits[k] = min(limits[k], v)
        if len(lst) > limits["maxResults"]:
            fail(rel(path), f"returns {len(lst)} requests, more than {limits['maxResults']}", "SRQ-109")
        if q.get("start_date") and q.get("end_date") and \
                instant(q["end_date"]) - instant(q["start_date"]) > timedelta(days=limits["maxDays"]):
            fail(rel(path), f"answers a window longer than {limits['maxDays']} days", "SRQ-109")
        close_labels = c.labels.get("service-request-closure-reasons", {})
        points = {}
        for n, x in enumerate(lst):
            w = f"{rel(path)}: item {n}"
            for k in FORBIDDEN_OPEN311 & set(x):
                fail(w, f"holds {k}, which no public output holds", "SRQ-080, SRQ-106")
            sid = x.get("service_request_id")
            if sid in by_ref or REFERENCE.match(str(sid)):
                fail(w, "uses the private reference as service_request_id", "SRQ-033, SRQ-106")
                continue
            r = by_public.get(sid)
            if r is None:
                fail(w, f"names {sid}, which is the public id of no request", "SRQ-106")
                continue
            cat = c.cats.get(r["categoryCode"]) or {}
            i = c.issues.get(r["issueId"]) or {}
            if cat.get("visibility") != "public":
                fail(w, f"shows a request of the {cat.get('visibility')} category {cat.get('code')}", "SRQ-106")
            want = "closed" if i.get("state") == "closed" else "open"
            if x.get("status") not in ("open", "closed"):
                fail(w, f"has the status {x.get('status')!r}: only open and closed exist", "SRQ-107")
            elif x["status"] != want:
                fail(w, f"has the status {x['status']} for an issue in the state {i.get('state')}", "SRQ-107")
            if i.get("state") == "closed":
                reason = (i.get("closures") or [{}])[-1].get("reason")
                label = (close_labels.get(reason) or {}).get(lang, "")
                if not label or label not in (x.get("status_notes") or ""):
                    fail(w, f"is closed and its status_notes do not give the closure reason {reason!r}", "SRQ-107")
            if x.get("service_code") != cat.get("code") or x.get("service_name") != (cat.get("label") or {}).get(lang):
                fail(w, "names another category, or a label in another language", "SRQ-106, SRQ-110")
            if x.get("requested_datetime") != r.get("receivedAt"):
                fail(w, "gives another requested_datetime than the received instant", "SRQ-106")
            if i.get("expectedAt") and x.get("expected_datetime") != i["expectedAt"]:
                fail(w, "gives another expected_datetime than the expected date of the issue", "SRQ-063, SRQ-106")
            level = cat.get("publicationLevel", "exact")
            if ("lat" in x or "long" in x):
                if level == "none":
                    fail(w, "gives a location for a category whose level is none", "SRQ-081")
                else:
                    pt = [x.get("long", 0), x.get("lat", 0)]
                    check_public_point(c, w, cat, i, pt, level, None, "gives the exact point of the reporter: the location is not generalized")
                    points.setdefault(i.get("publicId"), set()).add(tuple(round(v, 6) for v in pt))
            if x.get("address") and level != "exact":
                # A generalized address names a street or an area, never a street number (SRQ-081).
                numbers = {(loc.get("address") or {}).get("streetNumber") for loc in [i.get("location") or {}]
                           + [q.get("location") or {} for q in c.requests_of(i.get("id"))]} - {None}
                if re.match(r"\s*\d", x["address"]) or any(re.search(rf"\b{re.escape(num)}\b", x["address"]) for num in numbers):
                    fail(w, f"gives a street number in address, at the level {level}", "SRQ-081")
            if "description" in x and not (cat.get("allowsPublicText") and r.get("descriptionModeration") == "published"):
                fail(w, "publishes a description that its category or its moderation does not allow", "SRQ-082")
            if "media_url" in x:
                # The address is a public rendition of a media item of the request or of its issue, which
                # a person of the staff approved (SRQ-082, SRQ-083).
                urls = {rd.get("url") for m in c.media.values()
                        if (m.get("requestId") == r["id"] or m.get("issueId") == r["issueId"]) and m.get("moderation") == "published"
                        and any(a.get("state") == "published" and (a.get("actor") or {}).get("role") == "staff" for a in m.get("moderationHistory") or [])
                        for rd in m.get("renditions") or []}
                if not cat.get("allowsPublicMedia"):
                    fail(w, "publishes a media item that its category does not allow", "SRQ-082")
                if x["media_url"] not in urls:
                    fail(w, "gives a media_url that is no public rendition of a published media item of the request", "SRQ-082")
            ext = x.get("extended_attributes")
            if q.get("extensions") and ext is None:
                fail(w, "lacks extended_attributes, while the query asked for them", "SRQ-108")
            if ext:
                if ext.get("status_code") != i.get("state") or ext.get("issue_id") != i.get("publicId"):
                    fail(w, "gives another state or issue in extended_attributes", "SRQ-108")
                if i.get("state") == "closed" and ext.get("closure_reason") != (i.get("closures") or [{}])[-1].get("reason"):
                    fail(w, "gives no closure reason in extended_attributes", "SRQ-108")
                moved = [m for m in r.get("issueHistory") or [] if m.get("mergeId")]
                if moved and ext.get("duplicate_of") != i.get("publicId"):
                    fail(w, "does not name the surviving issue in duplicate_of", "SRQ-108")
        for issue, pts in points.items():
            if len(pts) > 1:
                fail(rel(path), f"publishes two points for the issue {issue}: one issue has one public location", "SRQ-081")


def check_openapi(api):
    """Every read endpoint accepts jurisdiction_id, as Open311 clients send it on each call (SRQ-101)."""
    params = (api.get("components") or {}).get("parameters") or {}
    for route, ops in (api.get("paths") or {}).items():
        op = ops.get("get")
        if op is None:
            continue
        names = {(params.get(x["$ref"].rsplit("/", 1)[-1]) or {}).get("name") if "$ref" in x else x.get("name")
                 for x in op.get("parameters") or []}
        if "jurisdiction_id" not in names:
            fail("openapi/open311-facade.yaml", f"GET {route} does not accept jurisdiction_id", "SRQ-101")


# ---------------------------------------------------------------------------------------------
# Events, features and integrity


def check_events(root, subjects):
    schemas = {}
    for path in sorted(glob.glob(os.path.join(root, "registry", "events", "*.schema.json"))):
        s = load(path)
        schemas[s.get("title")] = s
        if not re.fullmatch(r"org\.fpsot\.service-requests\.[a-z0-9-]+\.[a-z0-9-]+", s.get("title", "")):
            fail(os.path.relpath(path, root), "its type is not of the form org.fpsot.service-requests.<resource>.<event>", "NAM-050")
        if "actor" not in (s.get("required") or []):
            fail(os.path.relpath(path, root), "does not require the actor", "SRQ-121")
    for path in sorted(glob.glob(os.path.join(root, "examples", "*", "events", "*.json"))):
        where = os.path.relpath(path, root)
        e = load(path)
        s = schemas.get(e.get("type"))
        if s is None:
            fail(where, f"the type {e.get('type')} has no schema in registry/events/", "API-103, SRQ-121")
            continue
        for k in ("specversion", "id", "source", "type", "time", "subject", "dataschema"):
            if k not in e:
                fail(where, f"lacks the attribute {k}", "API-101")
        json_schema_check(e.get("data"), s, where, "$.data", "SRQ-121")
        data = e.get("data") or {}
        main = data.get("issueId") or data.get("operationId") or data.get("redirectId")
        if e.get("subject") != main or main not in subjects:
            fail(where, "its subject is not the id of an issue, an operation or a redirect of the examples", "SRQ-121")
        for k, v in data.items():
            if isinstance(v, str) and REFERENCE.match(v):
                fail(where, f"$.data.{k} holds a reference number: events hold no personal value", "SRQ-121")


def check_features(root):
    en = sorted(glob.glob(os.path.join(root, "examples", "features", "en", "*.feature")))
    fr = sorted(glob.glob(os.path.join(root, "examples", "features", "fr", "*.feature")))
    if [os.path.basename(p) for p in en] != [os.path.basename(p) for p in fr] or not en:
        fail("examples/features", "the English and French features are not the same files", "SRQ-123")
        return
    for a, b in zip(en, fr):
        ta, tb = open(a, encoding="utf-8").read(), open(b, encoding="utf-8").read()
        tags = lambda t: re.findall(r"^\s*(@\S.*)$", t, re.M)
        quoted = lambda t: re.findall(r'"([^"]*)"', t)
        if tags(ta) != tags(tb):
            fail(os.path.relpath(b, root), "its tags differ from the English feature", "SRQ-123")
        if quoted(ta) != quoted(tb):
            fail(os.path.relpath(b, root), "its quoted values differ from the English feature", "SRQ-123")
        if len(re.findall(r"^\s*Scenario:", ta, re.M)) != len(re.findall(r"^\s*Scénario\s*:", tb, re.M)):
            fail(os.path.relpath(b, root), "has another number of scenarios than the English feature", "SRQ-123")


def check_integrity(root, profiles):
    law_hosts = {urllib.parse.urlparse(s.get("url", "")).hostname for p in profiles.values() for s in p.get("sources") or []}
    for pattern in ("profiles/*.yaml", "registry/events/*.json", "model/service-requests.yaml", "openapi/*.yaml",
                    "vocabularies/*.jsonld", "examples/*/*.json", "examples/*/*.geojson", "examples/*/events/*.json",
                    "examples/*/open311/**/*.json", "examples/features/*/*.feature"):
        for path in sorted(glob.glob(os.path.join(root, pattern), recursive=True)):
            text = open(path, encoding="utf-8").read()
            if WEAK_DIGEST.search(text):
                fail(os.path.relpath(path, root), "names a weak digest: MD5 and SHA-1 are not used at all", "APP-062")
    for path in sorted(glob.glob(os.path.join(root, "examples", "*", "*.json")) + glob.glob(os.path.join(root, "examples", "*", "events", "*.json"))):
        text = open(path, encoding="utf-8").read()
        if DEVICE.search(text):
            fail(os.path.relpath(path, root), "stores a device id or an account id", "SRQ-105")
    for path in sorted(glob.glob(os.path.join(root, "examples", "**", "*.*"), recursive=True)):
        if not path.endswith((".json", ".geojson", ".form")):
            continue
        text = urllib.parse.unquote(open(path, encoding="utf-8").read())
        for host in re.findall(r"https?://([^/\s\"\\#]+)", text):
            if not SYNTHETIC_HOST.search(host) and host not in law_hosts and host not in (OPEN311_HOST, "fpsot.org"):
                fail(os.path.relpath(path, root), f"links to {host}, which is not a domain reserved for documentation", "SRQ-124")
        for host in re.findall(r"@([a-z0-9.-]+)", text):
            if "." in host and not SYNTHETIC_HOST.search(host):
                fail(os.path.relpath(path, root), f"gives an email address at {host}, which is not a domain reserved for documentation", "SRQ-124")
        for tel in re.findall(r"\+1[0-9]{10}", text):
            if not re.search(r"55501[0-9]{2}$", tel):
                fail(os.path.relpath(path, root), f"gives the number {tel}, which is not a fictional number", "SRQ-124")


def main():
    root = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), ".."))
    model = Model(os.path.join(root, "model", "service-requests.yaml"))
    profiles = check_profiles(model, root)
    labels = check_vocabularies(model, root)
    api = load(os.path.join(root, "openapi", "open311-facade.yaml"))
    check_openapi(api)
    paths = sorted(glob.glob(os.path.join(root, "examples", "*", "service-requests.json")))
    if len(paths) < 8:
        fail("examples", f"holds {len(paths)} examples, fewer than the eight of the conformance suite", "SRQ-123")
    subjects = set()
    for path in paths:
        where = os.path.relpath(path, root)
        doc = load(path)
        model.check(doc, "ServiceRequestContainer", where, "SRQ-007")
        c = Ctx(where, os.path.basename(os.path.dirname(path)), doc, profiles, labels)
        subjects |= set(c.issues) | set(c.operations) | {x["id"] for x in doc.get("intakeRedirects") or []}
        check_categories(c)
        check_requests(c)
        for i in c.issues.values():
            check_issue(c, i)
        check_merges(c)
        check_transfers_and_referrals(c)
        check_others(c)
        check_open_data(c, root)
        check_open311(c, root, api)
    check_events(root, subjects)
    check_features(root)
    check_integrity(root, profiles)
    for f in failures:
        print(f)
    if failures:
        print(f"{len(failures)} failure(s)")
        return 1
    print(f"ok: {len(paths)} examples, {len(profiles)} profiles")
    return 0


if __name__ == "__main__":
    sys.exit(main())
