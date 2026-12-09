# language: fr
# SPDX-License-Identifier: Community-Spec-1.0
# Scénarios de la spécification FPSOT sur les requêtes de service (SRQ-123), sur les fichiers
# synthétiques de examples/. Chaque scénario indique ses dates, ses états et ses identifiants
# publics, et la version anglaise contient les mêmes étapes avec les mêmes valeurs entre guillemets
# (TST-032).
Fonctionnalité: Tenir les requêtes de service d’un organisme public, du signalement à la fermeture

  @SRQ-035 @SRQ-037 @SRQ-044 @SRQ-091
  Scénario: Deux personnes signalent un même nid-de-poule, et une personne réunit leurs signalements en un seul problème
    Étant donné la requête "01000001-5a1e-4001-9001-0000000003e9" reçue le "2026-11-02T13:05:00Z" dans la catégorie "pothole"
    Et la requête "01000002-5a1e-4002-9001-0000000003ea" reçue par téléphone le "2026-11-03T14:20:00Z" sur son propre problème
    Quand l’agent "agent-voirie-0042" fusionne ce problème dans "010001f5-5a1e-41f5-9001-0000000005dd" le "2026-11-03T16:00:00Z"
    Alors le problème absorbé est fermé avec le motif "duplicate", et son auteur suit le problème conservé
    Quand l’inspecteur "inspecteur-0107" constate la réparation le "2026-11-05T16:45:00Z"
    Alors le problème est fermé avec le motif "completed" et la vérification "inspection"
    Et les deux auteurs reçoivent l’avis de fermeture

  @SRQ-033 @SRQ-105 @SRQ-106 @SRQ-107 @SRQ-108
  Scénario: Un réverbère éteint signalé par la façade Open311
    Étant donné que le client "appli-quartier" envoie le code de service "streetlight-out" avec un identifiant d’appareil
    Quand la façade répond avec l’identifiant de requête "02000001-5a1e-4001-9002-0000000007d1"
    Alors la requête ne garde aucun identifiant d’appareil, et seule la fiche de l’auteur garde le courriel
    Et une consultation avec extensions montre l’état "open", les notes "Planifiée" et le code d’état "scheduled"

  @SRQ-073 @SRQ-038 @SRQ-106
  Scénario: Une plainte pour bruit d’une source confidentielle devient une affaire
    Étant donné la requête "03000001-5a1e-4001-9003-000000000bb9" dans la catégorie privée "noise"
    Quand l’inspecteur "inspecteur-0055" transmet le problème comme "case" le "2026-11-19T15:00:00Z"
    Et une demande de communication de la source est refusée le "2026-11-24T15:00:00Z" selon "access-act-art-28"
    Alors la façade et les données ouvertes ne montrent jamais la requête

  @SRQ-053 @SRQ-054 @SRQ-061
  Scénario: Un transfert garde le décompte, et un renvoi ferme le problème ici
    Étant donné le problème "040001f5-5a1e-41f5-9004-000000001195" dont le décompte "clear" a commencé le "2026-11-06T12:00:00Z"
    Quand l’agent "agent-voirie-0042" le transfère à l’unité des parcs le "2026-11-06T15:00:00Z" pour "park-property"
    Alors le décompte garde son début, et son échéance reste le "2026-11-11T12:00:00Z"
    Quand le problème "040001f6-5a1e-41f6-9004-000000001196" est renvoyé le "2026-11-07T15:00:00Z" à "MTF-0001"
    Alors il est fermé avec le motif "referred-externally", et son auteur apprend où s’adresser

  @SRQ-062 @SRQ-063
  Scénario: Une opération de déneigement suspend les cibles de déneigement
    Étant donné le problème "050001f6-5a1e-41f6-9005-00000000157e" dont la cible "clear" de "P2D" a commencé le "2026-12-14T09:30:00Z"
    Quand l’opération "deneigement-2026-12-14" suspend le décompte du "2026-12-14T10:00:00Z" au "2026-12-16T22:00:00Z"
    Alors chaque auteur reçoit un avis de "suspension"
    Et l’échéance et la date prévue passent au "2026-12-18T21:30:00Z"

  @SRQ-080 @SRQ-081 @SRQ-084 @SRQ-065
  Scénario: Une exportation de données ouvertes généralise les lieux proches d’une habitation
    Étant donné la requête "06000002-5a1e-4002-9006-000000001772" dans la catégorie "missed-collection" au niveau "segment"
    Quand l’organisme exporte ses données ouvertes le "2026-12-01T05:00:00Z"
    Alors la ligne déplace le point selon la méthode "segment-midpoint-45m" et ne contient aucun texte libre
    Et le fichier de Données Québec la fait correspondre aux champs "ID", "MUNICIPALITE", "NATURE", "SUJET" et "DATE"
    Et les statistiques comptent "2" problèmes ouverts, y compris celui en souffrance

  @SRQ-024
  Scénario: Une odeur de gaz ne crée aucune requête
    Étant donné la catégorie "gas-smell" marquée emergencyRedirect sous le profil "ca-federal"
    Quand une personne la choisit le "2026-11-15T18:00:00Z"
    Alors la réception affiche "911" et s’arrête, et aucune requête n’existe

  @SRQ-045 @SRQ-043
  Scénario: Une fermeture pour situation introuvable repose sur deux visites
    Étant donné le problème "080001f5-5a1e-41f5-9008-000000002135" dans la catégorie "illegal-dumping"
    Quand l’inspecteur consigne "not-found" le "2026-11-21T15:00:00Z" et le "2026-11-23T16:00:00Z"
    Alors le problème est fermé avec le motif "unable-to-locate", une note publique et les deux tentatives
    Et la vérification refuse la même fermeture sans ses tentatives
