# DAX Measures and Calculated Columns

## Overview

The Power BI semantic model contains 10 DAX measures
and one calculated column.

All calculations use synthetic demonstration data,
not production monitoring records.

## Baseline Results

| Metric | Expected Value |
|---|---:|
| Total Observations | 10 |
| Healthy Observations | 6 |
| Error Observations | 4 |
| Observed Healthy Rate | 60% |
| Observed Error Rate | 40% |
| Total Incidents | 2 |
| Total Resources | 3 |
| Currently Healthy Resources | 3 |
| Healthy Resources | 3/3 |

## 1. Monitoring Events Measures

### 1.1 Total Observations

    Total Observations =
    COUNTROWS('Monitoring Events')

Counts persisted monitoring events within
the current filter context.

Expected baseline: 10.

### 1.2 Healthy Observations

    Healthy Observations =
    COALESCE(
        CALCULATE(
            [Total Observations],
            KEEPFILTERS('Monitoring Events'[status] = "HEALTHY")
        ),
        0
    )

Counts healthy observations while preserving
existing filters.

COALESCE returns zero when no matching
observations exist.

Expected baseline: 6.

### 1.3 Error Observations

    Error Observations =
    COALESCE(
        CALCULATE(
            [Total Observations],
            KEEPFILTERS('Monitoring Events'[status] = "ERROR")
        ),
        0
    )

Counts error observations within the
current filter context.

Expected baseline: 4.

### 1.4 Observed Healthy Rate

    Observed Healthy Rate =
    DIVIDE(
        [Healthy Observations],
        [Total Observations]
    )

Calculates the proportion of healthy observations.

Expected baseline: 60%.

DIVIDE returns BLANK when the denominator
is zero or blank.

This metric represents observed health,
not time-based service uptime.

### 1.5 Observed Error Rate

    Observed Error Rate =
    DIVIDE(
        [Error Observations],
        [Total Observations]
    )

Calculates the proportion of error observations.

Expected baseline: 40%.

## 2. Resource State Measures

### 2.1 Total Resources

    Total Resources =
    COUNTROWS('Resource State')

Counts monitored resources within the
current resource filter context.

Expected baseline: 3.

### 2.2 Currently Healthy Resources

    Currently Healthy Resources =
    COALESCE(
        CALCULATE(
            [Total Resources],
            KEEPFILTERS('Resource State'[current_status] = "HEALTHY")
        ),
        0
    )

Counts resources whose latest recorded
state is HEALTHY.

Expected baseline: 3.

### 2.3 Healthy Resources

    Healthy Resources =
    FORMAT([Currently Healthy Resources], "0")
        & "/"
        & FORMAT([Total Resources], "0")

Combines healthy and total resource counts
into a readable dashboard KPI.

Expected baseline: 3/3.

This measure returns text rather than
a numeric value.

### 2.4 Total Incidents

    Total Incidents =
    SUM('Resource State'[incident_number])

Aggregates cumulative incident counters
from the resource-state snapshot.

Expected baseline: 2.

An incident represents a failure episode,
not an individual failed observation.

### 2.5 Status Colour

    Status Colour =
    SWITCH(
        SELECTEDVALUE('Resource State'[current_status]),
        "HEALTHY", "#16A34A",
        "ERROR", "#DC2626",
        "UNKNOWN", "#64748B",
        "#64748B"
    )

Provides hexadecimal colour values for
conditional formatting.

| Status | Colour | Hex |
|---|---|---|
| HEALTHY | Green | #16A34A |
| ERROR | Red | #DC2626 |
| UNKNOWN | Grey | #64748B |
| Default or ambiguous context | Grey | #64748B |

## 3. Calculated Column

### 3.1 Resource Name

Table: Resource State

    Resource Name =
    SWITCH(
        'Resource State'[resource_id],
        "orders_feed", "Orders Feed",
        "inventory_feed", "Inventory Feed",
        "supplier_api", "Supplier API",
        'Resource State'[resource_id]
    )

Converts technical resource identifiers into
human-readable dashboard labels.

Original identifiers remain unchanged
and support model relationships.

## 4. Resource Filter Validation

| Resource | Observations | Healthy Rate | Incidents | Healthy Resources |
|---|---:|---:|---:|---:|
| All | 10 | 60% | 2 | 3/3 |
| Orders Feed | 8 | 50% | 2 | 1/1 |
| Inventory Feed | 1 | 100% | 0 | 1/1 |
| Supplier API | 1 | 100% | 0 | 1/1 |

## 5. Filter Context

Resource State filters Monitoring Events
and Notification Summary through active,
single-direction, one-to-many relationships.

Observation measures respond to applicable
monitoring-event and resource filters.

Resource-state measures respond to resource
filters but do not automatically recalculate
historical states from event-level filters.

## 6. Analytical Limitations

- The dashboard uses a static synthetic dataset.
- Observed healthy rate is not production uptime.
- Current health means the latest exported state.
- Incident counters represent cumulative failure episodes.
- Healthy Resources is a text measure.
- Rates may return BLANK when no observations exist.
- The historical failure chart uses observation sequence.
- The dataset is too small for reliability forecasting.

## 7. Implementation Evidence

DAX expressions were extracted directly from
the Power BI semantic model using
INFO.VIEW.MEASURES() and INFO.VIEW.COLUMNS().

The documented expressions reflect the actual
implemented dashboard.

The dashboard demonstrates context-aware aggregation,
safe division, conditional formatting, semantic
modelling and interactive operational analytics.