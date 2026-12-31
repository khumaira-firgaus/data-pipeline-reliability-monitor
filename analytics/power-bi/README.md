# Power BI Reliability Dashboard

## Overview

This Power BI report provides an analytical
interface for the Data Pipeline Reliability
Monitor portfolio project.

It transforms exported monitoring data into
interactive operational reliability metrics,
incident analysis and resource-level health
visualisations.

The dashboard is an independent demonstration
inspired by data reliability engineering work
undertaken during an internship.

All displayed records are synthetic.

## Dashboard Preview

![Power BI Reliability Dashboard](screenshots/reliability-overview.png)

## Business Objectives

The dashboard helps users:

- Monitor resource health.
- Identify unreliable data sources.
- Compare healthy and failed observations.
- Analyse consecutive failure patterns.
- Distinguish individual failures from incidents.
- Verify the latest recorded resource state.
- Explore metrics through interactive filtering.

## Technology Stack

| Technology | Purpose |
|---|---|
| Power BI Desktop | Dashboard development |
| Power Query | Data import and transformation |
| DAX | Semantic calculations and KPIs |
| CSV | Portable analytical datasets |
| PostgreSQL | Upstream demonstration data source |
| SQL | Analytical extraction and aggregation |

## Data Pipeline

    Synthetic monitoring responses
                 |
                 v
    JavaScript ETL normalisation
                 |
                 v
    TypeScript monitoring API
                 |
                 v
    PostgreSQL monitoring records
                 |
                 v
    SQL analytical extraction
                 |
                 v
    CSV datasets
                 |
                 v
    Power Query transformations
                 |
                 v
    Power BI semantic model
                 |
                 v
    Interactive reliability dashboard

The Power BI report consumes exported CSV
snapshots rather than connecting directly
to a production database.

## Dashboard Components

### KPI Cards

- Total Observations
- Observed Healthy Rate
- Total Incidents
- Healthy Resources

### Resource Reliability

A 100% stacked bar chart compares healthy
and error observations across resources.

### Observation Distribution

A doughnut chart displays the distribution
of healthy and failed observations.

### Historical Failure Trend

A line chart demonstrates consecutive
failures and recovery patterns for Orders Feed.

The horizontal axis represents observation
sequence rather than elapsed time.

### Resource Status

A conditionally formatted table displays
the latest resource health, cumulative
incident count and current failure streak.

### Resource Slicer

An interactive slicer enables resource-level
analysis across the applicable dashboard visuals.

## Analytical Findings

### Overall Results

| Metric | Result |
|---|---:|
| Total resources | 3 |
| Total observations | 10 |
| Healthy observations | 6 |
| Error observations | 4 |
| Observed healthy rate | 60% |
| Observed error rate | 40% |
| Cumulative incidents | 2 |
| Currently healthy resources | 3/3 |

### Resource-Level Results

| Resource | Observations | Healthy Rate | Incidents |
|---|---:|---:|---:|
| Orders Feed | 8 | 50% | 2 |
| Inventory Feed | 1 | 100% | 0 |
| Supplier API | 1 | 100% | 0 |

Orders Feed accounts for all four failed
observations in the demonstration dataset.

The failures form two separate incidents,
each followed by a recovery.

The maximum recorded consecutive failure
streak is two.

All three resources are healthy in the
latest exported snapshot.

Inventory Feed and Supplier API each have
only one observation. Their observed healthy
rates are not evidence of long-term reliability.

## Metric Interpretation

Observed healthy rate is calculated as:

    Healthy observations / Total observations

It represents observation-level health,
not time-based service uptime.

An incident represents a failure episode,
which may contain multiple failed observations.

Current resource health represents the latest
recorded state rather than historical performance.

A resource may therefore be currently healthy
despite having experienced previous incidents.

## Semantic Data Model

The report uses three imported tables:

- Resource State
- Monitoring Events
- Notification Summary

Resource State acts as a shared resource
dimension and latest-state snapshot.

Two active one-to-many relationships
provide single-direction filter propagation.

The model contains 10 DAX measures and
one calculated display-name column.

See [Data Model](data-model.md) for the
table definitions and relationship design.

See [DAX Measures](dax-measures.md) for
the implemented calculations.

## Reproducing the Dashboard

### Requirements

- Microsoft Power BI Desktop.
- The three published synthetic CSV datasets.
- The semantic data model documentation.
- The published DAX measure definitions.

### Instructions

1. Create a new report in Power BI Desktop.
2. Import the three CSV datasets from ../datasets/.
3. Configure column types using data-model.md.
4. Create the documented table relationships.
5. Recreate the calculated column and measures
   using dax-measures.md.
6. Build the KPI cards, stacked bar chart, donut chart,
   historical failure trend, resource status table
   and resource slicer.
7. Use the dashboard screenshot as a visual reference.
8. Compare the results with the documented validation
   values.

The original PBIX file is retained locally and is not
included in the public repository.

These instructions describe a manual reconstruction.
An independent cross-machine reconstruction has not
been formally validated.

## Validation

The analytical component includes:

- Source dataset row-count reconciliation.
- Unique resource identifier checks.
- Unique event identifier checks.
- Resource relationship integrity checks.
- Healthy and error observation reconciliation.
- Resource-level slicer testing.
- Dashboard visual verification.
- DAX expression documentation.

## Engineering Skills Demonstrated

- ETL pipeline integration
- SQL analytical data extraction
- Data quality validation
- Analytical data modelling
- Power Query transformations
- DAX measure development
- Filter context management
- Operational KPI development
- Incident and reliability analytics
- Interactive dashboard development
- Technical documentation
- Reproducible analytical reporting

## Limitations

- Static synthetic demonstration dataset.
- No live production monitoring connection.
- No scheduled Power BI Service refresh.
- Observed healthy rate is not service uptime.
- Current health is snapshot-based.
- Small sample sizes limit statistical inference.
- Notification Summary is aggregated.
- External notification delivery is not measured.
- Formal portability testing was omitted; cross-machine refresh remains unverified.

## Data Privacy

The report contains synthetic demonstration
records and is separate from company
production systems.

No production credentials, customer records
or confidential business datasets are required.

This dashboard does not represent actual
company operational performance.