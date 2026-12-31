# Notification Lifecycle Architecture

## Data Pipeline Reliability Monitor

| Field | Description |
|---|---|
| Version | 1.0 |
| Portfolio design status | Proposed |
| Engineering domain | Data Engineering and Reliability Engineering |
| Data classification | Synthetic |
| Notification provider | Mock |
| Production connectivity | None |

## 1. Purpose

This document describes the proposed notification
lifecycle for the independent portfolio.

The design is inspired by reliability mechanisms
implemented during a professional internship
involving a migration from Boost.space Integrator
to Pabbly Connect.

The original internship used Google Sheets,
Google Forms, Google Apps Script, JavaScript,
Supabase PostgreSQL, TypeScript and WhatsApp
notification integration.

The independent portfolio recreates selected
engineering principles using newly developed
code and synthetic monitoring events.

## 2. Resource Health Lifecycle

Resource health and notification processing
are separate state management concerns.

A resource can remain unhealthy while its
notification is pending, claimed, confirmed
or eligible for retry.

```mermaid
stateDiagram-v2
    [*] --> Healthy
    Healthy --> Healthy: Successful check
    Healthy --> Error: Failed check
    Error --> Error: Continued failure
    Error --> Healthy: Successful check
```

The initial diagram assumes a resource has
already received its first healthy observation.

Initialization behavior will be defined
during implementation.

## 3. Notification Categories

| Category | Eligibility |
|---|---|
| Error | Newly detected failure |
| Reminder | Continued failure after reminder interval |
| Recovery | Restored resource connectivity |

Notification eligibility depends on persistent
resource state and previous notification
processing results.

Repeated failed observations should not
automatically generate repeated alerts.

## 4. Proposed Configuration

| Parameter | Demonstration value |
|---|---|
| Simulated monitoring interval | 15 minutes |
| Reminder interval | 60 minutes |
| Reservation expiry | 5 minutes |
| Notification provider | Mock |
| Timestamp representation | UTC |

These values are demonstration configuration
defaults rather than measured service guarantees.

Tests may use a controlled clock to avoid
waiting for real-time intervals.

## 5. Backend Operations

### Check

Processes a normalized monitoring observation.

Responsibilities include:

- Validate the resource identifier.
- Validate the observation timestamp.
- Reject invalid observations.
- Prevent stale state updates.
- Update resource health.
- Maintain consecutive failure counts.
- Determine notification eligibility.
- Create a reservation when appropriate.

### Claim

Attempts to acquire permission to process
an eligible notification reservation.

Responsibilities include:

- Validate the reservation identifier.
- Verify reservation eligibility.
- Reject expired reservations.
- Reject competing successful claims.
- Atomically record the winning claim.

### Confirm

Records successful provider processing.

Responsibilities include:

- Validate the reservation and claim.
- Reject invalid or outdated confirmations.
- Record the notification outcome.
- Update relevant notification timestamps.
- Prevent repeated confirmation side effects.

Exact transaction boundaries and response
contracts will be defined during implementation.

## 6. Notification Processing Flow

```mermaid
flowchart TD
    A[Receive monitoring result] --> B[Validate request]
    B --> C{Valid observation?}

    C -->|No| D[Reject request]
    C -->|Yes| E[Transactional state update]

    E --> F{Notification eligible?}
    F -->|No| G[End execution]
    F -->|Yes| H[Create reservation]

    H --> I[Atomic claim]
    I --> J{Claim accepted?}

    J -->|No| G
    J -->|Yes| K[Submit mock notification]

    K --> L{Provider accepted?}
    L -->|No| M[Await reservation expiry]
    L -->|Yes| N[Confirm processing]

    N --> O{Confirmation accepted?}
    O -->|Yes| P[Record confirmation]
    O -->|No| Q[Unconfirmed outcome]

    P --> G
    Q --> M
    M --> R[Subsequent monitoring check]
    R --> A
```

## 7. Reservation State Model

```mermaid
stateDiagram-v2
    [*] --> Reserved
    Reserved --> Claimed: Atomic claim accepted
    Reserved --> Expired: Reservation timeout
    Claimed --> Confirmed: Valid confirmation
    Claimed --> Expired: Confirmation timeout
    Reserved --> Invalidated: Incident state changes
    Claimed --> Invalidated: Incident state changes
    Confirmed --> [*]
    Expired --> [*]
    Invalidated --> [*]
```

An expired reservation is not reused.

A subsequent eligible monitoring check may
create a new reservation with a new identifier.

Expired or invalidated reservations must
not overwrite newer notification state.

Invalidation cannot reverse an external
notification that has already been submitted.

The precise invalidation rules will be
defined and tested during implementation.

## 8. Atomic Claim and Concurrency Control

Multiple workers may attempt to claim the
same notification reservation concurrently.

The database must enforce claim exclusivity
inside a transaction.

