# Data Pipeline Reliability Monitor

An end-to-end Data Engineering, Analytics Engineering
and Data Analytics portfolio project demonstrating ETL
integration, transactional reliability monitoring,
incident management, automated validation and
Power BI analytics.

**Independent portfolio demonstration | Synthetic data**

## Project Overview

This project is based on my professional internship
experience in December 2026, during which I worked on
migrating an existing connection monitoring and automation
system from **Boost.space Integrator to Pabbly Connect**.

To demonstrate the engineering knowledge acquired during
the internship, I independently recreated the core
reliability monitoring functionality using synthetic data
and an isolated local development environment.

The portfolio implementation extends the original project
concept with Power BI analytics, demonstrating the complete
journey from ETL processing and reliability monitoring to
data modelling, incident analysis and business intelligence.

## Internship Background

### Professional Workflow Migration

During my internship, I worked on the migration of an
existing automated connection monitoring system from
Boost.space Integrator to Pabbly Connect.

The work involved:

- Migrating automated workflow configurations and
  integration logic between orchestration platforms.
- Configuring ETL transformations, data filtering,
  field mapping and date-time formatting.
- Integrating Google Forms, Google Sheets and
  Google Apps Script with automated workflows.
- Working with REST APIs and Supabase PostgreSQL
  for persistent monitoring state.
- Implementing and validating failure tracking,
  notification coordination and recovery handling.
- Working with TypeScript backend functions and
  JavaScript data transformation logic.
- Supporting automated WhatsApp error, reminder
  and recovery notifications.
- Performing system validation, troubleshooting,
  backup verification and technical documentation.

### Actual Internship Technology Stack

| Technology | Professional application |
|---|---|
| Boost.space Integrator | Original workflow orchestration |
| Pabbly Connect | Replacement workflow orchestration |
| Google Forms | Data collection integration |
| Google Sheets | Spreadsheet data integration |
| Google Apps Script | Script-based automation |
| JavaScript | Data transformation |
| REST APIs | System integration |
| Supabase | Backend infrastructure |
| PostgreSQL | Persistent monitoring state |
| TypeScript | Backend function implementation |
| WhatsApp | Automated notifications |
| PowerShell | Backup and verification operations |

### Independent Portfolio Recreation

The implementation in this repository is an independently
recreated demonstration of the core engineering concepts,
rather than a deployment of the original company system.

It uses fictional monitoring resources, synthetic API
responses, local database infrastructure and independent
source code.

Power BI was added as a portfolio enhancement to demonstrate
data analytics and business intelligence capabilities.

Internship responsibilities and independent portfolio
validation results are presented separately. The synthetic
results do not represent company production performance.

## Engineering Capabilities

| Capability | Implementation |
|---|---|
| ETL | Extract, normalize and load synthetic API observations |
| Data integration | JavaScript normalization and REST API |
| Data modelling | Relational PostgreSQL schema |
| Data quality | Input validation, constraints and reconciliation |
| Reliability engineering | Persistent resource and incident state |
| Transaction management | Atomic database operations |
| Concurrency control | Competing notification claim coordination |
| Deduplication | Duplicate observation and claim prevention |
| Retry management | Reservation expiry and retry eligibility |
| API engineering | TypeScript request validation and RPC integration |
| Security | Authentication, restricted permissions and RLS |
| Analytics engineering | SQL extraction and semantic data modelling |
| Business intelligence | Interactive Power BI dashboard |
| Testing | Unit, integration, regression and concurrency validation |
| Documentation | Architecture, contracts and reproducibility guides |

## System Architecture

```mermaid
flowchart TD
    A[Synthetic API Responses] --> B[Extract]
    B --> C[JavaScript Normalization]
    C --> D[TypeScript Monitoring API]
    D --> E[PostgreSQL Reliability Engine]
    E --> F[Resource State]
    E --> G[Monitoring Events]
    E --> H[Notification Reservations]
    F --> I[SQL Analytical Extraction]
    G --> I
    H --> I
    I --> J[CSV Datasets]
    J --> K[Power Query]
    K --> L[Semantic Data Model]
    L --> M[DAX Measures]
    M --> N[Power BI Dashboard]
```

