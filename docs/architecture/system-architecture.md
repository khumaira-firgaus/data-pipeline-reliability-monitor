# System Architecture

## Data Pipeline Reliability Monitor

| Field | Description |
|---|---|
| Architecture version | 1.0 |
| Architecture status | Proposed |
| Environment | Independent local development |
| Data classification | Synthetic |
| Production connectivity | None |
| Project domain | Data Engineering and Data Analytics |

## 1. Architecture Overview

The Data Pipeline Reliability Monitor is an
independent portfolio demonstration inspired
by a professional internship project.

The system demonstrates how automated
integrations can be monitored using standardized
data contracts, persistent resource states,
transactional processing and reliability controls.

The proposed architecture contains six logical
layers:

1. Data sources.
2. Workflow orchestration.
3. Data transformation.
4. API and transactional processing.
5. Persistent data storage.
6. Consumption and operations.

All implementation components will be developed
independently using synthetic data.

## 2. High-Level System Architecture

```mermaid
flowchart TD
    subgraph Sources["01 - Synthetic Data Sources"]
        A[Orders Feed]
        B[Inventory Feed]
        C[Supplier API]
    end

    subgraph Orchestration["02 - Orchestration"]
        D[Local Monitoring Runner]
    end

    subgraph Transformation["03 - Data Transformation"]
        E[JavaScript Normalizer]
        F[Standardized JSON]
    end

    subgraph Processing["04 - API and Processing"]
        G[TypeScript State API]
        H[Request Validation]
        I[Check Operation]
        J[Claim Operation]
        K[Confirm Operation]
    end

    subgraph Storage["05 - Persistent Storage"]
        L[(Resource State)]
        M[(Monitoring Event History)]
        N[Transactional SQL Functions]
    end

    subgraph Consumption["06 - Consumption and Operations"]
        O[Mock Notification Handler]
        P[SQL Analytics]
        Q[Backup and Verification]
    end

    D --> A
    D --> B
    D --> C

    A --> E
    B --> E
    C --> E
    E --> F
    F --> G
    G --> H

    H --> I
    H --> J
    H --> K

    I --> N
    J --> N
    K --> N

    N <--> L
    N --> M

    I -->|Eligible notification| O
    O -->|Claim and confirm| G

    L --> P
    M --> P
    L --> Q
    M --> Q

    classDef source fill:#64748b,color:#ffffff,stroke:#475569
    classDef orchestration fill:#2563eb,color:#ffffff,stroke:#1d4ed8
    classDef transformation fill:#0891b2,color:#ffffff,stroke:#0e7490
    classDef processing fill:#7c3aed,color:#ffffff,stroke:#6d28d9
    classDef storage fill:#0d9488,color:#ffffff,stroke:#0f766e
    classDef consumption fill:#d97706,color:#ffffff,stroke:#b45309

    class A,B,C source
    class D orchestration
    class E,F transformation
    class G,H,I,J,K processing
    class L,M,N storage
    class O,P,Q consumption
```

The diagram represents the proposed portfolio
architecture, not an exact production system.

## 3. Architecture Layers

### 3.1 Data Source Layer

The demonstration uses three fictional
retail integration resources.

| Resource | Description |
|---|---|
| orders_feed | Incoming order data integration |
| inventory_feed | Inventory data integration |
| supplier_api | External supplier connectivity |

Resource responses will be generated from
synthetic fixtures.

The fixtures will include successful responses,
connection failures, invalid payloads and
recovery scenarios.

No actual company records are required.

### 3.2 Orchestration Layer

A local monitoring runner will simulate
independent scheduled resource checks.

Responsibilities include:

- Selecting a synthetic resource.
- Loading the corresponding test response.
- Invoking response normalization.
- Submitting the normalized monitoring event.
- Recording execution results.

The portfolio does not require an active
commercial workflow automation subscription.

Continuous scheduling is not required for
the initial demonstration.

### 3.3 Data Transformation Layer

The JavaScript normalization component
will convert heterogeneous resource
responses into a consistent JSON contract.

Responsibilities include:

- Standardizing resource identifiers.
- Normalizing connection status.
- Representing integration errors.
- Standardizing timestamps.
- Validating required response fields.

The normalization layer separates
source-specific response structures from
downstream state processing.

### 3.4 API and Processing Layer

A TypeScript API will provide a controlled
interface to PostgreSQL.

The proposed API supports three operations.

| Operation | Responsibility |
|---|---|
| Check | Process a normalized resource check |
| Claim | Atomically claim an eligible reservation |
| Confirm | Record successful notification processing |

The API will validate authentication,
resource identifiers, request structure
and timestamp values.

Database credentials will remain server-side.

The API will not expose unrestricted
database operations to external callers.

### 3.5 Persistent Data Storage Layer

PostgreSQL will maintain resource state
and synthetic monitoring event history.

