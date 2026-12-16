---
name: fpsot-service-requests
description: Service request rules for FPSOT software. Use when writing or reviewing code that publishes request categories, takes in service requests through any channel or the Open311 facade, assigns them to issues, merges duplicates, routes, transfers, refers, closes, reopens or contests issues, runs their targets and suspensions, keeps reporter data, publishes public pages, open data or statistics, sends notices, or emits service request events.
---

# FPSOT service requests

Summary of the FPSOT service requests specification. It adds no rules of its own.
The spec text in `spec/` wins on any difference. Each line cites its requirement ID.
The model is `model/service-requests.yaml`; concept schemes are in `vocabularies/`, profiles in `profiles/`, the facade description in `openapi/`, event schemas in `registry/events/`; `examples/check-examples.py` checks the examples in `examples/`.

Each line keeps the strength of its rule: "must" and "must not" are MUST and MUST NOT, "should" and "should not" are SHOULD and SHOULD NOT, "may" is MAY.

Other specs own dates, identifiers, geometry and the shared model definitions (DAT), parties and contacts (DMO), receipts, reference numbers, clocks, calendars, attachments, status projections and notifications (APP), owners, stalled flags, suspensions and links (CAS), bookings (APT), inspection records (PRM), concept schemes (VOC), idempotency, errors, languages and events (API), authorization (IAM), access and business events and legal holds (OBS), seals (LOG) and scenarios (TST). Cite them; never redefine them (SRQ-005).

## Scope, boundary and legal status

- Applies to software that takes in and handles service requests of a public body, in any channel; information calls, service complaints, damage claims, work orders, telephony, chatbots, dispatch and voting are out of scope (SRQ-001).
- A decision about a party goes to an application; an investigation goes to a case, handed off as `case`; field work is a `work-order` by external id; a visit with the person may be a booking (SRQ-002).
- State your conformance classes: `request-service`, `front-end`, `open311-facade`, `profile`, `operator` (SRQ-003).
- Never claim that a request, a closure or a target meets a law (SRQ-004).
- Take each part from its owner (SRQ-005); follow the pinned versions (SRQ-006); suites check output only (SRQ-007).

## Profiles

- Name the profiles of each category; each is a `ServiceRequestProfile` in `profiles/`, sources marked read (with the date in force) or `to-be-verified` (SRQ-010).
- Every value cites a source of its profile; profiles have their own SemVer (SRQ-011).
- Take the emergency number, short codes, claims routes, referral duty, languages, confidential-source bases, retention, open-data mapping and calendars from a profile; never hard-code one (SRQ-012).
- Never activate a category while a value it needs is missing, such as the emergency number of an `emergencyRedirect` category (SRQ-013).
- `core` defaults: anonymous reports allowed for public space, the 45-meter segment method, no public text or media, confidential source for enforcement, referral should, warn on duplicates, 90 days and 1000 results (SRQ-014).

## Categories

- Publish categories as one concept scheme, labels in each language as separate values, codes that never encode the tree; no category without all its labels (SRQ-020).
- A versioned `CategoryDeclaration` per category, status `draft`, `active` or `retired`, with its visibility, questions, flags, publication level, anonymity, sub-states, targets, `staleAfter`, contest window and retention class (SRQ-021).
- Questions use the six Open311 datatypes, a unique positive order, values with keys and names; `variable: false` for notes (SRQ-022).
- Retire by status and deprecation, never delete; old requests keep and show the label (SRQ-023).
- Every intake shows the emergency number; an `emergencyRedirect` category creates no request and stops; never route emergencies into requests (SRQ-024).
- Never treat a request as a claim; a `damageClaimRelevant` acknowledgment says so, with the notice period and its trigger from a profile and a claims page on the body's own domain (SRQ-025).
- A `redirectOnly` category creates no request and shows its message (SRQ-026).
- Should map each category to the seed scheme, may map to the Local Government Services List under VOC-041 to VOC-044 (SRQ-027).
- Record an automated category as `automated`; a person confirms it before it changes routing or targets; no automated advice on law or safety; no automated closure (SRQ-028).

