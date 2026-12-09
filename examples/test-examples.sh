#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Tests examples/check-examples.py: the repository passes, and each broken copy fails
# for the reason that its case names. Each case copies the files that the check reads,
# breaks one rule, and expects the check to report that rule. When linkml-validate is on
# the PATH, the examples and the profiles are also validated against the LinkML model.
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
check="$here/examples/check-examples.py"
fail=0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

if ! python3 -I "$check" "$here"; then
  echo "FAIL: the repository itself does not pass"; fail=1
fi

if command -v linkml-validate >/dev/null 2>&1; then
  for f in "$here"/examples/*/service-requests.json; do
    if ! out=$(linkml-validate -s "$here/model/service-requests.yaml" -C ServiceRequestContainer "$f" 2>&1); then
      echo "FAIL: linkml-validate ${f#"$here"/}:"; echo "$out" | head -5; fail=1
    fi
  done
  for f in "$here"/profiles/*.yaml; do
    if ! out=$(linkml-validate -s "$here/model/service-requests.yaml" -C ServiceRequestProfile "$f" 2>&1); then
      echo "FAIL: linkml-validate ${f#"$here"/}:"; echo "$out" | head -5; fail=1
    fi
  done
  [ $fail -eq 0 ] && echo "ok: linkml-validate accepts the examples and the profiles"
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
  (cd "$dir" && python3 -I -c "import json, yaml
def rj(p): return json.load(open(p, encoding='utf-8'))
def wj(p, d): json.dump(d, open(p, 'w', encoding='utf-8'), indent=2, ensure_ascii=False)
def ry(p): return yaml.safe_load(open(p, encoding='utf-8'))
def wy(p, d): yaml.safe_dump(d, open(p, 'w', encoding='utf-8'), allow_unicode=True, sort_keys=False)
PM, ST, NC = 'examples/pothole-merged/', 'examples/streetlight-open311/', 'examples/noise-confidential-source/'
TR, SS, OD = 'examples/transfer-and-referral/', 'examples/snowstorm-suspension/', 'examples/open-data-export/'
ER, UL = 'examples/emergency-redirect/', 'examples/unable-to-locate/'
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
  'd = rj(OD + D); d["openData"] = d["openData"][:2]; g = rj(OD + "donnees-quebec.geojson"); g["features"] = g["features"][:2]; wj(OD + "donnees-quebec.geojson", g); wj(OD + D, d)'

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
  'g = rj(OD + "donnees-quebec.geojson"); g["features"][1]["geometry"] = rj(OD + D)["requests"][1]["location"]["point"]; wj(OD + "donnees-quebec.geojson", g)'
case_fails features-differ 'its tags differ from the English feature \(SRQ-123\)' \
  'p = "examples/features/fr/service-requests.feature"; t = open(p, encoding="utf-8").read().replace("@SRQ-024", "@SRQ-025", 1); open(p, "w", encoding="utf-8").write(t)'
case_fails weak-digest 'names a weak digest: MD5 and SHA-1 are not used at all \(APP-062\)' \
  'd = rj(OD + D); d["media"][0]["originalDigest"]["algorithm"] = "md5"; wj(OD + D, d)'
case_fails real-email-domain 'which is not a domain reserved for documentation \(SRQ-124\)' \
  'd = rj(TR + D); d["reporters"][0]["email"] = "someone@mail.ca"; wj(TR + D, d)'

# Changes that the rules allow.
case_passes lower-query-limits-in-profile \
  'p = ry(QC); p["queryLimits"] = {"maxDays": 30, "maxResults": 500}; wy(QC, p)'
case_passes contest-within-window \
  'd = rj(SS + D); d["categories"][0]["contestWindow"] = "P1D"; wj(SS + D, d)'

if [ $fail -ne 0 ]; then
  echo "FAIL: at least one check of the examples failed"
  exit 1
fi
echo "ok: every broken copy fails for its rule"
