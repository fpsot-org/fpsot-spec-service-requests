# Changelog

All notable changes to this specification are listed here.
The format follows [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/),
and versions follow [Semantic Versioning 2.0.0](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] - 2026-12-16

### Changed (breaking)

- SRQ-084: an open-data export declares its license, its refresh and the generalization method of its locations in the new class `OpenDataExport`, in the slot `openDataExport` of the container, and `examples/check-examples.py` refuses rows of open data with no declaration. A container with rows and no declaration, which the check accepted, is now refused. The example `open-data-export/` now declares its export.
- SRQ-063: the main target is the target of the category whose stop event is `closed-completed`, or the only target of a category that has one, and a category with neither gives no target as the expected date. The rule itself now holds that definition; of several targets that stop at `closed-completed`, the main target is the one whose due date comes first. The check refuses an expected date of the kind `target` that is not the due date of the main target, where it accepted the due date of any target.
- SRQ-093: the check refuses a reporter served in a language other than the first language of the profiles of its category when its `languageBasis` names no language rule of those profiles. The rule is unchanged; a record that broke it and that the check accepted is now refused.

### Changed

- SRQ-038 and SRQ-057: the new handoff kind `inspection` names an inspection record of the permits specification on a permit that exists, under PRM-060 and PRM-063 of permits v0.2.0, which accepts an inspection that an issue handed off, and the issue stays `in-progress` while the inspection runs, as it does for a case, an application or a booking. The enumeration `RequestHandoffKind` and the event `org.fpsot.service-requests.handoff.created` carry the new value. A report of works with no permit still hands off as a `case`, under PRM-094. SRQ-122 sends works under a permit to an inspection, and the request service sets the state of no record that it hands off.
- SRQ-084: the refresh of the export is a duration under DAT-020, or `as-needed`, `irregular` or `not-planned` when the export has no period, the codes of the scheme `refresh-frequencies` of the integrations specification that carry no duration. An informative paragraph points at the open data page of the integrations specification, where INT-092 maps the export onto DCAT.
- SRQ-052: the owner of an issue follows CAS-037, which names a person or a queue of a unit for a case, instead of being set by it.
- SRQ-076: a retention rule whose law sets only the least time that a part stays carries `periodKind: minimum`, in the new optional slot of `PartRetentionRule`, and its disposition follows the schedule of the body, never the end of that least time. The rule `privacy-floor-reporter` of `profiles/ca-federal.yaml`, the floor of two years of SOR/83-508 s. 4, is now a minimum, so it no longer reads as destroy at two years.
- SRQ-095: a body that runs a digital intake keeps a channel that is not digital, unless its profile cites a law that allows a digital route only, as APP-093 allows.
- SRQ-102 and SRQ-110: the facade lists API-073 among its exemptions, since the `locale` parameter of a request comes before `Accept-Language`, and SRQ-110 says that `locale` wins when a request carries both.
- Row SRQ-025 of `jurisdictions/ca/qc.yaml` cites articles 585 and 586 of the Cities and Towns Act for the suit within six months, as the research read them.
- The model imports release v0.2.0 of the data types model, release v0.1.2 of the party model, release v0.3.0 of the applications model and release v0.2.0 of the case model; their copies replace the files in `model/imports/` unchanged. The opaque id, the semantic version, the language tag, the jurisdiction code, the profile source and `Any` now come from the shared definitions of the data types model (DAT-090 to DAT-098), with the same codes and patterns or wider ones, so every record that was valid stays valid. A notice may now record the delivery status `sent` of applications v0.3.0. No fixture needed a change for the new rules of the imported models: none holds a closed application file, a contact attempt, a letter by post, an acting party with an authority check or a deemed decision link.
- The `examples` job of the continuous integration installs its tools with the action `setup-example-tools` of `fpsot-org/GitHub-Actions`, and `examples/test-examples.sh` validates the examples and the profiles against the LinkML model and checks the concept schemes with rdflib. With `FPSOT_EXAMPLE_TOOLS=required`, which that action sets, a missing LinkML, rdflib or pyshacl fails the run instead of skipping a step. This closes the known gap of release 0.1.0 on the continuous integration, and the gap on the copy of applications v0.1.1.
- The pages cite applications v0.3.0, case v0.2.0, appointments v0.2.0, data types v0.2.0, data models v0.1.2, permits v0.2.0 and integrations v0.2.0. The inspection handoff needs permits v0.2.0: permits v0.1.0 refuses a complaint inspection that names no case.
- The model is version 0.2.0.