The architecture separates data ingestion,
transactional reliability processing and
downstream analytical reporting.

See [System Architecture](docs/architecture/system-architecture.md)
and [Data Flow](docs/architecture/data-flow.md).

## Technology Stack

| Technology | Purpose |
|---|---|
| PostgreSQL | Relational storage and persistent state |
| PL/pgSQL | Transactional reliability functions |
| SQL | Data validation, extraction and analytics |
| Supabase | Local database and API infrastructure |
| TypeScript | Monitoring API implementation |
| Deno-compatible Edge Runtime | Local API execution |
| JavaScript | ETL response normalization |
| Node.js | ETL runner and native unit testing |
| REST APIs | Structured monitoring integration |
| Docker | Isolated local development infrastructure |
| PowerShell | Verification and operational scripts |
| CSV | Portable analytical datasets |
| Power Query | Analytical data preparation |
| DAX | Semantic calculations and KPIs |
| Power BI Desktop | Interactive operational reporting |

Google Forms, Google Sheets, Google Apps Script,
Pabbly Connect and WhatsApp belong to the internship
integration architecture.

The independent demonstration does not require
access to those external services.

## ETL Pipeline

### Extract

Synthetic API responses represent three
fictional monitored resources:

- orders_feed
- inventory_feed
- supplier_api

The demonstration includes healthy responses,
HTTP errors, transport failures and invalid
response structures.

### Transform

The JavaScript normalization layer converts
heterogeneous responses into a consistent
observation contract:

    resource_id
    status
    error_code
    checked_at

The transformation layer validates resource
identifiers, timestamps and response structures.

It distinguishes resource failures from
invalid caller inputs.

Implementation:

- [Response Normalizer](integrations/javascript/normalize-response.mjs)
- [ETL Data Contract](docs/implementation/etl-data-contract.md)

### Load

The TypeScript monitoring API validates
normalized observations and invokes PostgreSQL
transactional functions through RPC.

The database maintains resource state,
historical observations and notification
reservation records.

Implementation:

- [ETL Demonstration Runner](integrations/javascript/run-etl-demo.mjs)
- [Monitoring API](supabase/functions/reliability-monitor/index.ts)
- [State API Contract](docs/implementation/state-api-contract.md)

## Database Engineering

The independent database implementation contains:

- Three application tables.
- Twenty-five application table columns.
- Twenty-one table constraints.
- Seven indexes.
- Three transactional RPC functions.

### Database Tables

| Table | Responsibility |
|---|---|
| resource_state | Latest resource health and incident state |
| monitoring_events | Persisted observation history |
| notification_reservations | Notification coordination and lifecycle |

### Transactional Functions

| Function | Responsibility |
|---|---|
| process_observation | Validate and process monitoring observations |
| claim_notification | Coordinate atomic notification claims |
| confirm_notification | Confirm a claimed reservation |

The implementation uses database constraints,
resource-level locking and transactional state
changes to maintain consistency.

See [Database Schema](data/schemas/reliability-schema.sql).

## Reliability Engineering

### Incident Management

A transition from a non-error state to ERROR
starts a new failure episode.

Repeated failed observations increase the
consecutive failure counter without creating
a separate incident for every observation.

A healthy observation can resolve the active
failure episode and reset the failure streak.

### Duplicate and Stale Observations

Duplicate observation timestamps are detected
and excluded from repeated processing.

Stale observations are prevented from replacing
newer resource state.

### Notification Coordination

The reservation lifecycle supports:

- Initial error notifications.
- Persistent failure reminders.
- Recovery notifications.
- Atomic notification claims.
- Reservation expiry.
- Retry eligibility.
- Claim-token validation.
- Duplicate confirmation handling.

The implementation coordinates reservations
and confirmations.

It does not guarantee exactly-once external
message delivery.

No actual WhatsApp messages are sent by
the independent demonstration.

See [Notification Lifecycle](docs/architecture/notification-lifecycle.md).

## End-to-End Demonstration

The ETL runner processes six synthetic
observations through the JavaScript transformation
layer, TypeScript API and PostgreSQL database.

During the recorded demonstration:

| Metric | Result |
|---|---:|
| Synthetic observations submitted | 6 |
| Successfully accepted observations | 6 |
| Database observations before run | 4 |
| Database observations after run | 10 |

