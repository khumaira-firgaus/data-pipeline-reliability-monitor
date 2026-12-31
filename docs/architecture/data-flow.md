# Data Flow Architecture

## Data Pipeline Reliability Monitor

| Field | Description |
|---|---|
| Version | 1.0 |
| Portfolio design status | Proposed |
| Professional context | Internship |
| Data classification | Synthetic |
| Production connectivity | None |

## 1. Purpose

This document describes the historical internship
data flow and the proposed independent portfolio
data flow.

The two architectures must remain distinct.

The historical implementation used actual Google
services, commercial workflow orchestration and
a production notification provider.

The independent portfolio uses synthetic resources
and locally developed components.

## 2. Actual Internship Technology Stack

The original internship project involved migrating
an automated connection monitoring system from
Boost.space Integrator to Pabbly Connect.

Technologies used during the internship included:

| Technology | Actual responsibility |
|---|---|
| Boost.space Integrator | Original workflow orchestration |
| Pabbly Connect | Replacement workflow orchestration |
| Google Sheets | Spreadsheet connectivity monitoring |
| Google Forms | Form connectivity monitoring |
| Google Apps Script | Authenticated Forms integration |
| JavaScript | Integration response normalization |
| REST API | Backend integration |
| JSON | Standardized data exchange |
| Supabase | Backend infrastructure |
| PostgreSQL | Persistent resource state |
| PL/pgSQL | Transactional database functions |
| TypeScript | Edge Function request processing |
| WhatsApp integration | Operational notifications |
| PowerShell | Backup and verification activities |

These technologies describe historical professional
experience, not a claim that the independent
portfolio connects to these production services.

## 3. Professional Migration Overview

The internship involved migrating an existing connection
monitoring and automation system from Boost.space Integrator
to Pabbly Connect.

At a high level, the migration involved:

1. Reviewing existing workflow behaviour and dependencies.
2. Recreating orchestration and integration configurations.
3. Validating data extraction, filtering and transformation.
4. Integrating backend monitoring and notification logic.
5. Testing failure, retry and recovery scenarios.
6. Verifying operational readiness and documenting the
   migrated workflows.

The original company workflow configuration, internal
architecture and proprietary implementation are not
published in this repository.

The following section describes the independently
recreated portfolio data flow.

## 4. Independent Portfolio Data Flow

```mermaid
flowchart TD
    A[Synthetic Resource Fixtures]
    A --> B[Local Monitoring Runner]
    B --> C[JavaScript Normalizer]
    C --> D[Standardized JSON]
    D --> E[TypeScript State API]

    E --> F{Valid Request?}
    F -->|No| G[Reject Request]
    F -->|Yes| H[Transactional SQL]

    H --> I[(Resource State)]
    H --> J[(Monitoring Event History)]
    H --> K{Notification Eligible?}

    K -->|No| L[End Execution]
    K -->|Yes| M[Mock Notification Handler]

    M -->|Claim and confirm| E
    M --> N[Mock Provider]

    I --> O[SQL Analytics]
    J --> O
    I --> P[Backup Verification]
    J --> P
```

The portfolio does not require actual Google
accounts, Pabbly subscriptions or WhatsApp
provider credentials.

## 5. Synthetic Data Sources

| Resource | Simulated source type |
|---|---|
| orders_feed | Order integration endpoint |
| inventory_feed | Inventory integration endpoint |
| supplier_api | Supplier REST API |

Synthetic fixtures will represent successful
responses, connection failures, invalid payloads
and recovery scenarios.

The demonstration monitors resource health.
It does not process actual customer orders,
inventory transactions or supplier records.

## 6. Data Extraction

The local monitoring runner will load synthetic
resource responses.

Example successful response:

```json
{
  "httpStatus": 200,
  "message": "Connection successful"
}
```

Example failed response:

```json
{
  "httpStatus": 503,
  "message": "Service unavailable"
}
```

These examples are fictional payloads.

They do not reproduce original company
API response structures.

## 7. Data Transformation

The JavaScript normalization component will
convert heterogeneous resource responses into
a common monitoring contract.

Example normalized failure:

```json
{
  "resource_id": "orders_feed",
  "status": "ERROR",
  "error_code": "HTTP_503",
  "checked_at": "2026-12-01T08:00:00Z"
}
```

Example normalized healthy response:

