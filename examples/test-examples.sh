#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Tests examples/check-examples.py: the repository passes, and each broken copy fails
# for the reason that its case names. Each case copies the files that the check reads,
# breaks one rule, and expects the check to report that rule. When linkml-validate is on
# the PATH, the examples and the profiles are also validated against the LinkML model.
#
# FPSOT_EXAMPLE_TOOLS=required, which the action setup-example-tools of fpsot-org/GitHub-Actions
# sets in CI, makes a missing LinkML, rdflib or pyshacl fail the run. Without it, as on a
# workstation, the steps that need a missing tool are skipped with a note.
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
check="$here/examples/check-examples.py"
fail=0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

missing=""
command -v linkml-validate >/dev/null 2>&1 || missing="$missing linkml-validate"
python3 -c 'import rdflib' >/dev/null 2>&1 || missing="$missing rdflib"
python3 -c 'import pyshacl' >/dev/null 2>&1 || missing="$missing pyshacl"
if [ -n "$missing" ] && [ "${FPSOT_EXAMPLE_TOOLS:-}" = required ]; then
  echo "FAIL: FPSOT_EXAMPLE_TOOLS=required, but these tools are missing:$missing"
  echo "Install them with the action setup-example-tools of fpsot-org/GitHub-Actions, or unset the variable."
  exit 1
fi

if ! python3 -I "$check" "$here"; then
  echo "FAIL: the repository itself does not pass"; fail=1
fi