The resulting analytical snapshot combines
the earlier functional API observations
with the six ETL demonstration observations.

These are local synthetic demonstration
results, not production performance metrics.

## Power BI Analytics

![Power BI Reliability Dashboard](analytics/power-bi/screenshots/reliability-overview.png)

The analytical layer uses exported CSV snapshots
to provide interactive operational reliability
reporting.

The Power BI implementation contains:

- Three imported analytical tables.
- Two active one-to-many relationships.
- Ten DAX measures.
- One calculated display-name column.
- Resource-level interactive filtering.
- Conditional resource status formatting.
- Historical consecutive failure analysis.

### Analytical Results

| Metric | Synthetic Snapshot |
|---|---:|
| Total resources | 3 |
| Total observations | 10 |
| Healthy observations | 6 |
| Error observations | 4 |
| Observed healthy rate | 60% |
| Observed error rate | 40% |
| Cumulative incidents | 2 |
| Currently healthy resources | 3/3 |

Orders Feed accounts for all four failed
observations across two failure episodes.

Both episodes are followed by recovery.

All three resources are healthy in the
latest exported snapshot.

Observed healthy rate represents the proportion
of healthy observations, not time-based uptime.

### Power BI Deliverables

- Dashboard preview and reconstruction documentation are provided; the original PBIX file is retained locally.
- [Power BI Documentation](analytics/power-bi/README.md)
- [Semantic Data Model](analytics/power-bi/data-model.md)
- [DAX Measures](analytics/power-bi/dax-measures.md)
- [Analytical Datasets](analytics/datasets/)

## Testing and Validation

The independent implementation was validated
through multiple engineering test suites.

| Validation Suite | Recorded Successful Checks |
|---|---:|
| SQL regression | 117 |
| JavaScript normalization | 54 |
| TypeScript API unit tests | 48 |
| API security scenarios | 24 |
| Functional API scenarios | 14 |
| Concurrency assertions | 10 |
| Migration assertions | 10 |
| Runtime smoke tests | 6 |
| Combined validation inventory | 283 |

The inventory combines tests, scenarios
and assertions from multiple suites.

Some coverage overlaps. It is not a count
of unique test cases or a code coverage
percentage.

The API security suite includes an initial
error-mapping failure that was investigated,
corrected and successfully retested.

Eight permanent RPC regression tests were
added to prevent recurrence. These are included
in the 48 TypeScript API unit tests.

Some security scenarios were executed before
the correction. The full API unit regression
suite was rerun after the correction.

### Concurrency Validation

Five concurrent notification claim workers
competed for the same reservation.

The recorded test produced:

- One successful claim.
- Four rejected competing claims.

This demonstrates atomic claim coordination
under the tested conditions.

It is not a production throughput benchmark
or a guarantee of exactly-once message delivery.

### Validation Documentation

- [Consolidated Engineering Validation Report](docs/testing/validation-report.md)

- [Environment Acceptance](docs/testing/g1-acceptance-report.md)
- [Database Acceptance](docs/testing/g4-database-acceptance-report.md)
- [Normalizer Acceptance](docs/testing/g4-normalizer-acceptance-report.md)

## Repository Structure

    data-pipeline-reliability-monitor/
    |
    +-- analytics/
    |   +-- datasets/
    |   +-- power-bi/
    |
    +-- data/
    |   +-- schemas/
    |
    +-- docs/
    |   +-- architecture/
    |   +-- case-study/
    |   +-- implementation/
    |   +-- testing/
    |
    +-- integrations/
    |   +-- javascript/
    |
    +-- scripts/
    |   +-- verification/
    |
    +-- supabase/
    |   +-- migrations/
    |   +-- functions/
    |
    +-- tests/
    |   +-- unit/
    |   +-- integration/
    |   +-- concurrency/
    |   +-- fixtures/
    |
    +-- README.md

## Getting Started

**Full reproduction instructions:** [Local Setup and Reproduction Guide](docs/implementation/local-setup-guide.md).

### Development Environment

The recorded implementation environment includes:

| Tool | Recorded Version |
|---|---|
| Git | 2.51.0.windows.2 |
| Docker | 27.4.0 |
| Supabase CLI | 2.114.0 |
| Node.js | 22.13.1 |
| npm | 10.9.2 |
| PostgreSQL | 17.6 |
| PowerShell | 5.1 |
| Power BI Desktop | Windows desktop application |

See [Development Environment](docs/implementation/development-environment.md).

### Explore the Implementation

Start with the architecture documentation,
database migrations, ETL contract and API contract.

The local demonstration requires an isolated
Docker-backed development environment.

Never link the demonstration to a production
project or reuse production credentials.

Local runtime secrets must be generated
independently and excluded from version control.

### Run the JavaScript Tests

From the repository root:

    node --test tests/unit/normalize-response.test.mjs tests/unit/normalize-response-edge.test.mjs

### Run the TypeScript API Tests

Using the recorded Node.js version:

    node --experimental-strip-types --test tests/unit/state-api-validation.test.mjs tests/unit/state-api-handler.test.mjs tests/unit/state-api-rpc-regression.test.mjs

The unit tests use synthetic inputs and mocked
API responses rather than production services.

### Database Verification

The repository includes local verification scripts:

- [Migration Verification](scripts/verification/verify-migration.ps1)
- [Regression Verification](scripts/verification/verify-regression.ps1)
- [Full Migration Verification](scripts/verification/verify-full-migration.ps1)

Review the scripts and environment documentation
before execution.

Database verification must be performed only
against the isolated local demonstration.

### Explore the Power BI Dashboard

The published analytics deliverables include:

- [Dashboard preview](analytics/power-bi/screenshots/reliability-overview.png)
- [Power BI documentation](analytics/power-bi/README.md)
- [Semantic data model](analytics/power-bi/data-model.md)
- [DAX measures](analytics/power-bi/dax-measures.md)
- [Synthetic datasets](analytics/datasets/)

The original PBIX file is not distributed. The published
datasets, semantic model documentation and DAX expressions
provide a reference for reconstructing the dashboard in
Power BI Desktop.

## Documentation

### Architecture

- [System Architecture](docs/architecture/system-architecture.md)
- [Data Flow](docs/architecture/data-flow.md)
- [Notification Lifecycle](docs/architecture/notification-lifecycle.md)

### Implementation

- [Development Environment](docs/implementation/development-environment.md)
- [ETL Data Contract](docs/implementation/etl-data-contract.md)
- [State API Contract](docs/implementation/state-api-contract.md)

### Internship Case Study

The internship background and migration responsibilities
are summarised in the Project Overview and Internship
Background sections.

Original company documentation, detailed internal workflow
configurations and proprietary materials are not included
in the public repository.

### Analytics

- [Power BI Documentation](analytics/power-bi/README.md)
- [Data Model](analytics/power-bi/data-model.md)
- [DAX Measures](analytics/power-bi/dax-measures.md)

## Limitations

- Independent local demonstration, not a production deployment.
- Synthetic data is not representative of actual company performance.
- No live Google Forms, Google Sheets or WhatsApp integration.
- No external scheduled monitoring service.
- No automated external notification delivery.
- No production uptime or cost-saving claims.
- No production load or throughput benchmark.
- No guarantee of exactly-once external message delivery.
- Migration replay is not equivalent to full disaster recovery.
- Power BI uses a static analytical snapshot.
- Formal alternative-folder portability testing was omitted.
- Cross-machine Power BI refresh remains unverified.
- No scheduled Power BI Service refresh.
- No implemented CI workflow is claimed.

## Security and Confidentiality

The portfolio is designed around synthetic
data and independently recreated implementation.

Production credentials, private endpoints,
personal information, confidential records
and unauthorized company intellectual
property must not be published.

The local monitoring API is intended for
isolated demonstration use.

It must not be exposed publicly without
additional security and deployment review.

The repository must not connect to or modify
the original production infrastructure.

## Project Status

The core independent engineering demonstration,
validation suites and Power BI analytical
component have been implemented.

Final documentation consolidation and
publication security review are in progress.

This repository is not production-ready.

## Publication and Licensing

Publication remains subject to confidentiality,
security, intellectual property and authorization
review.

A software license has not yet been selected.