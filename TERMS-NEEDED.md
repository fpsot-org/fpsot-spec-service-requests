# Terms needed

Entries in the format of `termbase/terms.yaml` of fpsot-spec-writing, for a pull request to the term base.
The pages of this specification write these terms in plain text for now, and will use the term attributes once the term base has them.
French forms marked "to confirm" have no record that the writer could check in the Grand dictionnaire terminologique (GDT) of the Office québécois de la langue française or in TERMIUM Plus.
French forms that come from a French text that the research read say so in their source.
The term base already holds *case*, *case owner*, *stalled case*, *suspension*, *clock*, *reference number*, *status projection*, *acknowledgment*, *service standard*, *deploying body*, *conformance class*, *jurisdiction profile*, *legal hold*, *retention class*, *redaction*, *booking*, *case link* and *confidentiality order*, which these pages reuse.

## Decisions for the lead (provisional French forms)

1. **service request → « requête de service »**, short form « requête », as call 1 of Plan 21 approved. No OQLF or TERMIUM record exists for *service request*. Montréal calls its 311 dataset « Requêtes 311 » and Données Québec names its standard « Requêtes citoyennes 311 ». The site label is « Requêtes ».
2. **issue → « problème signalé »**: the condition in one place that one or more requests report. *Situation signalée* is the plainer candidate, and Paris says *anomalie signalée*. The model and the codes say `Issue`. To confirm.
3. **reporter → « auteur du signalement »**, short form « auteur ». Montréal says *requérant* for the person who makes a request; *auteur* keeps the link with *signalement*, the act of reporting (call 1). The lead may prefer an epicene form, such as « personne qui signale ». To confirm.
4. **referral → « renvoi »**, and the closure reason `referred-externally` → « Renvoyée à un autre organisme ». The case specification already says « transmission » for a *handoff*, so a referral needs another word. Article L114-2 of the French code says that the administration *transmet* the request. To confirm.
5. **follower → « personne abonnée »**. FixMyStreet calls it an alert or a subscription. To confirm.
6. **whitelist → « liste d’autorisation »**, the list of the only fields that a public output may hold (SRQ-080). *Liste blanche* is the common candidate. To confirm with the GDT.
7. **Open311 GET → « consultation »**. The French facade page says « consultation » for a query of `requests.json`, so that « requête » keeps the meaning of a service request.
8. **flag → « indicateur »**, as for the flags `stale` and `overdue`. « Signalement » would clash with the act of reporting.
9. **intake redirect → « réorientation »**, the record of an intake that an emergency or a redirect category stopped (SRQ-024, SRQ-026). To confirm.
10. **Seed categories.** The French labels « Dépôt sauvage », « Affichage sauvage », « Détritus », « Puisard obstrué » and « Déjections canines » follow common Québec usage, and are to be confirmed with the GDT. « Réverbère », « Nid-de-poule » and « Déneigement » follow GDT 17035494, 8352451 and 19019101 (call 1).
11. **Source labels.** The concept scheme `service-request-sources` labels `elected-official` « Élu », a masculine generic. The lead may prefer « Personne élue » under the OQLF guidance on epicene writing.
12. **Class names.** The model names its closure reasons `RequestClosureReason`, its owner change `IssueOwnerChange` and its actor `SrqActor`, since the imported case and applications models already hold `ClosureReason`, `OwnerChange` and `ActingParty`. `ActingParty` needs the party whose file it is, and an anonymous request has none.
13. **Concept scheme dates.** The Turtle sources of the four schemes carry `dct:modified` 2026-12-09 and `dct:publisher` <https://fpsot.org/>, which VOC-035 and VOC-053 ask for; the release should set the date of the tag. The closure reasons, the sources and the publication levels are closed lists, since the rules name each code; the seed scheme is open (VOC-037).
14. **Ontario.** The comparison data puts Ontario in `jurisdictions/ca/on.yaml`, a subdivision file, as the benchmark that the plan asked for. Ontario has no profile.
15. **merge → « fusion »**, verb « fusionner », for the merge of two issues (SRQ-037). The case specification says « jonction » for the joinder of cases, which is another act, so the French pages use « fusion » throughout. To confirm.
16. **closure sub-reason → « sous-motif de fermeture »**, the refinement of a closure reason from a list of a profile (SRQ-042, SRQ-044). To confirm.
17. **least distance → « distance minimale »**, the distance that a generalization method keeps between a published point and each point given (SRQ-081). To confirm.