A separate read followed by an unprotected
write is insufficient for concurrency safety.

The proposed implementation will use
transactional PostgreSQL processing to
enforce reservation eligibility and atomic
claim acquisition.

```mermaid
sequenceDiagram
    participant A as Worker A
    participant B as Worker B
    participant D as PostgreSQL
    participant P as Mock Provider

    par Competing requests
        A->>D: Claim reservation
    and
        B->>D: Claim same reservation
    end

    D-->>A: Claim accepted
    D-->>B: Claim rejected

    A->>P: Submit notification
    P-->>A: Provider accepted
    A->>D: Confirm processing
    D-->>A: Confirmation accepted

    Note over A,B: Either worker may win the claim
```

The expected result is one successful claim
per active reservation.

This diagram represents an expected behavior,
not an independently executed test result.

## 9. Duplicate Suppression

Persistent state supports notification
suppression during an ongoing incident.

For example, five consecutive failed
observations do not necessarily require
five error notifications.

The system evaluates whether an error,
reminder or recovery notification is eligible.

Duplicate suppression depends on:

- Resource health state.
- Incident context.
- Previous confirmed notifications.
- Active reservation state.
- Reminder interval.
- Reservation expiry.

## 10. Reservation Expiry and Retry

A worker may fail after acquiring a claim.

The system must not permanently block
notification processing because of an
unconfirmed reservation.

An expired reservation may become eligible
for replacement during a subsequent check.

Example synthetic timeline:

| UTC time | Event |
|---|---|
| 08:15 | Error reservation created |
| 08:15 | Reservation claimed |
| 08:16 | Provider processing fails |
| 08:20 | Reservation expires |
| 08:30 | Subsequent check evaluates retry eligibility |
| 08:30 | New reservation claimed and confirmed |

Reservation expiry does not itself guarantee
immediate execution of another notification.

Retry depends on a subsequent eligible
processing opportunity.

## 11. Replay and Stale Request Protection

The proposed implementation will protect
against:

- Repeated monitoring observations.
- Outdated resource observations.
- Repeated claim requests.
- Claims against expired reservations.
- Confirmations against invalid reservations.
- Repeated confirmation side effects.
- Confirmations that target replaced reservations.

A rejected request must not corrupt newer
resource or notification state.

## 12. Failure Scenarios

| Scenario | Expected behavior |
|---|---|
| Invalid monitoring payload | Reject without state mutation |
| Repeated failed observation | Apply notification eligibility rules |
| Concurrent claim requests | Only one successful claim |
| Provider processing fails | Do not confirm successful processing |
| Worker stops before confirmation | Allow reservation expiry |
| Expired reservation | Evaluate replacement eligibility |
| Repeated confirmation | No duplicate state transition |
| Outdated confirmation | Preserve newer notification state |
| Resource recovers | Evaluate recovery notification eligibility |
| Confirmation lost after provider acceptance | Duplicate delivery remains possible |

## 13. Exactly-Once Delivery Limitation

Atomic database claims prevent multiple
workers from successfully claiming the
same active reservation.

They do not guarantee exactly-once
external notification delivery.

A provider may accept a notification
before the worker loses its connection
or fails to record confirmation.

A later retry may submit another message.

Provider-supported idempotency keys could
reduce this risk where available.

Provider-level idempotency is not claimed
as an implemented portfolio feature.

## 14. Proposed Test Coverage

| Test ID | Scenario | Expected result |
|---|---|---|
| NL-01 | Healthy observation | No notification |
| NL-02 | First failed observation | Error eligible |
| NL-03 | Continued failure | Repeated error suppressed |
| NL-04 | Reminder interval reached | Reminder eligible |
| NL-05 | Resource recovery | Recovery eligibility evaluated |
| NL-06 | Five concurrent claims | One successful claim |
| NL-07 | Expired reservation | Original claim rejected |
| NL-08 | Subsequent eligible check | Replacement reservation |
| NL-09 | Repeated confirmation | No duplicate side effects |
| NL-10 | Stale monitoring observation | Latest state preserved |
| NL-11 | Invalid request | No state mutation |
| NL-12 | Lost confirmation | Duplicate delivery risk documented |

These tests are planned.

Actual results will be recorded only after
independent local execution.

## 15. Internship Evidence Boundary

The original internship implemented
persistent failure tracking, notification
eligibility, atomic claims, reservation
expiry and retry mechanisms.

The historical concurrency scenario was
operator-confirmed.

Controlled simulations were used to validate
selected failure and recovery behaviors.

Historical results must not be presented
as independently reproduced portfolio tests.

The portfolio will generate its own
validation evidence.

## 16. Security and Publication Boundaries

The independent demonstration will use
synthetic resources and a mock provider.

No production API endpoints, credentials,
company records or original workflow
exports are included.

No actual external notifications will
be submitted.

Publication of internship-derived information
remains subject to employer authorization.