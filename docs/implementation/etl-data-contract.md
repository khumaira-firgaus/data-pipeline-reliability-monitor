# ETL Data Contract

## 1. Purpose

The Data Pipeline Reliability Monitor implements
Extract, Transform and Load (ETL) patterns for
processing monitoring observations.

This independent portfolio implementation is inspired
by professional internship experience involving:

- Boost.space Integrator
- Pabbly Connect
- Google Forms
- Google Sheets
- Google Apps Script
- REST APIs
- JavaScript
- TypeScript
- Supabase PostgreSQL

The portfolio uses synthetic inputs and independently
developed code rather than live company integrations.

## 2. ETL Architecture

    Synthetic API Responses
              |
           EXTRACT
              |
    JavaScript Normalizer
              |
          TRANSFORM
              |
    Validate and Classify
              |
    Standardized JSON Observation
              |
    TypeScript State API
              |
            LOAD
              |
    PostgreSQL Reliability Engine
              |
    +---------+----------+
    |         |          |
    Events    State      Reservations
    |
    SQL Analytics

## 3. Extract

The extract layer obtains synthetic monitoring
responses representing three fictional resources:

- orders_feed
- inventory_feed
- supplier_api

The portfolio will not connect to production
Google, Pabbly or company API endpoints.

## 4. Transform

The JavaScript normalization layer will:

- Parse supported response structures.
- Validate required fields.
- Classify HTTP and application errors.
- Validate resource identifiers.
- Normalize health status.
- Standardize timestamps to UTC.
- Produce consistent JSON observations.
- Reject invalid caller inputs.
- Avoid exposing raw sensitive error messages.

The normalizer will not directly modify databases
or send notifications.

## 5. Standardized Output Schema

| Field | Type | Required |
|---|---|---|
| resource_id | string | Yes |
| status | string | Yes |
| error_code | string or null | Yes |
| checked_at | ISO 8601 UTC string | Yes |

### Healthy Observation

    {
      "resource_id": "orders_feed",
      "status": "HEALTHY",
      "error_code": null,
      "checked_at": "2026-12-31T01:30:00.000Z"
    }

### Failed Observation

    {
      "resource_id": "supplier_api",
      "status": "ERROR",
      "error_code": "HTTP_503",
      "checked_at": "2026-12-31T01:30:00.000Z"
    }

## 6. Error Classification

| Condition | Error code |
|---|---|
| HTTP 4xx or 5xx | HTTP_STATUS_CODE |
| Connection timeout | TIMEOUT |
| Network failure | NETWORK_ERROR |
| Malformed JSON | INVALID_JSON |
| Unexpected response structure | INVALID_RESPONSE |
| Application-level failure | APPLICATION_ERROR |

HTTP_STATUS_CODE represents the actual HTTP status,
for example HTTP_401, HTTP_429 or HTTP_503.

## 7. Data Quality Rules

- Only recognized resource identifiers are accepted.
- Status must be HEALTHY or ERROR.
- Healthy observations must have a null error code.
- Failed observations require a non-empty error code.
- Observation timestamps must be valid.
- Timestamps must be standardized to UTC.
- Invalid caller inputs must be rejected.
- Application response validation is required even
  when the HTTP request succeeds.
- Raw credentials and sensitive response bodies must
  not be included in normalized observations.

## 8. Load

The normalized observation will be passed to the
TypeScript State API.

The PostgreSQL reliability engine will perform:

- Transactional event recording.
- Persistent resource state updates.
- Duplicate observation prevention.
- Stale observation rejection.
- Notification eligibility evaluation.
- Atomic reservation claims.
- Idempotent confirmation.

The database remains the authoritative state store.

## 9. Testing Strategy

The normalizer will be tested using synthetic fixtures
covering successful responses, HTTP errors, malformed
responses, application failures and invalid inputs.

Node.js built-in testing tools will be used to avoid
unnecessary external dependencies.

## 10. Scope and Limitations

This project demonstrates monitoring-oriented ETL
and operational reliability engineering.

It does not claim to be a production data warehouse,
distributed processing platform or high-volume
streaming system.

All portfolio results must remain separate from
actual internship performance metrics.