```yaml
  - id: service-request
    kind: term
    en: {full: "service request", definition: "A report of a condition of public space, or a request for a routine public service, that leads to work and never to a decision about the person who reports."}
    fr: {full: "requête de service", definition: "Signalement d’une situation de l’espace public, ou demande d’un service public courant, qui mène à des travaux et jamais à une décision sur la personne qui signale."}
    source: {name: "FPSOT service requests specification, SRQ-001 and SRQ-030; French form after the open data of Montréal and the standard Requêtes citoyennes 311 of Données Québec; see decision 1", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: report
    kind: term
    en: {full: "report", definition: "The act of telling a public body about a condition of public space, such as a pothole or a streetlight out."}
    fr: {full: "signalement", definition: "Fait de faire connaître à un organisme public une situation de l’espace public, comme un nid-de-poule ou un réverbère éteint."}
    source: {name: "FPSOT service requests specification, SRQ-030; French form after the dataset Dans Ma Rue, anomalies signalées, of the Ville de Paris; to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: reporter
    kind: term
    en: {full: "reporter", definition: "The person who reports a condition, whose identity and contact stay in a restricted record."}
    fr: {full: "auteur du signalement", definition: "Personne qui signale une situation, dont l’identité et les coordonnées restent dans une fiche à accès restreint."}
    source: {name: "FPSOT service requests specification, SRQ-070; French form to confirm, see decision 3", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: issue
    kind: term
    en: {full: "issue", definition: "The condition in one place that one or more service requests report, which carries the state, the owner and the clock."}
    fr: {full: "problème signalé", definition: "Situation en un lieu que signalent une ou plusieurs requêtes de service, et qui porte l’état, le titulaire et le décompte."}
    source: {name: "FPSOT service requests specification, SRQ-035; French form to confirm, see decision 2", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: follower
    kind: term
    en: {full: "follower", definition: "A person who chose to receive the notices of an issue, with consent and a contact."}
    fr: {full: "personne abonnée", definition: "Personne qui a choisi de recevoir les avis d’un problème signalé, avec son consentement et ses coordonnées."}
    source: {name: "FPSOT service requests specification, SRQ-036; French form to confirm, see decision 5", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: category-declaration
    kind: term
    en: {full: "category declaration", definition: "The versioned settings of one category of service requests, such as its questions, its flags, its publication level and its targets."}
    fr: {full: "déclaration de catégorie", definition: "Paramètres versionnés d’une catégorie de requêtes de service, comme ses questions, ses indicateurs, son niveau de publication et ses cibles."}
    source: {name: "FPSOT service requests specification, SRQ-021; French form to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: closure-reason
    kind: term
    en: {full: "closure reason", definition: "One code of a closed list that says why an issue closed, such as completed, duplicate or unable to locate."}
    fr: {full: "motif de fermeture", definition: "Code d’une liste fermée qui dit pourquoi un problème signalé a été fermé, comme travaux faits, doublon ou introuvable."}
    source: {name: "FPSOT service requests specification, SRQ-042, after the closure reasons of CAS-034; French form to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: merge
    kind: term
    en: {full: "merge", definition: "The act of a person who moves every request of an issue to another issue of the same condition, and closes the first as a duplicate without deleting anything."}
    fr: {full: "fusion", definition: "Acte d’une personne qui déplace chaque requête d’un problème signalé vers un autre problème signalé de la même situation, et ferme le premier comme doublon sans rien supprimer."}
    source: {name: "FPSOT service requests specification, SRQ-037; French form to confirm, see decision 15", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: closure-sub-reason
    kind: term
    en: {full: "closure sub-reason", definition: "A code from a list of a profile that refines a closure reason, such as private property under not responsible."}
    fr: {full: "sous-motif de fermeture", definition: "Code d’une liste d’un profil qui précise un motif de fermeture, comme un terrain privé sous non responsable."}
    source: {name: "FPSOT service requests specification, SRQ-042 and SRQ-044; French form to confirm, see decision 16", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: visit-attempt
    kind: term
    en: {full: "visit attempt", definition: "One visit or inspection of a reported condition, with its result: found, not found or no access."}
    fr: {full: "tentative de visite", definition: "Visite ou inspection d’une situation signalée, avec son résultat : constatée, introuvable ou sans accès."}
    source: {name: "FPSOT service requests specification, SRQ-045; French form to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: closure-contest
    kind: term
    en: {full: "closure contest", definition: "The objection of a reporter to a closure as completed, which reopens the issue, or opens a linked issue for another condition."}
    fr: {full: "contestation de la fermeture", definition: "Objection d’un auteur à une fermeture pour travaux faits, qui rouvre le problème signalé, ou en ouvre un autre lié pour une autre situation."}
    source: {name: "FPSOT service requests specification, SRQ-048; French form to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: routing-rule
    kind: term
    en: {full: "routing rule", definition: "Published data that says which unit takes the issues of a category in an area."}
    fr: {full: "règle d’acheminement", definition: "Données publiées qui disent quelle unité prend les problèmes signalés d’une catégorie dans un secteur."}
    source: {name: "FPSOT service requests specification, SRQ-050; French form to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: triage-queue
    kind: term
    en: {full: "triage queue", definition: "The queue of a body that takes each request that no routing rule matches."}
    fr: {full: "file de tri", definition: "File d’un organisme qui reçoit chaque requête qu’aucune règle d’acheminement ne vise."}
    source: {name: "FPSOT service requests specification, SRQ-051; French form to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: transfer
    kind: term
    en: {full: "transfer", definition: "The move of an issue to another unit of the same body, which keeps the issue, its history and its clock."}
    fr: {full: "transfert interne", definition: "Passage d’un problème signalé à une autre unité du même organisme, qui garde le problème, son historique et son décompte."}
    source: {name: "FPSOT service requests specification, SRQ-053; French form to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: referral
    kind: term
    en: {full: "referral", definition: "The sending of an issue to another body that is competent, which closes the issue at the sending body and tells the reporter."}
    fr: {full: "renvoi", definition: "Envoi d’un problème signalé à un autre organisme compétent, qui ferme le problème chez l’organisme qui l’envoie et en avise l’auteur."}
    source: {name: "FPSOT service requests specification, SRQ-054, after article L114-2 of the code des relations entre le public et l'administration, read in a reproduction, to be verified; French form to confirm, see decision 4", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: service-target
    kind: term
    en: {full: "service target", definition: "A target of a category of service requests: a start event, a stop event, a period and the share of issues that should meet it."}
    fr: {full: "cible de service", definition: "Cible d’une catégorie de requêtes de service : un événement de départ, un événement d’arrêt, une période et la part des problèmes qui devraient la respecter."}
    source: {name: "FPSOT service requests specification, SRQ-060, after the service standard of CAS-024; French form to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: declared-operation
    kind: term
    en: {full: "declared operation", definition: "An operation that a body declares for a period and an area, such as a snowstorm, which may suspend the targets of its categories."}
    fr: {full: "opération déclarée", definition: "Opération qu’un organisme déclare pour une période et un secteur, comme une tempête de neige, qui peut suspendre les cibles de ses catégories."}
    source: {name: "FPSOT service requests specification, SRQ-062; French form to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: expected-date
    kind: term
    en: {full: "expected date", definition: "The instant by which a body expects to meet the target of an issue, which says whether it is a planned date or the due date of a target."}
    fr: {full: "date prévue", definition: "Instant auquel un organisme prévoit d’atteindre la cible d’un problème signalé, en précisant s’il s’agit d’une date planifiée ou de l’échéance d’une cible."}
    source: {name: "FPSOT service requests specification, SRQ-063; French form to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: reporter-record
    kind: term
    en: {full: "reporter record", definition: "The restricted record that holds the identity and contact of a reporter or a follower, apart from the facts of the request."}
    fr: {full: "fiche de l’auteur", definition: "Donnée à accès restreint qui contient l’identité et les coordonnées d’un auteur ou d’une personne abonnée, à part des faits de la requête."}
    source: {name: "FPSOT service requests specification, SRQ-070; French form to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: confidential-source
    kind: term
    en: {full: "confidential source", definition: "A person who gave information about a possible breach of a law or a by-law, whose identity a body keeps from disclosure."}
    fr: {full: "source confidentielle d’information", definition: "Personne qui a donné de l’information sur un possible manquement à une loi ou à un règlement, et dont un organisme protège l’identité."}
    source: {name: "Loi sur l'accès aux documents des organismes publics et sur la protection des renseignements personnels, RLRQ, c. A-2.1, article 28 (official French form); Access to Information Act, paragraph 16(1)(c)", url: "https://www.legisquebec.gouv.qc.ca/fr/document/lc/A-2.1", checked: "2026-12-08"}
  - id: publication-level
    kind: term
    en: {full: "publication level", definition: "How precise the public location of a request of a category may be: exact, street segment, area or none."}
    fr: {full: "niveau de publication", definition: "Précision permise du lieu public d’une requête d’une catégorie : exact, tronçon de rue, secteur ou aucun."}
    source: {name: "FPSOT service requests specification, SRQ-081; French form to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: least-distance
    kind: term
    en: {full: "least distance", definition: "The distance that a generalization method keeps, at a minimum, between a published point and each point that a reporter gave."}
    fr: {full: "distance minimale", definition: "Distance qu’une méthode de généralisation garde au moins entre un point publié et chaque point qu’un auteur a donné."}
    source: {name: "FPSOT service requests specification, SRQ-081; French form to confirm, see decision 17", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: whitelist
    kind: term
    en: {full: "whitelist", definition: "The list of the only fields that a public page, the Open311 facade and open data may hold."}
    fr: {full: "liste d’autorisation", definition: "Liste des seuls champs que peuvent contenir une page publique, la façade Open311 et les données ouvertes."}
    source: {name: "FPSOT service requests specification, SRQ-080; French form to confirm, see decision 6", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: emergency-redirect
    kind: term
    en: {full: "emergency redirect", definition: "The flag of a category, such as a gas smell, whose intake shows the emergency number and stops, and creates no request."}
    fr: {full: "réorientation d’urgence", definition: "Indicateur d’une catégorie, comme une odeur de gaz, dont la réception affiche le numéro d’urgence et s’arrête, sans créer de requête."}
    source: {name: "FPSOT service requests specification, SRQ-024, after Telecom Decision CRTC 2004-71; French form to confirm, see decision 9", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: claims-route
    kind: term
    en: {full: "claims route", definition: "Where and how a person claims damages from a public body, with the notice period and the event that starts it, which a service request never replaces."}
    fr: {full: "voie de réclamation", definition: "Où et comment une personne réclame des dommages à un organisme public, avec le délai d’avis et l’événement qui le fait courir, qu’une requête de service ne remplace jamais."}
    source: {name: "FPSOT service requests specification, SRQ-025, after article 585 of the Loi sur les cités et villes; French form to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: open311-facade
    kind: term
    en: {full: "Open311 facade", definition: "An interface that serves service requests in the form of Open311 GeoReport v2, mapped from the records of the service."}
    fr: {full: "façade Open311", definition: "Interface qui sert les requêtes de service sous la forme d’Open311 GeoReport v2, à partir des données du service."}
    source: {name: "FPSOT service requests specification, SRQ-100; French form to confirm", url: "https://github.com/fpsot-org/fpsot-spec-service-requests", checked: "2026-12-09"}
  - id: pothole
    kind: term
    en: {full: "pothole", definition: "A hole in the surface of a road."}
    fr: {full: "nid-de-poule", definition: "Trou dans la chaussée d’une route."}
    source: {name: "Grand dictionnaire terminologique, nid-de-poule (English: pothole)", url: "https://vitrinelinguistique.oqlf.gouv.qc.ca/fiche-gdt/fiche/8352451/nid-de-poule", checked: "2026-12-08"}
  - id: streetlight
    kind: term
    en: {full: "streetlight", definition: "A lamp on a post that lights a street."}
    fr: {full: "réverbère", definition: "Appareil d’éclairage sur un poteau qui éclaire une rue."}
    source: {name: "Grand dictionnaire terminologique, réverbère (English: street lamp, street light); lampadaire is a floor lamp in the GDT", url: "https://vitrinelinguistique.oqlf.gouv.qc.ca/fiche-gdt/fiche/17035494/reverbere", checked: "2026-12-08"}
  - id: snow-removal
    kind: term
    en: {full: "snow removal", definition: "The clearing of snow from streets and sidewalks, from plowing to hauling."}
    fr: {full: "déneigement", definition: "Enlèvement de la neige des rues et des trottoirs, du déblaiement au transport."}
    source: {name: "Grand dictionnaire terminologique, déneigement (English: snow removal, snow clearing)", url: "https://vitrinelinguistique.oqlf.gouv.qc.ca/fiche-gdt/fiche/19019101/deneigement", checked: "2026-12-08"}
```
