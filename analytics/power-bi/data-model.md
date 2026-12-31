# Power BI Semantic Data Model

## 1. Overview

The Power BI report uses a star-style analytical
model with a shared resource dimension and two
fact tables.

The model supports historical monitoring analytics,
latest resource health, incident reporting and
notification lifecycle analysis.

All datasets contain synthetic demonstration data.

## 2. Data Sources

| Dataset | Power BI Table |
|---|---|
| monitoring-events.csv | Monitoring Events |
| resource-state.csv | Resource State |
| notification-summary.csv | Notification Summary |

Source directory: analytics/datasets/

The report imports static CSV snapshots exported
from the independent local demonstration database.

No production database connection is required.

## 3. Model Architecture

    Resource State
    resource_id (unique key)
          |
          | 1
          |
          +--------------------------+
          |                          |
          | *                        | *
    Monitoring Events       Notification Summary

Resource State acts as the shared resource dimension.

It also contains the latest resource-state snapshot
and cumulative incident counters.

Monitoring Events contains historical observations.

Notification Summary contains aggregated
notification reservation information.

## 4. Table Definitions

### 4.1 Resource State

Granularity: one row per monitored resource.

Unique key: resource_id.

| Column | Analytical Type | Description |
|---|---|---|
| resource_id | Text | Unique resource identifier |
| current_status | Text | Latest recorded health status |
| consecutive_failures | Whole Number | Current failure streak |
| incident_number | Whole Number | Cumulative failure episodes |
| last_checked_at | Timestamp | Latest observation timestamp |
| last_recovered_at | Timestamp | Latest recorded recovery |
| Resource Name | Text | DAX-generated display label |

Baseline row count: 3.

Resource identifiers:

- orders_feed
- inventory_feed
- supplier_api

Null recovery timestamps are valid for resources
without recorded recovery events.

### 4.2 Monitoring Events

Granularity: one row per persisted observation.

Unique event identifier: event_id.

Relationship key: resource_id.

| Column | Analytical Type | Description |
|---|---|---|
| event_id | Whole Number | Unique event identifier |
| resource_id | Text | Related monitored resource |
| status | Text | HEALTHY or ERROR |
| error_code | Text | Normalized failure classification |
| checked_at | Timestamp | Observation timestamp |
| received_at | Timestamp | Database receipt timestamp |
| observation_number | Whole Number | Resource observation sequence |
| consecutive_failures | Whole Number | Historical failure streak |

Baseline row count: 10.

Healthy observations: 6.

Error observations: 4.

A null error code is valid for healthy observations.

Observation sequence and historical failure streak
support the historical failure trend visual.

### 4.3 Notification Summary

Granularity: one row per combination of resource,
notification type and reservation status.

Relationship key: resource_id.

| Column | Analytical Type | Description |
|---|---|---|
| resource_id | Text | Related monitored resource |
| notification_type | Text | Notification classification |
| reservation_status | Text | Reservation lifecycle status |
| reservation_count | Whole Number | Number of reservations in group |
| avg_confirmation_seconds | Decimal Number | Average confirmation duration |

This table is aggregated rather than event-level.

Reservation totals must use SUM(reservation_count)
instead of counting summary rows.

Group averages must not be averaged directly to
calculate an overall confirmation duration.

The notification summary does not establish
successful delivery to an external recipient.

## 5. Model Relationships

| One Side | Many Side | Relationship Key |
|---|---|---|
| Resource State | Monitoring Events | resource_id |
| Resource State | Notification Summary | resource_id |

Both relationships are active.

Cardinality: one-to-many.

Cross-filter direction: single.

Filters propagate from Resource State
to the two fact tables.

There is no direct fact-to-fact relationship.

## 6. Power Query Preparation

The CSV import process includes:

- Importing the source CSV files.
- Promoting the first row to column headers.
- Assigning appropriate column data types.
- Preserving original resource identifiers.
- Retaining meaningful null values.
- Assigning readable query names.

Timestamp values are interpreted using their
source timezone information during preparation.

Power BI model timestamps do not retain a
separate timezone-aware data type.

## 7. Semantic Calculations

The model contains:

- 10 DAX measures.
- One calculated Resource Name column.
- Dynamic resource-level filtering.
- Conditional status formatting.

See dax-measures.md for the implemented
expressions and metric definitions.

## 8. Filter Behaviour

The Resource Name slicer uses the shared
Resource State dimension.

Resource selections filter the related
historical observations and notification groups.

Latest resource health and cumulative incident
counters are snapshot-based metrics.

Historical event filters do not automatically
reconstruct previous resource states.

## 9. Baseline Reconciliation

| Metric | Expected Result |
|---|---:|
| Monitored resources | 3 |
| Persisted observations | 10 |
| Healthy observations | 6 |
| Error observations | 4 |
| Observed healthy rate | 60% |
| Cumulative incidents | 2 |
| Currently healthy resources | 3 |
| Current consecutive failures | 0 |

Four failed observations belong to two
separate failure episodes.

All three resources are healthy in the
latest exported resource-state snapshot.

## 10. Design Decisions

A shared resource dimension provides consistent
resource-level filtering across both fact tables.

Single-direction relationships reduce unnecessary
filter propagation and ambiguity.

Historical observations are separated from
latest resource state to preserve analytical meaning.

Notification information is aggregated to avoid
exposing unnecessary internal reservation identifiers.

Original resource identifiers remain unchanged.

## 11. Limitations

- Static synthetic dataset, not live production data.
- Observed healthy rate is not time-based uptime.
- Latest resource health is snapshot-based.
- Incident counters are cumulative.
- Notification summary is aggregated.
- Historical failure trends use observation sequence.
- No dedicated calendar dimension is required
  for the current demonstration scope.
- No scheduled refresh or cloud gateway is configured.
- The small dataset is not statistically representative
  of production reliability.

## 12. Engineering Skills Demonstrated

- Analytical data modelling
- Table granularity definition
- One-to-many relationship design
- Primary and foreign key concepts
- Filter context and propagation
- Power Query data preparation
- DAX semantic calculations
- Source-to-dashboard reconciliation
- Operational reliability analytics