## Requests and issues

- A `ServiceRequest` per report or patrol finding, with id, public id, reference, category and version, issue, source, channel, received instant, language and location (SRQ-030).
- Receipt record and seal under APP-040 to APP-042; the server sets the received instant and never changes it; idempotent submit (SRQ-031).
- Sources `public`, `internal-patrol`, `partner-body`, `elected-official`; patrol findings are requests; channels of APP-091, same checks everywhere (SRQ-032).
- A private reference under APP-045 and APP-046 with a second factor, and a separate random version 4 public id for Open311 and public pages; neither encodes personal data (SRQ-033).
- Record the location of the condition as a point, an address, an address id or an asset id, with its precision; always offer a way without a map (SRQ-034).
- Each request belongs to one `Issue`, which the first request creates; no issue without a request; the request shows the state of its issue (SRQ-035).
- Should show nearby open issues and offer to follow; a follower has consent and a contact, and is never published or counted as a report (SRQ-036).
- A merge or a move is the act of a person; a merge is an `IssueMerge` that moves every request with a record, closes the absorbed issue as `duplicate`, deletes nothing, and makes each reporter follow the surviving issue (SRQ-037).
- Record each handoff by kind and id (`case`, `application`, `booking`, `inspection` of a PRM-060 record on an existing permit, `work-order`); show its progress, never set it; record whether it passed the reporter record (SRQ-038).
- An agent who keys in a request is the actor and records the caller's notice choice; no channel writes to no request (SRQ-039).

## States and closures

- Seven states: `submitted`, `triaged`, `assigned`, `scheduled`, `in-progress`, `on-hold`, `closed`; sub-states sit under one state, never as a referral (SRQ-040).
- Move only along the table, each move with instant, actor (opaque id and role) and reason code (SRQ-041).
- Close with exactly one reason of `service-request-closure-reasons`; profiles refine with sub-reasons, never add; never before the first request; keep each closure (SRQ-042).
- Publish definitions of states and reasons in each language; a public note on every closure except `completed` (SRQ-043).
- Each closure carries the proof of its reason: a sub-reason for `not-responsible` and `no-further-action`; a found visit or staff photo for `not-actionable`; every request withdrawn by its reporter for `withdrawn-by-reporter`; staff-keyed, unacknowledged requests only for `entered-in-error`. `completed` carries a verification by a staff person, closed by staff: the visit, the photo, the handed-off record, a crew report that names its visit or work order, or a work order with its outside outcome; never after a visit or work order that found nothing or had no access (SRQ-044).
- Each visit is a `VisitAttempt` with its result; `unable-to-locate` names an attempt with `not-found` or `no-access`; should not close after a single `no-access` (SRQ-045).
- `duplicate` names the surviving issue and the merge; `referred-externally` names the referral; tell every reporter and follower (SRQ-046).
- Reopen from `closed` to `triaged` with actor and reason, keeping the closure, the ids, the received instant and the clocks; never a new issue or request (SRQ-047).
- Should let a reporter contest a `completed` closure within the window; a contest of the same condition reopens the issue and the closure names it; a linked issue only for another condition, with a request of the contester; a reopened closure never meets a target (SRQ-048).
- A reporter sees a `RequestStatusProjection` with a closed label list, the closure reason and note when closed, the public id, the body and the expected date; no queue, sub-state, flag or staff name (SRQ-049).

## Routing and ownership

