# Database Acceptance Report

## 1. Project Information

| Item | Details |
|---|---|
| Project | Data Pipeline Reliability Monitor |
| Component | PostgreSQL Reliability Engine |
| Stage | G4.1 and G4.2 |
| Acceptance date | 2026-12-31 |
| Environment | Local Supabase and Docker |
| Database | PostgreSQL 17.6 |
| Supabase CLI | 2.114.0 |
| Dataset | Synthetic |
| Status | Accepted for portfolio development |

## 2. Scope

This report documents the independently developed
database component of a Data Engineering and Data Analytics
portfolio project inspired by professional internship
experience.

The implementation is separate from company production
infrastructure and uses fictional monitoring resources.

No production credentials, endpoints, records or original
company source code are required.

## 3. Database Architecture

| Component | Quantity |
|---|---:|
| Database tables | 3 |
| Columns | 25 |
| Constraints | 21 |
| Indexes | 7 |
| PostgreSQL RPC functions | 3 |
| Database migrations | 2 |
| Synthetic monitoring resources | 3 |

### Tables

- resource_state
- monitoring_events
- notification_reservations

### Database Functions

| Function | Responsibility |
|---|---|
| process_observation | Validate and record observations, update resource state and determine notification eligibility |
| claim_notification | Atomically claim eligible notification reservations |
| confirm_notification | Confirm notification processing and prevent repeated state changes |

### Synthetic Resources

- orders_feed
- inventory_feed
- supplier_api

## 4. Engineering Capabilities

- Persistent resource health tracking
- Atomic event recording and state updates
- Incident identification
- Consecutive failure tracking
- Duplicate observation prevention
- Stale observation rejection
- Notification reservation management
- Atomic notification claims
- Reservation expiration and retry eligibility
- Reminder interval enforcement
- Recovery notification management
- Idempotent confirmation
- Role-based database access
- Reproducible database migrations

## 5. Automated Testing Results

| Test category | Assertions | Result |
|---|---:|---|
| Database integrity | 19 | PASS |
| Database security | 25 | PASS |
| CHECK function | 16 | PASS |
| CLAIM function | 6 | PASS |
| CONFIRM function | 10 | PASS |
| Function security | 21 | PASS |
| Notification lifecycle | 8 | PASS |
| Retry and idempotency | 12 | PASS |
| Concurrency | 10 | PASS |
| Migration reproducibility | 10 | PASS |
| Total | 137 | PASS |

The final SQL regression suite executed 117 assertions
across seven SQL test files.

Concurrency validation contributed 10 assertions.

Migration reproducibility contributed 10 assertions.

The combined total represents assertion coverage across
the final test suites. Some assertions verify overlapping
behaviours in different testing contexts.

Repeated executions are not counted as additional
unique assertions.

## 6. Concurrency Validation

Five concurrent workers attempted to claim the same
notification reservation.

| Metric | Result |
|---|---:|
| Concurrent workers | 5 |
| Successful claims | 1 |
| Rejected claims | 4 |
| Confirmed reservations | 1 |

The controlled test demonstrates database-level atomic
claim protection.

It does not establish exactly-once delivery through
external notification providers.

## 7. Security Controls

- Row-level security enabled on all three tables.
- Explicit table and sequence permissions.
- Restricted execution of database functions.
- Anonymous and authenticated application roles denied
  access to protected database operations.
- Trusted backend role granted required privileges.
- SECURITY INVOKER functions.
- Empty function search paths.
- Explicit permission enforcement in migration files.

## 8. Migration Reproducibility

The database was reconstructed using two chronological
migration files and one synthetic seed file.

Verification was performed in disposable PostgreSQL
databases created using template0.

Existing local Supabase roles were reused, and baseline
default permissions were initialized before migration
replay.

Both migrations were replayed successfully.

The SQL regression and concurrency suites were executed
against migration-reconstructed databases.

Temporary test databases were removed after execution.

This validates PostgreSQL migration reproducibility
within the existing local Supabase environment.

A complete fresh Supabase installation remains outside
the scope of this acceptance stage.

## 9. Troubleshooting and Corrective Actions

| Issue | Corrective action |
|---|---|
| Generated migration omitted explicit permissions | Added explicit grants and revocations |
| PowerShell native command error handling | Used controlled command execution and log capture |
| SQL quotation handling in PowerShell | Replaced embedded quotation marks with chr(34) |
| Missing CHECK assertions | Implemented three missing lifecycle-related assertions |
| Duplicate assertion identifiers | Assigned unique lifecycle assertion identifiers |
| Incorrect regression assertion totals | Audited SQL test files and corrected expected counts |

Unsuccessful execution logs were retained locally
for engineering traceability.

## 10. Acceptance Evidence

The final acceptance evidence consists of:

- SQL regression execution log
- Concurrency regression execution log
- Full migration replay execution log
- Migration SHA-256 fingerprints
- SQL assertion audit
- Automated verification scripts

Evidence was verified through local PowerShell
execution and operator confirmation.

## 11. Known Limitations

- Testing uses synthetic data.
- Notification delivery providers are not connected.
- Reminder timing was tested using controlled timestamp
  adjustments rather than real-time waiting.
- Concurrency testing used five workers.
- Large-scale load and performance testing was not
  conducted.
- Exactly-once external notification delivery is not
  guaranteed.
- Full disaster recovery and restoration testing is
  outside this acceptance stage.
- Results must not be presented as production system results
  performance metrics.
- Publication remains subject to confidentiality
  review and applicable company authorization.

## 12. Acceptance Conclusion

The PostgreSQL reliability engine satisfies the defined
database acceptance criteria for this portfolio stage.

The next implementation stage is JavaScript API response
normalization, followed by the TypeScript state API and
supporting simulated integrations.

## Appendix A. Evidence Fingerprints

| Evidence file | SHA-256 |
|---|---|
| g4-regression-20261231091819-259e4f28.log | 18E05D9D4F7B4DFC4918717FF4AEAFCD0CEBEDF0AAC3AE3137AF2D1B6F87D044 |
| g4-concurrency-20261231091953-e533fa6a.log | D74F7B9B5B9C490AB4682352ACBB3199C4BA2155027CD736B374757C481030C6 |
| g4-full-migration-20261230175645-0d8d6f0e.log | CA3197006DD8A33BCA52B8F6AC0D01B0C813B4569DE5382EBB316E4E97AC9FC9 |