# LinkML validation against the model.
if command -v linkml-validate >/dev/null 2>&1; then
  lfail=0
  lv() {
    local out
    if ! out=$(linkml-validate -s "$here/model/service-requests.yaml" -C "$1" "$2" 2>&1); then
      echo "FAIL: linkml-validate $1 ${2#"$here"/}:"; echo "$out" | head -5; lfail=1
    fi
  }
  for f in "$here"/examples/*/service-requests.json; do lv ServiceRequestContainer "$f"; done
  for f in "$here"/profiles/*.yaml; do lv ServiceRequestProfile "$f"; done
  if [ $lfail -eq 0 ]; then echo "ok: linkml-validate accepts the examples and the profiles"; else fail=1; fi
else
  echo "note: linkml-validate is not installed, so only the structural check runs"
fi

# The concept schemes: each Turtle source passes the checks of the vocabularies specification
# (VOC-054), matches its enumeration of the model (VOC-060 to VOC-063), and its JSON-LD and CSV
# files are generated from it (VOC-050 to VOC-052). vocabularies/check-scheme.py is an unchanged
# copy of model/check-scheme.py of fpsot-spec-vocabularies v0.1.0; it needs rdflib, which comes
# with LinkML.
if python3 -c 'import rdflib' >/dev/null 2>&1; then
  vfail=0
  for ttl in "$here"/vocabularies/*.ttl; do
    n=${ttl%.ttl}
    enum=$(python3 -I -c 'import sys, yaml
m = yaml.safe_load(open(sys.argv[1], encoding="utf-8")); s = "https://fpsot.org/vocabularies/" + sys.argv[2]
print(next(k for k, e in m["enums"].items() if s in (e.get("see_also") or [])))' "$here/model/service-requests.yaml" "$(basename "$n")")
    if ! out=$(python3 -I "$here/vocabularies/check-scheme.py" "$ttl" "$here/model/service-requests.yaml" "$enum" 2>&1); then
      echo "FAIL: ${ttl#"$here"/}:"; echo "$out" | head -5; vfail=1
    fi
    for ext in jsonld csv; do
      if ! python3 -I "$here/vocabularies/check-scheme.py" "--$ext" "$ttl" | cmp -s - "$n.$ext"; then
        echo "FAIL: ${n#"$here"/}.$ext is not generated from its Turtle source"; vfail=1
      fi
    done
  done
  [ $vfail -eq 0 ] && echo "ok: the concept schemes pass the checks of the vocabularies specification" || fail=1
else
  echo "note: rdflib is not installed, so the concept schemes are checked only against the model"
fi

# setup_case NAME PYTHON: the script runs in a copy of the repository.
setup_case() {
  local name=$1 script=$2 dir="$tmp/$1"
  mkdir -p "$dir"
  cp -r "$here/model" "$here/profiles" "$here/registry" "$here/examples" "$here/vocabularies" "$here/openapi" "$dir/"
  (cd "$dir" && python3 -I -c "import json, os, yaml
def rj(p): return json.load(open(p, encoding='utf-8'))
def wj(p, d): json.dump(d, open(p, 'w', encoding='utf-8'), indent=2, ensure_ascii=False)
def ry(p): return yaml.safe_load(open(p, encoding='utf-8'))
def wy(p, d): yaml.safe_dump(d, open(p, 'w', encoding='utf-8'), allow_unicode=True, sort_keys=False)
def reclose(folder, idx, reason, note=True, sub=None):
    # Closes the issue IDX of FOLDER for another reason, and updates its notices, its projections and its facade.
    d = rj(folder + D); i = d['issues'][idx]; cl = i['closures'][-1]; cl['reason'] = reason
    for k in ('verification', 'attemptIds', 'duplicateOfIssueId', 'mergeId', 'referralId'): cl.pop(k, None)
    if note: cl['publicNote'] = {'en': 'Closed.', 'fr': 'Fermé.'}
    if sub: cl['subReason'] = sub
    i['stateHistory'][-1]['closureReason'] = reason
    for k in i.get('clocks') or []: k.pop('metAt', None)
    mine = {r['id'] for r in d['requests'] if r['issueId'] == i['id']}
    for n in d.get('notices') or []:
        if n.get('issueId') == i['id'] and n.get('kind') == 'closure': n['closureReason'] = reason
    for x in d.get('statusProjections') or []:
        if x['requestId'] in mine: x['closureReason'] = reason
    wj(folder + D, d)
    p = folder + 'open311/requests.json'
    if os.path.exists(p):
        g = rj('vocabularies/service-request-closure-reasons.jsonld')['@graph']
        label = next(x for c in g if c.get('skos:notation') == reason for x in c['skos:prefLabel'] if x['@language'] == 'fr')['@value']
        f = rj(p)
        for x in f:
            if (x.get('extended_attributes') or {}).get('issue_id') == i['publicId']:
                x['status_notes'] = 'Fermée. ' + label + '.'; x['extended_attributes']['closure_reason'] = reason
        wj(p, f)
PM, ST, NC = 'examples/pothole-merged/', 'examples/streetlight-open311/', 'examples/noise-confidential-source/'
TR, SS, OD = 'examples/transfer-and-referral/', 'examples/snowstorm-suspension/', 'examples/open-data-export/'
ER, UL, SI = 'examples/emergency-redirect/', 'examples/unable-to-locate/', 'examples/site-inspection-handoff/'
D = 'service-requests.json'
QC, CF, CORE = 'profiles/ca-qc.yaml', 'profiles/ca-federal.yaml', 'profiles/core.yaml'
$script") || { echo "FAIL: case $name: the setup script failed"; fail=1; return 1; }
}

# case_fails NAME EXPECTED-REGEX PYTHON: the broken copy fails for the rule that the regex names.
case_fails() {
  local name=$1 want=$2 out
  setup_case "$name" "$3" || return
  if out=$(python3 -I "$check" "$tmp/$name" 2>&1); then
    echo "FAIL: case $name passed but should fail"; fail=1
  elif ! grep -qE -- "$want" <<<"$out"; then
    echo "FAIL: case $name failed for another reason:"; echo "$out" | head -5; fail=1
  else
    echo "ok: case $name fails"
  fi
}

# case_passes NAME PYTHON: the changed copy still passes, which shows that the check accepts it.
case_passes() {
  local name=$1 out
  setup_case "$name" "$2" || return
  if ! out=$(python3 -I "$check" "$tmp/$name" 2>&1); then
    echo "FAIL: case $name should pass:"; echo "$out" | head -5; fail=1
  else
    echo "ok: case $name passes"
  fi
}

# Review focus 1: a closure that lies.
case_fails completed-without-verification 'closes as completed with no verification record \(SRQ-044\)' \
  'd = rj(PM + D); del d["issues"][0]["closures"][0]["verification"]; wj(PM + D, d)'
case_fails completed-after-no-access 'closes as completed on a visit that found nothing or had no access \(SRQ-044\)' \
  'd = rj(PM + D); d["attempts"][1]["result"] = "no-access"; wj(PM + D, d)'
case_fails closed-without-reason 'with no closure reason \(SRQ-042\)' \
  'd = rj(PM + D); del d["issues"][0]["stateHistory"][-1]["closureReason"]; wj(PM + D, d)'
case_fails reason-outside-closed-list 'which is not a value of RequestClosureReason' \
  'd = rj(PM + D); d["issues"][0]["closures"][0]["reason"] = "fixed"; wj(PM + D, d)'
case_fails duplicate-reporter-not-told 'closes as duplicate and never tells the reporter or follower .* \(SRQ-046, SRQ-091\)' \
  'd = rj(PM + D); d["notices"] = [n for n in d["notices"] if n["kind"] != "merged"]; wj(PM + D, d)'
case_fails duplicate-without-merge 'closes as duplicate with no merge into its surviving issue \(SRQ-037, SRQ-046\)' \
  'd = rj(PM + D); del d["issues"][1]["closures"][0]["mergeId"]; wj(PM + D, d)'
case_fails completed-reporter-not-told 'closes as completed and never tells the reporter or follower' \
  'd = rj(PM + D); d["notices"] = [n for n in d["notices"] if not (n["kind"] == "closure" and n["recipientId"] == d["reporters"][1]["id"])]; wj(PM + D, d)'
case_fails referred-but-open 'a referral closes the issue at once \(SRQ-054\)' \
  'd = rj(TR + D); i = d["issues"][1]; i["stateHistory"] = i["stateHistory"][:2]; i["state"] = "triaged"; i["owner"] = i["ownerHistory"][-1]["owner"]; del i["closures"]; i["clocks"][0]["history"]["changes"] = i["clocks"][0]["history"]["changes"][:1]; d["exportedAt"] = "2026-11-07T16:00:00Z"; wj(TR + D, d)'
case_fails referred-as-sub-state 'never stands as a state \(SRQ-040, SRQ-054\)' \
  'd = rj(TR + D); d["categories"][1]["subStates"] = [{"code": "referred", "state": "triaged", "label": {"en": "Referred", "fr": "Renvoyée"}}]; d["issues"][1]["stateHistory"][1]["subState"] = "referred"; wj(TR + D, d)'
case_fails transfer-resets-clock 'a transfer never restarts a clock \(SRQ-053, SRQ-061\)' \
  'd = rj(TR + D); k = d["issues"][0]["clocks"][0]; k["startedAt"] = "2026-11-06T15:00:00Z"; k["history"]["changes"][0]["at"] = "2026-11-06T15:00:00Z"; k["dueAt"] = "2026-11-11T15:00:00Z"; wj(TR + D, d)'
case_fails transfer-closes-issue 'a transfer keeps the issue open \(SRQ-053\)' \
  'd = rj(TR + D); d["transfers"][0]["at"] = "2026-11-07T18:00:00Z"; d["issues"][0]["ownerHistory"][1]["at"] = "2026-11-07T18:00:00Z"; wj(TR + D, d)'
case_fails transfer-without-reason 'reason is required in Transfer' \
  'd = rj(TR + D); del d["transfers"][0]["reason"]; wj(TR + D, d)'
case_fails unable-to-locate-without-attempt 'closes as unable-to-locate with no recorded attempt that found nothing \(SRQ-045\)' \
  'd = rj(UL + D); del d["issues"][0]["closures"][0]["attemptIds"]; wj(UL + D, d)'
case_fails unable-to-locate-after-found 'closes as unable-to-locate with no recorded attempt that found nothing \(SRQ-045\)' \
  'd = rj(UL + D); d["attempts"][1]["result"] = "found"; wj(UL + D, d)'
case_fails could-not-find-closed-as-completed 'closes as completed with no verification record \(SRQ-044\)' \
  'd = rj(UL + D); i = d["issues"][0]; i["closures"][0]["reason"] = "completed"; del i["closures"][0]["attemptIds"]; i["stateHistory"][-1]["closureReason"] = "completed"; d["notices"][1]["closureReason"] = "completed"; d["statusProjections"][0]["closureReason"] = "completed"; wj(UL + D, d)'
case_fails closure-without-public-note 'with no public note for the reporters \(SRQ-043\)' \
  'd = rj(UL + D); del d["issues"][0]["closures"][0]["publicNote"]; wj(UL + D, d)'
case_fails closure-before-receipt 'comes before the first request of the issue \(SRQ-042\)' \
  'd = rj(UL + D); i = d["issues"][0]; i["closures"][0]["at"] = "2026-11-19T17:00:00Z"; i["stateHistory"][-1]["at"] = "2026-11-19T17:00:00Z"; wj(UL + D, d)'

# Review focus 2: a reporter exposed.
case_fails reporter-email-in-facade 'holds email, which no public output holds \(SRQ-080, SRQ-106\)' \
  'd = rj(ST + "open311/requests.json"); d[0]["email"] = "vigie.quartier@courriel.example.org"; wj(ST + "open311/requests.json", d)'
case_fails device-id-stored 'stores a device id or an account id \(SRQ-105\)' \
  'd = rj(ST + D); d["requests"][0]["deviceId"] = "appareil-exemple-7731"; wj(ST + D, d)'
case_fails device-id-in-facade 'holds a device id or an account id \(SRQ-105\)' \
  'd = rj(ST + "open311/requests.json"); d[0]["device_id"] = "appareil-exemple-7731"; wj(ST + "open311/requests.json", d)'
case_fails private-category-in-facade 'shows a request of the private category noise \(SRQ-106\)' \
  'n = rj(NC + D); r = n["requests"][0]; d = [{"service_request_id": r["publicId"], "status": "open", "service_name": "Bruit", "service_code": "noise", "requested_datetime": r["receivedAt"], "updated_datetime": "2026-11-19T02:10:00Z"}]; wj(NC + "open311/requests.json", d)'
case_fails private-category-in-open-data 'publishes a request of the private category noise \(SRQ-080\)' \
  'd = rj(OD + D); r = d["requests"][3]; i = d["issues"][3]; d["openData"].append({"publicId": r["publicId"], "issuePublicId": i["publicId"], "categoryCode": "noise", "categoryLabel": {"en": "Noise", "fr": "Bruit"}, "publicationLevel": "none", "receivedDate": "2026-11-26", "state": "submitted", "stateDate": "2026-11-26", "channel": "digital"}); wj(OD + D, d)'
case_fails ungeneralized-open-data 'the location is not generalized \(SRQ-081\)' \
  'd = rj(OD + D); d["openData"][1]["location"] = d["requests"][1]["location"]["point"]; wj(OD + D, d)'
case_fails open-data-more-precise-than-level 'more precise than the level segment of its category \(SRQ-081\)' \
  'd = rj(OD + D); d["openData"][1]["publicationLevel"] = "exact"; wj(OD + D, d)'
case_fails ungeneralized-facade 'gives the exact point of the reporter: the location is not generalized \(SRQ-081\)' \
  'd = rj(ST + D); d["categories"][0]["publicationLevel"] = "segment"; wj(ST + D, d)'
case_fails dwelling-at-exact-level 'is tied to a dwelling, so its publication level is segment or less precise \(SRQ-081\)' \
  'd = rj(OD + D); d["categories"][1]["publicationLevel"] = "exact"; wj(OD + D, d)'
case_fails source-not-confidential 'its reporter is not a confidential source, in a category flagged enforcementCapable \(SRQ-073\)' \
  'd = rj(NC + D); d["reporters"][0]["confidentialSource"] = False; wj(NC + D, d)'
case_fails disclosure-without-basis 'which no profile of the category gives as a basis \(SRQ-073\)' \
  'd = rj(NC + D); d["disclosureDecisions"][0]["legalBasis"] = "public-interest"; wj(NC + D, d)'
case_fails description-not-moderated 'publishes a description that its category or its moderation does not allow \(SRQ-082\)' \
  'd = rj(ST + D); d["requests"][0]["descriptionModeration"] = "pending"; wj(ST + D, d)'
case_fails rendition-keeps-metadata 'with its metadata \(SRQ-083\)' \
  'd = rj(OD + D); d["media"][0]["renditions"][0]["metadataStripped"] = False; wj(OD + D, d)'
case_fails media-published-without-person 'is published with no approval of a person \(SRQ-082\)' \
  'd = rj(OD + D); d["media"][0]["moderationHistory"][0]["actor"]["role"] = "service"; wj(OD + D, d)'
case_fails anonymous-where-contact-required 'asks for a contact \(SRQ-072\)' \
  'd = rj(NC + D); del d["requests"][0]["reporterId"]; wj(NC + D, d)'
case_fails contact-required-without-reason 'asks for a contact or an account and does not say why \(SRQ-072\)' \
  'd = rj(NC + D); del d["categories"][0]["anonymityReason"]; wj(NC + D, d)'

# Review focus 3: a request that disappears.
case_fails open-issue-without-owner 'is open and has no owner \(SRQ-052\)' \
  'd = rj(ST + D); del d["issues"][0]["owner"]; wj(ST + D, d)'
case_fails stale-not-flagged 'carries no stale flag \(SRQ-055\)' \
  'd = rj(OD + D); d["issues"][2]["flags"] = [f for f in d["issues"][2]["flags"] if f["kind"] != "stale"]; wj(OD + D, d)'
case_fails overdue-not-flagged 'carries no overdue flag \(SRQ-055\)' \
  'd = rj(OD + D); del d["issues"][1]["flags"]; wj(OD + D, d)'
case_fails merge-deletes-request 'a merge deletes no request \(SRQ-037\)' \
  'd = rj(PM + D); d["requests"] = d["requests"][:1]; wj(PM + D, d)'
case_fails merge-deletes-issue 'a merge deletes nothing \(SRQ-037\)' \
  'd = rj(PM + D); d["issues"] = d["issues"][:1]; wj(PM + D, d)'
case_fails merge-by-a-service 'was decided by an actor who is not a person of the staff \(SRQ-037\)' \
  'd = rj(PM + D); d["merges"][0]["actor"]["role"] = "service"; wj(PM + D, d)'
case_fails merged-reporter-not-following 'leaves the reporter of .* out of the followers of the surviving issue \(SRQ-037\)' \
  'd = rj(PM + D); del d["followers"]; d["notices"] = [n for n in d["notices"] if "followerId" not in n]; wj(PM + D, d)'
case_fails statistics-drop-open 'count 1 open issues, while the example holds 2 \(SRQ-065\)' \
  'd = rj(OD + D); d["statistics"][0]["openAtEnd"] = 1; wj(OD + D, d)'
case_fails statistics-exclude-open 'leave out open issues \(SRQ-065\)' \
  'd = rj(OD + D); d["statistics"][0]["excludesOpen"] = True; wj(OD + D, d)'
case_fails open-data-drops-request 'leaves out the request .* whose category is public \(SRQ-084, SRQ-065\)' \
  'd = rj(OD + D); d["openData"] = d["openData"][:2]; g = rj(OD + "donnees-quebec-requetes-311.geojson"); g["features"] = g["features"][:2]; wj(OD + "donnees-quebec-requetes-311.geojson", g); wj(OD + D, d)'

# Review focus 4: a facade that breaks clients.
case_fails status-not-open-or-closed 'only open and closed exist \(SRQ-107\)' \
  'd = rj(PM + "open311/requests.json"); d[0]["status"] = "resolved"; wj(PM + "open311/requests.json", d)'
case_fails status-open-for-closed-issue 'has the status open for an issue in the state closed \(SRQ-107\)' \
  'd = rj(PM + "open311/requests.json"); d[0]["status"] = "open"; wj(PM + "open311/requests.json", d)'
case_fails closure-reason-missing-from-notes 'status_notes do not give the closure reason .* \(SRQ-107\)' \
  'd = rj(PM + "open311/requests.json"); d[0]["status_notes"] = "Fermée."; wj(PM + "open311/requests.json", d)'
case_fails reference-as-service-request-id 'uses the private reference as service_request_id \(SRQ-033, SRQ-106\)' \
  'd = rj(PM + "open311/requests.json"); d[0]["service_request_id"] = rj(PM + D)["requests"][0]["reference"]; wj(PM + "open311/requests.json", d)'
case_fails reference-in-post-response 'gives the reference as service_request_id \(SRQ-033, SRQ-105\)' \
  'd = rj(ST + "open311/post-response.json"); d[0]["service_request_id"] = rj(ST + D)["requests"][0]["reference"]; wj(ST + "open311/post-response.json", d)'
case_fails window-over-ninety-days 'answers a window longer than 90 days \(SRQ-109\)' \
  'd = rj(PM + "open311/requests.query.json"); d["start_date"] = "2026-07-01T00:00:00Z"; wj(PM + "open311/requests.query.json", d)'
case_fails window-over-profile-limit 'answers a window longer than 3 days \(SRQ-109\)' \
  'p = ry(QC); p["queryLimits"] = {"maxDays": 3, "maxResults": 100}; wy(QC, p)'
case_fails private-category-in-services 'not the active public categories .* \(SRQ-103\)' \
  'd = rj(ST + "open311/services.json"); d.append({"service_code": "noise", "service_name": "Bruit", "metadata": False, "type": "realtime"}); wj(ST + "open311/services.json", d)'
case_fails emergency-category-in-services 'not the active public categories .* \(SRQ-103\)' \
  'd = rj(ST + "open311/services.json"); d.append({"service_code": "gas-smell", "service_name": "Odeur de gaz", "metadata": False, "type": "realtime"}); wj(ST + "open311/services.json", d)'
case_fails service-name-in-wrong-language 'not its label in fr \(SRQ-103\)' \
  'd = rj(ST + "open311/services.json"); d[0]["service_name"] = "Streetlight out"; wj(ST + "open311/services.json", d)'
case_fails attribute-order-changed 'serves order of lights-out .* \(SRQ-104\)' \
  'd = rj(ST + "open311/services/streetlight-out.json"); d["attributes"][1]["order"] = 5; wj(ST + "open311/services/streetlight-out.json", d)'
case_fails extensions-hide-closure-reason 'gives no closure reason in extended_attributes \(SRQ-108\)' \
  'd = rj(PM + "open311/requests.json"); del d[0]["extended_attributes"]["closure_reason"]; wj(PM + "open311/requests.json", d)'
case_fails expected-date-differs 'gives another expected_datetime than the expected date of the issue \(SRQ-063, SRQ-106\)' \
  'd = rj(ST + "open311/requests.json"); d[0]["expected_datetime"] = "2026-11-20T01:12:00Z"; wj(ST + "open311/requests.json", d)'

# Review focus 5: an emergency lost.
case_fails emergency-category-creates-request 'flagged emergencyRedirect: such a category creates no request \(SRQ-024\)' \
  'd = rj(ER + D); d["requests"][0]["categoryCode"] = "gas-smell"; wj(ER + D, d)'
case_fails emergency-without-number 'no profile gives an emergency number \(SRQ-013, SRQ-024\)' \
  'p = ry(CF); del p["emergencyContacts"]; wy(CF, p)'
case_fails redirect-shows-another-number 'not the emergency number of the profiles of the category \(SRQ-024\)' \
  'd = rj(ER + D); d["intakeRedirects"][0]["shownContact"] = "311"; wj(ER + D, d)'

# Review focus 6: a legal point in the core.
case_fails emergency-number-in-core 'the core profile holds emergencyContacts, a value of a law \(SRQ-012, SRQ-014\)' \
  'p = ry(CORE); p["emergencyContacts"] = [{"code": "emergency-911", "number": "911", "label": {"en": "Call 911", "fr": "Composez le 911"}, "sourceId": "x"}]; wy(CORE, p)'
case_fails retention-in-core 'the core profile holds retentionRules, a value of a law \(SRQ-012, SRQ-014\)' \
  'p = ry(CORE); p["retentionRules"] = [{"code": "three-years", "part": "request-facts", "period": "P3Y", "trigger": "closure", "disposition": "destroy", "scheduleRef": "x", "sourceIds": ["x"]}]; wy(CORE, p)'
case_fails referral-duty-in-core 'the core profile holds referralRules, a value of a law \(SRQ-012, SRQ-014\)' \
  'p = ry(CORE); p["referralRules"] = [{"code": "must-refer", "strength": "must", "tellReporter": True}]; wy(CORE, p)'
case_fails core-defaults-changed 'the defaults of core are not those of SRQ-014 \(SRQ-014\)' \
  'p = ry(CORE); p["defaults"]["queryLimits"]["maxDays"] = 365; wy(CORE, p)'
case_fails profile-value-without-source 'cites unknown, which is not a source of the profile \(SRQ-011\)' \
  'p = ry(QC); p["claimsRoutes"][0]["sourceIds"] = ["unknown"]; wy(QC, p)'
case_fails claims-route-missing 'names no claims route of its profiles \(SRQ-013, SRQ-025\)' \
  'd = rj(PM + D); d["categories"][0]["claimsRoute"] = "claim-unknown"; wj(PM + D, d)'
case_fails claims-note-missing 'with no claims note \(SRQ-025, SRQ-090\)' \
  'd = rj(PM + D); d["notices"][0]["includesClaimsNote"] = False; wj(PM + D, d)'

# Clocks, suspensions and expected dates.
case_fails suspension-without-notice 'which is not a notice of suspension of the example \(SRQ-062\)' \
  'd = rj(SS + D); d["issues"][1]["clocks"][0]["suspensions"][0]["noticeIds"] = ["019e0504-00ff-7000-8000-0000000000ff"]; wj(SS + D, d)'
case_fails suspension-without-operation 'is suspended for an operation that the example does not declare \(SRQ-062\)' \
  'd = rj(SS + D); d["issues"][1]["clocks"][0]["suspensions"][0]["operationId"] = "019e050d-00ff-7000-8000-0000000000ff"; wj(SS + D, d)'
case_fails silent-suspension 'stops for a while with no suspension on record \(SRQ-062\)' \
  'd = rj(SS + D); del d["issues"][1]["clocks"][0]["suspensions"]; d["issues"][1]["clocks"][0]["dueAt"] = "2026-12-16T09:30:00Z"; wj(SS + D, d)'
case_fails due-date-ignores-suspension 'is due at 2026-12-16T09:30:00Z, while its period and its suspended time give .* \(SRQ-062\)' \
  'd = rj(SS + D); d["issues"][1]["clocks"][0]["dueAt"] = "2026-12-16T09:30:00Z"; wj(SS + D, d)'
case_fails expected-date-without-kind 'does not say whether it is a target or a planned date \(SRQ-063\)' \
  'd = rj(SS + D); del d["issues"][1]["expectedKind"]; wj(SS + D, d)'
case_fails contest-after-window 'comes after the contest window of the category \(SRQ-048\)' \
  'd = rj(SS + D); d["categories"][0]["contestWindow"] = "PT2H"; wj(SS + D, d)'

# Requests and identifiers.
case_fails public-id-not-random 'its public id is not a random version 4 UUID \(SRQ-033\)' \
  'd = rj(TR + D); d["requests"][0]["publicId"] = d["requests"][0]["id"]; wj(TR + D, d)'
case_fails reference-with-wrong-check 'has a wrong check character \(APP-045, SRQ-033\)' \
  'd = rj(TR + D); r = d["requests"][0]["reference"]; d["requests"][0]["reference"] = r[:-1] + ("0" if r[-1] != "0" else "1"); wj(TR + D, d)'
case_fails automated-category-unconfirmed 'took an automated category that no person confirmed \(SRQ-028\)' \
  'd = rj(TR + D); d["requests"][0]["classification"] = {"by": "automated"}; wj(TR + D, d)'
case_fails move-outside-table 'moves from submitted to scheduled, which SRQ-041 does not allow \(SRQ-041\)' \
  'd = rj(ST + D); d["issues"][0]["stateHistory"] = [d["issues"][0]["stateHistory"][0], d["issues"][0]["stateHistory"][3]]; wj(ST + D, d)'

# Events, open data mapping, features and integrity.
case_fails event-holds-reference 'holds a reference number: events hold no personal value \(SRQ-121\)' \
  'e = rj(PM + "events/request-received.json"); e["data"]["requestId"] = rj(PM + D)["requests"][0]["reference"]; wj(PM + "events/request-received.json", e)'
case_fails event-without-actor 'actor is required by the schema' \
  'e = rj(TR + "events/referral-sent.json"); del e["data"]["actor"]; wj(TR + "events/referral-sent.json", e)'
case_fails donnees-quebec-exact-point 'elsewhere than the generalized location of the export \(SRQ-081, SRQ-084\)' \
  'g = rj(OD + "donnees-quebec-requetes-311.geojson"); g["features"][1]["geometry"] = rj(OD + D)["requests"][1]["location"]["point"]; wj(OD + "donnees-quebec-requetes-311.geojson", g)'
case_fails features-differ 'its tags differ from the English feature \(SRQ-123\)' \
  'p = "examples/features/fr/service-requests.feature"; t = open(p, encoding="utf-8").read().replace("@SRQ-024", "@SRQ-025", 1); open(p, "w", encoding="utf-8").write(t)'
case_fails weak-digest 'names a weak digest: MD5 and SHA-1 are not used at all \(APP-062\)' \
  'd = rj(OD + D); d["media"][0]["originalDigest"]["algorithm"] = "md5"; wj(OD + D, d)'
case_fails real-email-domain 'which is not a domain reserved for documentation \(SRQ-124\)' \
  'd = rj(TR + D); d["reporters"][0]["email"] = "someone@mail.ca"; wj(TR + D, d)'

# Proof behind each closure reason (C1 of the review).
case_fails withdrawn-without-withdrawal 'closes as withdrawn-by-reporter, while a request of the issue was not withdrawn by its reporter \(SRQ-044\)' \
  'reclose(PM, 0, "withdrawn-by-reporter")'
case_fails entered-in-error-on-public-report 'closes as entered-in-error an issue that a member of the public reported or that was acknowledged \(SRQ-044\)' \
  'reclose(PM, 0, "entered-in-error")'
case_fails entered-in-error-without-note 'closes as entered-in-error with no public note for the reporters \(SRQ-043\)' \
  'reclose(PM, 0, "entered-in-error", note=False)'
case_fails not-actionable-without-visit 'closes as not-actionable with no visit that found the condition and no photo of the staff \(SRQ-044\)' \
  'reclose(PM, 0, "not-actionable"); d = rj(PM + D); del d["attempts"]; wj(PM + D, d)'
case_fails not-responsible-without-sub-reason 'closes as not-responsible with no sub-reason of its profiles \(SRQ-044\)' \
  'reclose(UL, 0, "not-responsible")'
case_fails sub-reason-of-another-reason 'closes as no-further-action with no sub-reason of its profiles \(SRQ-044\)' \
  'reclose(UL, 0, "no-further-action", sub="private-property")'

# A completed closure that proves nothing (C2 of the review).
case_fails completed-verified-by-service 'is verified by an actor who is not a person of the staff \(SRQ-044\)' \
  'd = rj(TR + D); d["issues"][0]["closures"][0]["verification"]["verifiedBy"]["role"] = "service"; wj(TR + D, d)'
case_fails completed-closed-by-service 'closes as completed by an actor who is not a person of the staff \(SRQ-044, SRQ-028\)' \
  'd = rj(TR + D); d["issues"][0]["stateHistory"][-1]["actor"] = {"actorId": "service-cloture", "role": "service"}; wj(TR + D, d)'
case_fails crew-report-without-evidence 'verifies by crew-report and names no visit and no work order \(SRQ-044\)' \
  'd = rj(SS + D); del d["issues"][0]["closures"][0]["verification"]["attemptId"]; wj(SS + D, d)'
case_fails work-order-after-no-access 'closes as completed while its last visit found nothing or had no access \(SRQ-044\)' \
  'd = rj(PM + D); d["attempts"][1]["result"] = "no-access"; d["issues"][0]["closures"][0]["verification"] = {"method": "work-order-completion", "verifiedBy": {"actorId": "inspecteur-0107", "role": "staff"}, "verifiedAt": "2026-11-05T16:50:00Z", "workOrder": {"scheme": "saint-exemple-bt", "value": "BT-2026-0991"}, "workOrderOutcome": "termine", "workOrderResult": "found"}; wj(PM + D, d)'
case_fails work-order-outcome-no-access 'rests on a work order whose outcome means no-access \(SRQ-044\)' \
  'd = rj(PM + D); d["issues"][0]["closures"][0]["verification"] = {"method": "work-order-completion", "verifiedBy": {"actorId": "inspecteur-0107", "role": "staff"}, "verifiedAt": "2026-11-05T16:50:00Z", "workOrder": {"scheme": "saint-exemple-bt", "value": "BT-2026-0991"}, "workOrderOutcome": "acces-refuse", "workOrderResult": "no-access"}; wj(PM + D, d)'
case_fails work-order-without-outcome 'names a work order with no outcome of the outside system \(SRQ-044\)' \
  'd = rj(PM + D); d["issues"][0]["closures"][0]["verification"] = {"method": "work-order-completion", "verifiedBy": {"actorId": "inspecteur-0107", "role": "staff"}, "verifiedAt": "2026-11-05T16:50:00Z", "workOrder": {"scheme": "saint-exemple-bt", "value": "BT-2026-0991"}}; wj(PM + D, d)'

# Clocks that start late or stop on any closure (C3 of the review).
case_fails clock-starts-late 'starts at 2026-11-05T16:00:00Z, not at the first request of 2026-11-02T13:05:00Z \(SRQ-061\)' \
  'd = rj(PM + D); d["categories"][0]["targets"][0]["startEvent"] = "triaged"; k = d["issues"][0]["clocks"][0]; k["startedAt"] = "2026-11-05T16:00:00Z"; k["history"]["changes"][0]["at"] = "2026-11-05T16:00:00Z"; k["dueAt"] = "2026-11-12T16:00:00Z"; wj(PM + D, d)'
case_fails start-at-triage 'target repair has a start or stop event outside SRQ-060 \(SRQ-060\)' \
  'd = rj(PM + D); d["categories"][0]["targets"][0]["startEvent"] = "triaged"; wj(PM + D, d)'
case_fails stop-on-any-closure 'target repair has a start or stop event outside SRQ-060 \(SRQ-060\)' \
  'd = rj(PM + D); d["categories"][0]["targets"][0]["stopEvent"] = "closed"; wj(PM + D, d)'
case_fails met-at-another-instant 'is met at 2026-11-04T00:00:00Z, which is not the instant of its stop event \(SRQ-061\)' \
  'd = rj(PM + D); d["issues"][0]["clocks"][0]["metAt"] = "2026-11-04T00:00:00Z"; wj(PM + D, d)'

# A confidential source passed to a case (I1), and the life of a handed-off issue (I2).
case_fails handoff-carries-confidential-source 'passes the reporter record of a confidential source with no confidentiality order and no disclosure decision \(SRQ-077\)' \
  'd = rj(NC + D); d["issues"][0]["handoffs"][0]["reporterPassed"] = True; wj(NC + D, d)'
case_fails handoff-after-refused-disclosure 'passes the reporter record of a confidential source with no confidentiality order and no disclosure decision \(SRQ-077\)' \
  'd = rj(NC + D); h = d["issues"][0]["handoffs"][0]; h["reporterPassed"] = True; h["disclosureDecisionId"] = d["disclosureDecisions"][0]["id"]; wj(NC + D, d)'
case_fails handoff-ended-issue-open 'its handoff case ended at 2026-11-24T10:00:00Z, and the issue is still open \(SRQ-057\)' \
  'd = rj(NC + D); h = d["issues"][0]["handoffs"][0]; h["endedAt"] = "2026-11-24T10:00:00Z"; h["outcome"] = "order-made"; wj(NC + D, d)'
case_fails handed-off-issue-not-in-progress 'has an open handoff case and is not in-progress \(SRQ-057\)' \
  'd = rj(NC + D); i = d["issues"][0]; i["stateHistory"].append({"state": "on-hold", "at": "2026-11-23T10:00:00Z", "actor": {"actorId": "inspecteur-0055", "role": "staff"}, "reason": "waiting"}); i["state"] = "on-hold"; d["statusProjections"][0]["label"] = "on-hold"; wj(NC + D, d)'
case_fails handoff-outcome-without-record 'verifies by handoff-outcome and names no ended handoff of the issue \(SRQ-044, SRQ-057\)' \
  'd = rj(TR + D); d["issues"][0]["closures"][0]["verification"] = {"method": "handoff-outcome", "verifiedBy": {"actorId": "contremaitre-parcs-0004", "role": "staff"}, "verifiedAt": "2026-11-07T17:50:00Z", "handoffRecordId": "019e0303-0c00-7000-8000-0000000000ff"}; wj(TR + D, d)'

# A contest that opens a fresh issue, and an issue with no request (I3).
case_fails issue-without-request 'has no request \(SRQ-035\)' \
  'd = rj(PM + D); x = json.loads(json.dumps(d["issues"][0])); x["id"] = "019e0102-0009-7000-8000-000000000009"; x["publicId"] = "010001ff-5a1e-41ff-9001-0000000005ff"; d["issues"].append(x); wj(PM + D, d)'
case_fails first-received-not-first-request 'its first received instant is not the receipt of its first request \(SRQ-035\)' \
  'd = rj(PM + D); d["issues"][0]["firstReceivedAt"] = "2026-11-02T12:00:00Z"; wj(PM + D, d)'
case_fails contest-opens-new-issue 'names a linked issue with no request of the reporter who contests \(SRQ-048\)' \
  'd = rj(SS + D); k = d["contests"][0]; k["result"] = "linked-issue"; k["linkedIssueId"] = d["issues"][1]["id"]; wj(SS + D, d)'
case_fails contested-closure-counted-as-met 'is met at a closure that a contest reopened \(SRQ-048, SRQ-064\)' \
  'd = rj(SS + D); d["issues"][0]["clocks"][0]["metAt"] = "2026-12-17T15:00:00Z"; wj(SS + D, d)'

# Stale and owner checks on derived data (I4).
case_fails stale-hidden-by-lastactat 'its lastActAt 2026-12-01T05:00:00Z is not the instant of its last act, 2026-05-21T13:00:00Z \(SRQ-055\)' \
  'd = rj(OD + D); i = d["issues"][2]; i["lastActAt"] = d["exportedAt"]; i["flags"] = [f for f in i["flags"] if f["kind"] != "stale"]; wj(OD + D, d)'
case_fails owner-ping-pong 'its lastActAt 2026-11-25T00:00:00Z is not the instant of its last act, 2026-05-21T13:00:00Z \(SRQ-055\)' \
  'd = rj(OD + D); i = d["issues"][2]; o = i["ownerHistory"][0]; a = dict(o, at="2026-11-20T00:00:00Z", reason="transferred", actor={"actorId": "agent-0001", "role": "staff"}); b = dict(o, at="2026-11-25T00:00:00Z", reason="transferred", actor={"actorId": "agent-0002", "role": "staff"}); i["ownerHistory"] += [a, b]; i["lastActAt"] = "2026-11-25T00:00:00Z"; i["flags"] = [f for f in i["flags"] if f["kind"] != "stale"]; wj(OD + D, d)'
case_fails owner-gap 'has no owner from 2026-12-14T08:00:00Z to 2026-12-16T20:30:00Z \(SRQ-052\)' \
  'd = rj(SS + D); d["issues"][0]["ownerHistory"][0]["at"] = "2026-12-16T20:30:00Z"; wj(SS + D, d)'
case_fails suspension-outlives-operation 'stays suspended after its operation ended, and carries no stale flag \(SRQ-055\)' \
  'd = rj(SS + D); del d["issues"][1]["clocks"][0]["suspensions"][0]["endedAt"]; wj(SS + D, d)'

# Suspensions bound to their operation (I5).
case_fails suspension-other-category 'is suspended for an operation that does not cover the category snow-clearing \(SRQ-062\)' \
  'd = rj(SS + D); d["operations"][0]["categoryCodes"] = ["street-cleaning"]; wj(SS + D, d)'
case_fails suspension-after-operation 'has a suspension that lies outside the period of its operation \(SRQ-062\)' \
  'd = rj(SS + D); d["operations"][0]["endedAt"] = "2026-12-14T11:00:00Z"; wj(SS + D, d)'

# Locations precise enough to find a home (I6).
case_fails micro-shift 'gives a point 0 m from a point given, closer than the 20 m of its method \(SRQ-081\)' \
  'd = rj(ST + D); d["categories"][0]["publicationLevel"] = "segment"; wj(ST + D, d); f = rj(ST + "open311/requests.json"); f[0]["lat"] = round(d["issues"][0]["location"]["point"]["coordinates"][1] + 0.000001, 6); wj(ST + "open311/requests.json", f)'
case_fails facade-address-with-number 'gives a street number in address, at the level segment \(SRQ-081\)' \
  'd = rj(ST + D); d["categories"][0]["publicationLevel"] = "segment"; wj(ST + D, d); f = rj(ST + "open311/requests.json"); del f[0]["lat"]; del f[0]["long"]; f[0]["address"] = "1234 rue Exemple"; wj(ST + "open311/requests.json", f)'
case_fails exact-device-gps 'publishes at the level exact a point that is not the location that staff placed for the issue \(SRQ-081\)' \
  'd = rj(ST + D); p = d["requests"][0]["location"]["point"]["coordinates"]; f = rj(ST + "open311/requests.json"); f[0]["long"], f[0]["lat"] = p[0], p[1]; wj(ST + "open311/requests.json", f)'
case_fails two-points-for-one-issue 'publishes two points for the issue .* \(SRQ-081\)' \
  'f = rj(PM + "open311/requests.json"); f[1]["lat"] = 45.51301; wj(PM + "open311/requests.json", f)'

# Media published without moderation (I7).
case_fails media-url-unmoderated 'gives a media_url that is no public rendition of a published media item of the request \(SRQ-082\)' \
  'd = rj(ST + D); d["categories"][0]["allowsPublicMedia"] = True; wj(ST + D, d); f = rj(ST + "open311/requests.json"); f[0]["media_url"] = "https://services.saint-exemple.example.org/medias/reverbere.jpg"; wj(ST + "open311/requests.json", f)'

# The claims route of a body (I8).
case_fails claims-route-off-domain 'gives a claims route on www.legisquebec.gouv.qc.ca, which is not a domain of the body \(SRQ-025, APP-086\)' \
  'd = rj(PM + D); d["categories"][0]["claimsRouteUrl"] = "https://www.legisquebec.gouv.qc.ca/fr/document/lc/C-19"; wj(PM + D, d)'
case_fails claims-route-page-missing 'names no page of the body for its claims route \(SRQ-013, SRQ-025\)' \
  'd = rj(PM + D); del d["categories"][0]["claimsRouteUrl"]; wj(PM + D, d)'

# Open311 clients (I9).
case_fails api-key-in-query 'passes api_key in a query \(SRQ-102, API-091\)' \
  'q = rj(PM + "open311/requests.query.json"); q["api_key"] = "cle-client-0007"; wj(PM + "open311/requests.query.json", q)'
case_fails jurisdiction-id-refused 'GET /services.json does not accept jurisdiction_id \(SRQ-101\)' \
  'a = ry("openapi/open311-facade.yaml"); g = a["paths"]["/services.json"]["get"]; g["parameters"] = [x for x in g["parameters"] if "JurisdictionId" not in str(x)]; wy("openapi/open311-facade.yaml", a)'

# Requests that the open data withholds (I10).
case_fails withheld-count-missing 'withholds 1 requests of the category noise and does not publish their count \(SRQ-084\)' \
  'd = rj(OD + D); del d["withheldCounts"]; wj(OD + D, d)'

# Values of a law in profiles, not in the check (Minor 7).
case_fails open-data-standard-unknown 'no profile maps the standard donnees-quebec-requetes-311 \(SRQ-084\)' \
  'p = ry(QC); del p["openDataMappings"]; wy(QC, p)'

# Consolidation round: the inspection handoff, the export declaration, the language basis and
# the main target.
case_fails inspection-handoff-without-id 'hands off a inspection with no id \(SRQ-038\)' \
  'd = rj(SI + D); del d["issues"][0]["handoffs"][0]["id"]; wj(SI + D, d)'
case_fails inspection-handoff-issue-not-in-progress 'has an open handoff inspection and is not in-progress \(SRQ-057\)' \
  'd = rj(SI + D); i = d["issues"][0]; i["stateHistory"].pop(); i["state"] = "assigned"; wj(SI + D, d)'
case_fails inspection-handoff-ended-issue-open 'its handoff inspection ended at 2026-11-25T16:00:00Z, and the issue is still open \(SRQ-057\)' \
  'd = rj(SI + D); h = d["issues"][0]["handoffs"][0]; h["endedAt"] = "2026-11-25T16:00:00Z"; h["outcome"] = "deficiency-found"; wj(SI + D, d)'
case_fails open-data-without-declaration 'publishes rows with no declaration of its license, its refresh and its generalization method \(SRQ-084\)' \
  'd = rj(OD + D); del d["openDataExport"]; wj(OD + D, d)'
case_fails open-data-refresh-unknown "declares the refresh 'weekly', neither a duration nor as-needed, irregular or not-planned \(SRQ-084\)" \
  'd = rj(OD + D); d["openDataExport"]["refresh"] = "weekly"; wj(OD + D, d)'
case_fails language-without-basis 'its reporter is served in en, not the first language fr of its profiles, and names no language rule of those profiles as its basis \(SRQ-093\)' \
  'd = rj(PM + D); r = next(x for x in d["reporters"] if x["language"] == "en"); del r["languageBasis"]; wj(PM + D, d)'
case_fails language-basis-unknown 'its reporter is served in en, not the first language fr of its profiles, and names no language rule of those profiles as its basis \(SRQ-093\)' \
  'd = rj(PM + D); r = next(x for x in d["reporters"] if x["language"] == "en"); r["languageBasis"] = "official-languages-service"; wj(PM + D, d)'
case_fails expected-date-not-main-target 'says that its expected date is a target, and it is not the due date of its main target \(SRQ-063\)' \
  'd = rj(PM + D); i = next(x for x in d["issues"] if x.get("expectedAt")); i["expectedKind"] = "target"; i["expectedAt"] = next(k["dueAt"] for k in i["clocks"] if k["targetCode"] == "first-inspection"); wj(PM + D, d)'

case_fails expected-date-later-of-two-main-targets 'says that its expected date is a target, and it is not the due date of its main target \(SRQ-063\)' \
  'd = rj(PM + D); next(t for t in d["categories"][0]["targets"] if t["code"] == "first-inspection")["stopEvent"] = "closed-completed"
i = next(x for x in d["issues"] if x.get("expectedAt")); i["expectedKind"] = "target"; i["expectedAt"] = next(k["dueAt"] for k in i["clocks"] if k["targetCode"] == "repair"); wj(PM + D, d)'

# Changes that the rules allow.
case_passes open-data-refresh-irregular \
  'd = rj(OD + D); d["openDataExport"]["refresh"] = "irregular"; wj(OD + D, d)'
case_passes expected-date-main-target \
  'd = rj(PM + D); i = next(x for x in d["issues"] if x.get("expectedAt")); i["expectedKind"] = "target"; i["expectedAt"] = next(k["dueAt"] for k in i["clocks"] if k["targetCode"] == "repair"); wj(PM + D, d)
o = rj(PM + "open311/requests.json")
for x in o: x["expected_datetime"] = i["expectedAt"]
wj(PM + "open311/requests.json", o)'
case_passes no-further-action-with-sub-reason \
  'reclose(UL, 0, "no-further-action", sub="within-standard")'
case_passes handoff-with-confidentiality-order \
  'd = rj(NC + D); h = d["issues"][0]["handoffs"][0]; h["reporterPassed"] = True; h["confidentialityOrderId"] = "019e0303-0d00-7000-8000-000000000001"; wj(NC + D, d)'
case_passes two-digit-emergency-number \
  'p = ry(QC); p["emergencyContacts"].append({"code": "medical-15", "number": "15", "label": {"en": "Medical emergency: call 15", "fr": "Urgence médicale : composez le 15"}, "sourceId": "crtc-2004-71"}); wy(QC, p)'

case_passes lower-query-limits-in-profile \
  'p = ry(QC); p["queryLimits"] = {"maxDays": 30, "maxResults": 500}; wy(QC, p)'
case_passes contest-within-window \
  'd = rj(SS + D); d["categories"][0]["contestWindow"] = "P1D"; wj(SS + D, d)'

if [ $fail -ne 0 ]; then
  echo "FAIL: at least one check of the examples failed"
  exit 1
fi
echo "ok: every broken copy fails for its rule"
