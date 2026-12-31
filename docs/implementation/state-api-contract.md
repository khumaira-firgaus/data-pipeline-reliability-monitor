# TypeScript State API Contract

## 1. Purpose

The State API connects the JavaScript ETL
transformation layer to the PostgreSQL
reliability engine.

It provides a controlled server-to-server
interface for recording monitoring observations,
claiming notification reservations and confirming
notification processing.

This implementation is an independent synthetic
portfolio demonstration.

## 2. Runtime Configuration

| Item | Value |
|---|---|
| Function name | reliability-monitor |
| Language | TypeScript |
| Runtime | Supabase Edge Runtime / Deno |
| Supabase CLI | 2.114.0 |
| Environment | Local Docker |
| API port | 55321 |
| Database port | 55322 |
| HTTP method | POST |
| Content type | application/json |
| Maximum body size | 16384 bytes |

Local endpoint:

    http://127.0.0.1:55321/functions/v1/reliability-monitor

No remote project is required.

## 3. ETL Architecture

    Synthetic API Responses
             |
             v
    JavaScript Normalizer
             |
             v
    TypeScript State API
             |
             v
    PostgreSQL RPC Functions
             |
             v
    Persistent State and Event History

The API implements the integration boundary
between Transform and Load.

## 4. Authentication

Requests must provide a dedicated monitoring
secret through the x-monitor-secret header.

The monitoring secret must:

- Be generated independently for local development.
- Contain sufficient cryptographic randomness.
- Be stored outside committed source code.
- Never appear in logs or API responses.
- Never be reused from production systems.

Authentication must succeed before any
database operation is attempted.

The function must fail closed if its
authentication configuration is missing.

Gateway JWT verification may be disabled for
this local custom-authentication design only
after function-level authentication is implemented.

The privileged database credential remains
inside the trusted backend runtime.

Monitoring workers must not receive the
database service-role credential.

## 5. Supported Resources

- orders_feed
- inventory_feed
- supplier_api

All identifiers represent fictional resources.

## 6. CHECK Operation

Purpose:

Record a normalized monitoring observation,
update resource state and evaluate notification
eligibility.

Request:

    {
      "operation": "CHECK",
      "resource_id": "orders_feed",
      "status": "ERROR",
      "error_code": "HTTP_503",
      "checked_at": "2026-12-31T01:30:00.000Z"
    }

Required fields:

- operation
- resource_id
- status
- error_code
- checked_at

RPC function:

    public.process_observation

Confirmed RPC parameters:

| Request field | RPC parameter | PostgreSQL type |
|---|---|---|
| resource_id | p_resource_id | text |
| status | p_status | text |
| error_code | p_error_code | text |
| checked_at | p_checked_at | timestamptz |

Return type: JSONB.

Expected business outcomes include:

- ACCEPTED
- DUPLICATE_OBSERVATION
- STALE_OBSERVATION

The database remains authoritative for
transactional state changes, timestamp freshness,
duplicate detection and notification eligibility.

## 7. CLAIM Operation

Purpose:

Atomically claim an active notification
reservation for processing.

Request:

    {
      "operation": "CLAIM",
      "reservation_id": "11111111-1111-4111-8111-111111111111"
    }

Required fields:

- operation
- reservation_id

RPC function:

    public.claim_notification

Confirmed RPC parameters:

| Request field | RPC parameter | PostgreSQL type |
|---|---|---|
| reservation_id | p_reservation_id | uuid |

Return type: JSONB.

The database determines whether the
reservation can be claimed.

The API preserves the returned business
outcome and claim token, when provided.

## 8. CONFIRM Operation

Purpose:

Confirm notification processing using the
reservation identifier and claim token.

Request:

    {
      "operation": "CONFIRM",
      "reservation_id": "11111111-1111-4111-8111-111111111111",
      "claim_token": "22222222-2222-4222-8222-222222222222"
    }

Required fields:

- operation
- reservation_id
- claim_token

RPC function:

    public.confirm_notification

Confirmed RPC parameters:

| Request field | RPC parameter | PostgreSQL type |
|---|---|---|
| reservation_id | p_reservation_id | uuid |
| claim_token | p_claim_token | uuid |

Return type: JSONB.

The database remains authoritative for token
validation, reservation expiry and idempotency.

Confirmation does not establish exactly-once
external notification delivery.

## 9. Request Validation

The API must validate:

- POST request method.
- application/json content type.
- Authentication header.
- Maximum request size of 16384 bytes.
- Valid JSON object structure.
- Supported operation.
- Exact operation-specific field set.
- Supported resource identifier.
- Valid health status.
- Error-code and status consistency.
- Valid UTC timestamp.
- UUID format for reservation identifiers.
- UUID format for claim tokens.

Unknown fields must be rejected.

Request size must be enforced against the
actual body, not only the Content-Length header.

Invalid requests must not invoke database RPCs.

## 10. Response Contract

Successfully processed requests return:

    {
      "ok": true,
      "operation": "CHECK",
      "data": {}
    }

The data property contains the complete
database RPC result.

The ok property indicates successful API
processing, not necessarily successful
business operation execution.

Rejected or failed requests return:

    {
      "ok": false,
      "error": {
        "code": "INVALID_RESOURCE",
        "message": "Unsupported resource identifier."
      }
    }

Raw database error details, stack traces
and credentials must not be returned.

Responses must use application/json and
Cache-Control: no-store.

## 11. HTTP Status Codes

| HTTP status | Meaning |
|---|---|
| 200 | RPC processed; inspect business outcome |
| 400 | Invalid request or recognized input error |
| 401 | Missing or invalid authentication |
| 405 | Unsupported HTTP method |
| 413 | Request body exceeds size limit |
| 415 | Unsupported content type |
| 500 | Internal processing or configuration failure |
| 503 | Confirmed temporary database unavailability |

HTTP 405 responses include Allow: POST.

Duplicate, stale, expired and already-processed
business outcomes remain database-defined.

Unexpected database failures must not be
misclassified as successful operations.

## 12. Database Security

The following RPC functions were inspected:

- public.process_observation
- public.claim_notification
- public.confirm_notification

All three return JSONB and use SECURITY INVOKER.

The existing database permission model
must remain unchanged.

Only the three explicitly supported RPC
functions may be invoked through this API.

Caller-controlled function names and arbitrary
SQL execution are prohibited.

## 13. Logging and Data Minimization

Permitted diagnostic information includes:

- Operation name.
- HTTP response status.
- Sanitized error code.
- Request correlation identifier.
- Processing duration.

Do not log:

- Authentication headers.
- Monitoring secrets.
- Database credentials.
- Claim tokens.
- Complete request bodies.
- Raw database errors.
- Production identifiers.

## 14. Acceptance Criteria

The implementation must demonstrate:

- Valid CHECK, CLAIM and CONFIRM requests.
- Correct RPC parameter mapping.
- Unauthorized request rejection.
- Invalid request rejection.
- Oversized payload rejection.
- Safe error responses.
- Duplicate and stale observation handling.
- Atomic notification claims.
- Confirmation and retry behaviour.
- JavaScript-to-PostgreSQL integration.
- No production system access.

These criteria are planned tests, not
completed API testing results.

## 15. Scope and Limitations

This API is designed for a local synthetic
Data Engineering and Data Analytics portfolio.

It is not a production-ready multi-tenant API.

The shared monitoring secret authorizes
the supported operations for the three
fictional resources.

External notification delivery, distributed
rate limiting and production deployment
are outside the current implementation scope.

No existing PostgreSQL function signatures
or database permissions need to be changed.