```json
{
  "resource_id": "orders_feed",
  "status": "HEALTHY",
  "error_code": null,
  "checked_at": "2026-12-01T08:15:00Z"
}
```

The example timestamps are fixed synthetic values.

Historical fixtures will use a controlled test
clock where freshness validation is required.

Live local checks will use current UTC timestamps.

## 8. Proposed Data Contract

| Field | Type | Validation |
|---|---|---|
| resource_id | String | Authorized resource identifier |
| status | String | HEALTHY or ERROR |
| error_code | String or null | Consistent with resource status |
| checked_at | UTC timestamp | Valid ISO 8601 timestamp |

The contract is a proposed independent design.

Additional fields and validation requirements
may be introduced during implementation.

## 9. API Validation

The TypeScript API will validate:

- Request authentication.
- Required fields.
- Authorized resource identifiers.
- Supported status values.
- Error code consistency.
- Timestamp format and freshness.
- Supported API operations.
- Notification reservation identifiers.

Invalid requests must not update persistent
resource state.

## 10. Transactional Data Loading

Accepted monitoring events will be processed
through transactional PostgreSQL functions.

The proposed storage model separates:

### Resource State

The latest accepted health information for
each monitored resource.

### Monitoring Event History

Accepted synthetic monitoring observations
for historical analysis.

State changes and corresponding accepted
events should be committed consistently.

Duplicate or stale observations must not
overwrite newer resource state.

The precise schema, event identity and
transaction behavior will be defined and
tested during implementation.

## 11. Data Quality Rules

| Rule | Expected behavior |
|---|---|
| Missing resource identifier | Reject |
| Unauthorized resource | Reject |
| Invalid status | Reject |
| Invalid timestamp | Reject |
| Excessively future-dated timestamp | Reject |
| Duplicate observation | Ignore without duplicate accepted event |
| Older observation | Preserve latest resource state |
| Healthy status with error code | Reject inconsistent record |
| Failed status without error code | Reject inconsistent record |
| Invalid reservation | Reject notification operation |

These rules describe planned portfolio behavior.

They are not independently verified test results.

## 12. Example Monitoring Lifecycle

The following table contains synthetic examples.

| UTC time | Resource | Status | Consecutive failures | Notification |
|---|---|---|---:|---|
| 08:00 | orders_feed | HEALTHY | 0 | None |
| 08:15 | orders_feed | ERROR | 1 | Error |
| 08:30 | orders_feed | ERROR | 2 | Suppressed |
| 08:45 | orders_feed | ERROR | 3 | Suppressed |
| 09:00 | orders_feed | ERROR | 4 | Suppressed |
| 09:15 | orders_feed | ERROR | 5 | Reminder |
| 09:30 | orders_feed | HEALTHY | 0 | Recovery |

This example assumes a 60-minute reminder
interval and successful confirmation of the
initial error notification at 08:15.

Actual notification eligibility depends on
reservation and confirmation state.

## 13. Analytical Consumption

The synthetic event history will support
analytical SQL queries for:

- Monitoring event volume.
- Healthy and failed observation counts.
- Failure frequency by resource.
- Observed incident duration.
- Recovery frequency.
- Monitoring freshness.

The proportion of healthy observations is
not necessarily equivalent to continuous
service uptime.

Incident duration will be estimated from
observed failure and recovery timestamps.

These analytics are independent portfolio
extensions, not measured internship outcomes.

## 14. Operational Consumption

The local mock notification handler will
demonstrate:

- Error notification eligibility.
- Repeated failure suppression.
- Reminder eligibility.
- Recovery notification eligibility.
- Atomic notification claims.
- Confirmation processing.
- Reservation expiry and retry.

No actual external messages will be sent.

## 15. Backup and Integrity Verification

Local PowerShell scripts will demonstrate
backup creation and SHA-256 verification.

The scripts will operate exclusively on
approved synthetic portfolio artifacts.

Successful checksum verification establishes
file integrity against the recorded manifest.

It does not establish successful disaster
recovery restoration.

## 16. Professional and Publication Boundaries

The historical internship technology stack
is explicitly retained in this case study.

The independent demonstration does not copy
production source code, workflow exports,
credentials, private endpoints or company data.

The proposed portfolio architecture remains
subject to implementation and testing.

Publication of internship-derived information
remains subject to employer authorization.