### Added

- The example `site-inspection-handoff/`: mud from a work site, handed off to an inspection of its permit while the issue stays in progress, with its event.
- Checks of the inspection handoff, the export declaration and its refresh, the language basis and the main target, with 9 broken copies and 2 accepted copies in `examples/test-examples.sh`; one of them gives the later of two targets that stop at `closed-completed`.

### Fixed

- The archived copy of the Act respecting access to documents held by public bodies (A-2.1) is the capture of 2026-09-18: the later capture replays as a refused page.
- The two orders of the Information and Privacy Commissioner of Ontario link to their archived copies, since the decisions site now refuses automated readers.
- The archived copy of the Municipal Powers Act (C-47.1) is the capture of 2026-02-27: the later capture replays as a refused page.

## [0.1.0] - 2026-12-10

### Added

- Scope, boundary, conformance classes, legal status, owners of the parts and conformance SRQ-001 to SRQ-007: reports of a condition of public space and requests for a routine public service, in any channel; a decision about a party goes to an application, an investigation to a case, field work to a work order and a visit with the person to a booking; the classes `request-service`, `front-end`, `open311-facade`, `profile` and `operator`; no claim that a request, a closure or a target meets a law; each part taken from the specification that owns it; pinned versions; suites that check output only.
- Jurisdiction profiles SRQ-010 to SRQ-014: profile files with sources marked read or to be verified; dated values and profile versions; no emergency number, short code, claims route, referral duty, language rule, confidential-source basis, retention rule, open-data mapping or calendar in the core; a category that waits while a value of a law that it needs is missing; core defaults of anonymous reports for public space, the 45-meter segment method of Montréal that keeps at least 20 meters from each point given, the sub-reasons under not-responsible and no-further-action, no public text or media, a confidential source in a category that can lead to enforcement, a referral that a body should make, a warning on duplicates and a query of 90 days and 1000 requests. The claims route of a profile holds the notice period and the event that starts it, and each body names its own claims page on its domain. Profiles `core`, `ca-federal` (Official Languages Act, Access to Information Act, Privacy Act and its regulations, Telecom Decision CRTC 2004-71) and `ca-qc` (Cities and Towns Act, Municipal Code, Civil Code, access act, Charter of the French language, archives act, the municipal retention schedule of BAnQ, CRTC 2004-71, and the open-data standard of Données Québec) in `profiles/`.
- Categories SRQ-020 to SRQ-028: a concept scheme of each body with labels in each language as separate values; a versioned declaration per category with its visibility, questions, flags, publication level, anonymity, sub-states, targets, stale time, contest window and retention class; the six datatypes of Open311; retirement by deprecation; an emergency redirect that creates no request; a request that is never a claim, with the claims route of a profile; redirect categories; a seed scheme of twenty categories, twelve of them mapped to the Local Government Services List; automated help that a person confirms and that never advises or closes.
- Requests and issues SRQ-030 to SRQ-039: one request per report, with its receipt, its source and its channel; a private reference and a separate public id; the location of the condition; one issue per condition, which carries the state; duplicate prevention and following; merges by a person that move every request, close the absorbed issue as duplicate and delete nothing; handoffs to cases, applications, bookings and work orders, which record whether they passed the reporter record; no issue without a request; assisted channels.
- States and closures SRQ-040 to SRQ-049: seven core states with sub-states and their moves; a closed list of nine closure reasons with published definitions and public notes; the proof that each reason needs, with a sub-reason of a profile for not-responsible and no-further-action; the verification of completed work by a person of the staff, with the outcome of a work order; visit attempts behind unable-to-locate; duplicates and referrals with their notices; reopenings that keep the closure; contests that reopen the issue and never count as met; the status that a reporter sees.
- Routing and ownership SRQ-050 to SRQ-057, with an owner from the opening of the issue, a last act derived from the records, and handed-off issues that stay in progress and close when their record ends; service levels and statistics SRQ-060 to SRQ-066, with every clock started at the first request and suspensions bound to their operation; reporter privacy SRQ-070 to SRQ-077, with handoffs that pass no confidential source; public view and open data SRQ-080 to SRQ-084, with a least distance for each generalization method, one location per issue, no street number in a generalized address, media addresses bound to moderated renditions and a count of withheld requests; and notifications and language SRQ-090 to SRQ-095.
- Open311 facade SRQ-100 to SRQ-112, with the OpenAPI description `openapi/open311-facade.yaml`: `jurisdiction_id` on every endpoint, `405` for a facade with no `POST`, and `api_key` in the body of a `POST` only. The facade needs thirteen rules, so conformance starts at SRQ-120.
- Interfaces, events and conformance SRQ-120 to SRQ-126, with sixteen CloudEvents types whose data names the actor by an opaque id and a role, and their schemas in `registry/events/`.
- Informative pages on the alignment with Open311 GeoReport v2 and its extensions, FixMyStreet and the adapter of mySociety, Signalen, DansMaRue, SeeClickFix, Mark-a-Spot, DIGIT, the Local Government Services List, CPSV-AP and the open data of cities; and on questions for counsel.
- The LinkML model `model/service-requests.yaml`, which imports the data types, party, applications and case models; four concept schemes in `vocabularies/`, each with its Turtle source, its JSON-LD and CSV files generated from it, and a note that says whether a minor release can add concepts; `vocabularies/check-scheme.py` is an unchanged copy of the checker of the vocabularies specification v0.1.0.
- The state diagram of an issue and the status mapping of the facade in `diagrams/`, in English and French.
- Synthetic examples in `examples/`: a pothole that two people reported, merged into one issue and closed after an inspection; a streetlight out through the Open311 facade, with the answers of the facade; a noise complaint of a confidential source handed off to a case without its reporter, with the progress of the case and a refused disclosure; an internal transfer that keeps the clock and a referral to another body; a snow operation that suspends targets, and a contest that reopens a closed issue; an open-data export with generalized locations, its Données Québec mapping and its statistics; a gas smell that the emergency redirect stops; a closure as unable-to-locate with its attempts. A check, its test of 124 broken copies and 5 accepted copies, and scenarios in English and French run in the `examples` job of the continuous integration.
- Comparison data with international rows and rows for Canada, Québec, Ontario as a benchmark, and France.
- How-to guide that takes a body through the specification.

### Known gaps

- The model imports the case model, which imports applications v0.1.1, so the model imports that copy too and not applications v0.2.0; a second, different copy of the applications model would define its classes twice.
- The applications model holds an acting party that needs the party whose file it is. An anonymous request has none, so this model names its actor by an opaque id and a role only.
- A routing rule and an operation name their area by the address of a published GeoJSON polygon, since the LinkML validator refuses nested arrays in a slot of any type.
- Every French article is to be verified. The Ontario texts were read in the Word exports of e-Laws, and O. Reg. 239/02 in a consolidation of 2018.
- Several archived copies of the Québec texts and of the Local Government Services List are older than the text read, and no later copy exists; the references and the profiles say so for each one.
- The check computes no street segment, so it shows only that a generalized point keeps the least distance of its method from each point given, that the method is one of a profile, and that one issue has one location.
- The `examples` job installs neither LinkML nor rdflib, so the continuous integration runs neither `linkml-validate` nor the checks of the concept schemes; `examples/test-examples.sh` runs both where they are installed.

[Unreleased]: https://github.com/fpsot-org/fpsot-spec-service-requests/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/fpsot-org/fpsot-spec-service-requests/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/fpsot-org/fpsot-spec-service-requests/releases/tag/v0.1.0