The resource state model will retain the
latest accepted information for each
monitored resource.

The event history will retain individual
synthetic monitoring observations for
analytical queries.

Transactional SQL functions will enforce
consistent state transitions and atomic
notification claims.

The exact table schema and constraints
will be defined during implementation.

### 3.6 Consumption and Operations Layer

This layer contains three responsibilities.

#### Mock Notification Processing

A local notification handler will simulate
error, reminder and recovery notifications.

It will interact with the State API to
claim and confirm notification reservations.

No actual WhatsApp messages will be sent.

#### SQL Analytics

Analytical SQL queries will use synthetic
monitoring history to calculate:

- Resource health summaries.
- Monitoring event counts.
- Failure frequency.
- Incident duration.
- Recovery trends.
- Monitoring freshness.

These analytics are proposed portfolio
enhancements, not historical internship
production metrics.

#### Backup and Verification

PowerShell scripts will demonstrate local
backup preparation and SHA-256 integrity
verification.

Backup creation will not be described as
successful disaster recovery restoration
unless a restoration test is performed.

## 4. Component Interaction

```mermaid
sequenceDiagram
    participant R as Monitoring Runner
    participant N as JavaScript Normalizer
    participant A as State API
    participant D as PostgreSQL
    participant H as Mock Handler
    participant P as Mock Provider

    R->>N: Synthetic resource response
    N-->>R: Normalized JSON
    R->>A: Submit check
    A->>D: Transactional state processing
    D-->>A: State and eligibility result
    A-->>R: Check response

    alt Notification eligible
        R->>H: Notification reservation
        H->>A: Claim reservation
        A->>D: Atomic claim
        D-->>A: Claim result
        A-->>H: Claim response

        alt Claim accepted
            H->>P: Submit mock notification
            P-->>H: Provider result

            alt Provider accepted
                H->>A: Confirm processing
                A->>D: Update notification state
                D-->>A: Confirmation result
                A-->>H: Confirmation response
            else Provider failed
                Note over H,D: Reservation may expire and become eligible for retry
            end

        else Claim rejected
            Note over H: Stop notification processing
        end

    else Notification not eligible
        Note over R: End monitoring execution
    end
```

## 5. Proposed Technology Stack

| Technology | Responsibility |
|---|---|
| JavaScript | Response normalization |
| TypeScript | API request processing |
| PostgreSQL | Persistent state and event history |
| PL/pgSQL | Transactional processing |
| Supabase Local | Local backend infrastructure |
| REST and JSON | Integration contracts |
| Docker | Local service containers |
| PowerShell | Setup and backup verification |
| Mermaid | Architecture documentation |
| Git | Version control |
| GitHub Actions | Planned automated validation |

## 6. Security Architecture

```mermaid
flowchart LR
    A[Local Test Runner]
    B[Authenticated State API]
    C[Restricted SQL Functions]
    D[(Local PostgreSQL)]
    E[Invalid Request]

    A --> B
    B -->|Validated request| C
    C --> D
    B -->|Rejected request| E
```

The proposed security design includes:

- Local-only development configuration.
- Server-side credential handling.
- Environment variable configuration.
- Resource identifier validation.
- Request authentication.
- Restricted database permissions.
- Timestamp validation.
- Notification reservation validation.
- Synthetic data only.

Actual production credentials and
configuration values are excluded.

## 7. Architecture Design Decisions

| Decision | Rationale |
|---|---|
| Independent resource checks | Reduce logical coupling |
| Standardized JSON contract | Simplify downstream processing |
| Persistent state | Retain context across executions |
| Separate event history | Support historical analytics |
| Transactional SQL | Maintain consistent state updates |
| Atomic claims | Prevent competing successful claims |
| Mock notification provider | Avoid live external messaging |
| Local infrastructure | Support reproducible development |
| Synthetic resources | Protect confidential information |

## 8. Reliability Boundaries

The proposed architecture supports atomic
notification claims and retry eligibility.

However, successful provider processing
followed by a lost confirmation may cause
duplicate delivery during retry.

Exactly-once external message delivery
is not guaranteed.

The portfolio will test documented reliability
scenarios using controlled synthetic inputs.

No production availability, throughput
or financial savings are claimed.

## 9. Internship and Portfolio Separation

The original internship implementation used
commercial workflow orchestration, Google
services and a live notification provider.

This independent portfolio replaces those
dependencies with local or mocked components.

The synthetic event history and analytical
queries are proposed portfolio extensions.

The portfolio does not reproduce the complete
original production implementation.

No original source code, production records,
credentials or private endpoints are included.

## 10. Implementation Status

This document describes the proposed design.

The architecture will be updated after the
selected components are independently
implemented and tested.

Planned functionality must not be represented
as completed functionality before verification.

Publication of internship-derived information
remains subject to employer authorization.