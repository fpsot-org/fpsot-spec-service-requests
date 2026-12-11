# Rules

Machine-checkable rules for this specification, such as linter configuration or repository settings.
Each rule cites the requirement ID it enforces.

The structural checks of the examples live in `examples/check-examples.py`, which cites the rule behind each failure.
Examples are SRQ-044 for a closure as completed with no verification, SRQ-045 for a closure as unable-to-locate with no recorded attempt, SRQ-046 and SRQ-091 for a duplicate closed without telling its reporter, SRQ-053 and SRQ-061 for a transfer that restarts a clock, SRQ-054 for a referral that leaves its issue open, and SRQ-052 for an open issue with no owner.
Others are SRQ-055 for a stale issue without its flag, SRQ-037 for a merge that deletes a request, SRQ-065 for statistics that drop open issues, SRQ-024 for an emergency category that created a request, and SRQ-012 for a value of a law in the core profile.
For the facade and open data, SRQ-107 checks a status other than `open` or `closed` and a closure reason missing from `status_notes`, SRQ-033 and SRQ-106 a reference used as `service_request_id`, SRQ-105 a stored `device_id`, SRQ-080 reporter data in public output, and SRQ-081 a location that is not generalized.