- Publish routing rules as data, by category and published GeoJSON area, with an order, a keeper and a review date; record the rule that assigned (SRQ-050).
- A request with no match goes to a triage queue; never drop it (SRQ-051).
- Every open issue has one owner unit or queue from its opening, with no gap, following CAS-037; each change is recorded (SRQ-052).
- A `Transfer` keeps the issue, its ids, history and clocks, with a reason; never close-and-recreate; a category change stays on the same issue (SRQ-053).
- Should refer a request outside the body's competence, a profile may make it a must; the `Referral` names the receiving body and contact, closes the issue as `referred-externally` at once and tells the reporter; never "referred" and "closed" at once (SRQ-054).
- Flag `stale` after `staleAfter` without an act, or when a suspension outlives its operation; `overdue` past a due date; acts are moves, visits, handoffs and their progress, never owner changes or notes; derive `lastActAt`; raise and clear as events (SRQ-055).
- A handed-off issue stays `in-progress` while the case, application, booking or inspection runs; each progress report is an act; close it when the record ends, as `completed` by `handoff-outcome` or `no-further-action` (SRQ-057).
- Should record field results within `updateWithin` (SRQ-056).

## Service levels and statistics

- Should declare targets that follow CAS-024: the start is always the first request; the stop is `closed-completed`, `first-inspection` or `handed-off`; period, share, calendar by reference; an acknowledgment never stops a work target (SRQ-060).
- One `IssueClock` per target, starting at the first request and met at its stop event; a transfer, a category change or a reopening never restarts it (SRQ-061).
- Suspend only for a declared `Operation`, as a `TargetSuspension` with reason, operation, actor and notices, within the period, categories and area of the operation; no running during it; the due date moves by the suspended time; no silent exclusion (SRQ-062).
- Should give an `expectedAt`: the planned date or the due date of the main target (the one that stops at `closed-completed`, or the only one), marked `planned` or `target`, for the whole issue, served as `expected_datetime` (SRQ-063).
- Should publish each quarter, per category and area: requests and issues apart, closures by reason, open count and oldest age, time to first act, share within each target, reopened count (SRQ-064).
- Figures count every open issue and state their measurement rules; non-public categories as counts only; never present contact-center speed as the work (SRQ-065).
- Never rank areas by raw report counts; say that counts reflect who reports; should show patrol work apart (SRQ-066).

## Reporter privacy

- Identity and contact in a restricted `ReporterRecord`, never in the facade, public pages, open data, events or to a third party, including the person reported; reads for a recorded purpose, logged and authorized (SRQ-070).
- Use a contact only for notices and questions on the request (SRQ-071).
- Accept anonymous reports for public space unless the declaration says why not; state the assurance level; tell a person with no contact that no notice will follow (SRQ-072).
- In an `enforcementCapable` category the reporter is a confidential source; each disclosure decision records who, when, the profile basis, reasons and outcome (SRQ-073).
- Never store the reporter's own location apart unless given as such; read photo metadata only with consent, as a suggestion (SRQ-074).
- Should watch repeated reports against one person or property (SRQ-075).
- Retain by part (request facts, reporter data, media, call audio) under profile rules; destroy reporter data apart; a claim or lawsuit places a legal hold; a law that sets only a floor is `periodKind: minimum`, and disposal follows the schedule, not the floor (SRQ-076).
- A handoff from an `enforcementCapable` category passes the facts without the reporter record, unless a CAS-094 confidentiality order covering the identity or a prior disclosure decision allows it, and names that order or decision (SRQ-077).

## Public view and open data

- Public pages, the facade and open data hold only the whitelist: public ids, category, generalized location, received date, state and its date, closure reason and note, channel, responsible body, expected date; never a private or staff-only category (SRQ-080).
- Generalize by publication level (`exact`, `segment`, `area`, `none`) and the method of a profile or core, at least its least distance (20 m in core) from each point given; one location per issue; no street number in a generalized address; `exact` publishes the staff-placed or asset location, never a reporter's point as given; dwelling-tied categories at `segment` or less precise (SRQ-081).
- Text and media go public only when the category allows and a person approved; moderation states with reasons; keep originals; a `media_url` is a published rendition of the request's or issue's media item (SRQ-082).
- Keep originals byte for byte in a restricted store; public renditions have their own digest and no metadata; should blur faces and plates (SRQ-083).
- Open data uses `OpenDataRecord`, declares license, refresh (a duration, or `as-needed`, `irregular`, `not-planned`) and method in `OpenDataExport`, one row per request with its issue public id, every request of a public category included, a withheld count for each other category; a profile may map it to a standard (SRQ-084).

