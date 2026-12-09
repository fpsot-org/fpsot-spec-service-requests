# language: en
# SPDX-License-Identifier: Community-Spec-1.0
# Scenarios of the FPSOT service requests specification (SRQ-123), on the synthetic files of
# examples/. Each scenario states its dates, its states and its public ids, and the French version
# holds the same steps with the same quoted values (TST-032).
Feature: Keep the service requests of a public body, from the report to the closure

  @SRQ-035 @SRQ-037 @SRQ-044 @SRQ-091
  Scenario: Two people report one pothole, and a person merges their reports into one issue
    Given the request "01000001-5a1e-4001-9001-0000000003e9" received on "2026-11-02T13:05:00Z" in the category "pothole"
    And the request "01000002-5a1e-4002-9001-0000000003ea" received by telephone on "2026-11-03T14:20:00Z" on its own issue
    When the agent "agent-voirie-0042" merges that issue into "010001f5-5a1e-41f5-9001-0000000005dd" on "2026-11-03T16:00:00Z"
    Then the absorbed issue closes with the reason "duplicate", and its reporter follows the surviving issue
    When the inspector "inspecteur-0107" finds the repair done on "2026-11-05T16:45:00Z"
    Then the issue closes with the reason "completed" and the verification "inspection"
    And both reporters receive the notice of closure

  @SRQ-033 @SRQ-105 @SRQ-106 @SRQ-107 @SRQ-108
  Scenario: A streetlight out reported through the Open311 facade
    Given the client "appli-quartier" posts the service code "streetlight-out" with a device id
    When the facade answers with the service request id "02000001-5a1e-4001-9002-0000000007d1"
    Then the request stores no device id, and its reporter record alone holds the email
    And a query with extensions shows the status "open", the notes "Planifiée" and the status code "scheduled"

  @SRQ-073 @SRQ-038 @SRQ-106
  Scenario: A noise complaint of a confidential source becomes a case
    Given the request "03000001-5a1e-4001-9003-000000000bb9" in the private category "noise"
    When the inspector "inspecteur-0055" hands the issue off as a "case" on "2026-11-19T15:00:00Z"
    And a request to disclose the source is refused on "2026-11-24T15:00:00Z" under "access-act-art-28"
    Then the facade and the open data never show the request

  @SRQ-053 @SRQ-054 @SRQ-061
  Scenario: A transfer keeps the clock, and a referral closes the issue here
    Given the issue "040001f5-5a1e-41f5-9004-000000001195" whose clock "clear" started on "2026-11-06T12:00:00Z"
    When the agent "agent-voirie-0042" transfers it to the parks unit on "2026-11-06T15:00:00Z" for "park-property"
    Then the clock keeps its start, and its due date stays "2026-11-11T12:00:00Z"
    When the issue "040001f6-5a1e-41f6-9004-000000001196" is referred on "2026-11-07T15:00:00Z" to "MTF-0001"
    Then it closes with the reason "referred-externally", and its reporter learns where to go

  @SRQ-062 @SRQ-063
  Scenario: A snow operation suspends the targets of snow clearing
    Given the issue "050001f6-5a1e-41f6-9005-00000000157e" whose target "clear" of "P2D" started on "2026-12-14T09:30:00Z"
    When the operation "deneigement-2026-12-14" suspends the clock from "2026-12-14T10:00:00Z" to "2026-12-16T22:00:00Z"
    Then each reporter receives a notice of "suspension"
    And the due date and the expected date move to "2026-12-18T21:30:00Z"

  @SRQ-080 @SRQ-081 @SRQ-084 @SRQ-065
  Scenario: An open-data export generalizes the locations near a home
    Given the request "06000002-5a1e-4002-9006-000000001772" in the category "missed-collection" at the level "segment"
    When the body exports its open data on "2026-12-01T05:00:00Z"
    Then the row moves the point with the method "segment-midpoint-45m" and holds no free text
    And the Données Québec file maps it to the fields "ID", "MUNICIPALITE", "NATURE", "SUJET" and "DATE"
    And the statistics count "2" open issues, the stale one included

  @SRQ-024
  Scenario: A gas smell creates no request
    Given the category "gas-smell" flagged emergencyRedirect under the profile "ca-federal"
    When a person picks it on "2026-11-15T18:00:00Z"
    Then intake shows "911" and stops, and no request exists

  @SRQ-045 @SRQ-043
  Scenario: A closure as unable to locate rests on two visits
    Given the issue "080001f5-5a1e-41f5-9008-000000002135" in the category "illegal-dumping"
    When the inspector records "not-found" on "2026-11-21T15:00:00Z" and on "2026-11-23T16:00:00Z"
    Then the issue closes with the reason "unable-to-locate", a public note and both attempts
    And the check refuses the same closure without its attempts