## Notifications and language

- Acknowledge each request under APP-043 and APP-044 with reference, public id, received instant, body, expected date and, where flagged, the claims note (SRQ-090).
- Notify each reporter and follower of each label change and each closure with reason and note, including duplicates and referrals (SRQ-091).
- Notices follow APP-084 to APP-087; a person can follow or unfollow; never name another reporter or count reports (SRQ-092).
- Store the chosen language; notices use it when the profile allows, else the first language; another language rests on a profile rule; the designation language names the category (SRQ-093).
- Labels and templates exist in each language of the profile, as separate values (SRQ-094).
- Meet ACC-001 and ACC-002; maps have a text alternative and are never the only way; keep a channel that is not digital unless the profile cites a law for a digital route only (SRQ-095, APP-093).

## Open311 facade

- Offer Open311 GeoReport v2 in JSON under `/open311/v2/`, XML optional, from the same records (SRQ-100).
- `discovery`, `services`, service definitions, `requests` and `requests/{id}` must; `POST requests` should; `tokens` must not; `servicerequestupdates` may; every endpoint accepts `jurisdiction_id`; no `POST` means no `POST` in the OpenAPI and `405` (SRQ-101).
- The listed exemptions from API rules only; every other API rule applies; `api_key` only in a `POST` body, never from a query (SRQ-102, API-091).
- `services.json` lists active public categories only, never emergency or redirect ones, with code, label, definition, metadata, `realtime`, keywords and group (SRQ-103).
- Service definitions map each question to an attribute (SRQ-104).
- `POST` runs the same checks; contact goes to the reporter record; never store `device_id` or `account_id`; answer only `service_request_id` (the public id) and `service_notice` (SRQ-105).
- `requests` hold only the whitelist in Open311 form; private categories never appear and get 404 (SRQ-106).
- `status` is `closed` for a closed issue and `open` otherwise, nothing else; closed `status_notes` give the closure reason (SRQ-107).
- Should accept `extensions=true`: `status_code`, `closure_reason`, `issue_id`, `duplicate_of`, `expected_kind`, public `notes` (SRQ-108).
- At most 90 days and 1000 results, or lower profile limits; 400 beyond; ids override; status filter; page may (SRQ-109).
- `locale`, then `Accept-Language`, else the first profile language; `Content-Language` on each response (SRQ-110).
- Errors as an array of code and description; 400, 403, 404; a `POST` to an emergency category gets 400 with the emergency number (SRQ-111).
- Publish the OpenAPI description, list the facade, announce its removal (SRQ-112).

## Interfaces, events and conformance

- Create requests, moves, merges, transfers, referrals, attempts and closures with `POST` and `Idempotency-Key`; `If-Match` on changes; never `DELETE` a closure, merge or withdrawal; search personal data by `POST` (SRQ-120).
- Send the sixteen CloudEvents types of the table, data per `registry/events/`, subject the issue (or the operation, or the redirect), ids, codes and instants only, actor by opaque id and role, also as business events (SRQ-121).
- Hand each record to its owner; never set the state of a case, application, booking or work order (SRQ-122).
- Suites hold categories, routing rules, requests, issues, merges, transfers, referrals, closures, facade answers, open data and bilingual scenarios; should test events against their schemas (SRQ-123).
- Synthetic data only (SRQ-124).
- A migration carries open issues with their whole history, and their states keep changing; a replacement passes the same suite (SRQ-125).
- May offer adapters that map each claimed requirement (SRQ-126).
