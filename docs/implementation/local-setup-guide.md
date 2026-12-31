# Local Setup and Reproduction Guide

## 1. Purpose

This guide describes how to explore, test and
reproduce the independent Data Pipeline Reliability
Monitor demonstration.

The implementation uses synthetic data and
isolated local infrastructure.

No company credentials, production database
access or external automation accounts are required.

## 2. Reproduction Options

| Option | Requirements |
|---|---|
| Read documentation | Web browser |
| Explore analytics | Power BI Desktop |
| Execute unit tests | Node.js |
| Execute full ETL demonstration | Docker, Supabase CLI, Node.js and PowerShell |

The complete infrastructure is not required
to review the architecture or Power BI dashboard.

## 3. Prerequisites

The recorded development environment uses:

| Tool | Recorded Version |
|---|---|
| Git | 2.51.0.windows.2 |
| Docker | 27.4.0 |
| Supabase CLI | 2.114.0 |
| Node.js | 22.13.1 |
| npm | 10.9.2 |
| PowerShell | 5.1 |
| PostgreSQL | 17.6 |
| Power BI Desktop | Windows desktop application |

Install the required tools using their
official installation instructions.

The recorded versions describe the tested
environment rather than minimum requirements.

See [Development Environment](development-environment.md).

## 4. Obtain the Repository

Download or clone the approved repository.

Open PowerShell and navigate to its root folder.

All commands in this guide assume execution
from the repository root unless stated otherwise.

Confirm the expected configuration exists:

    Test-Path .\supabase\config.toml
    Test-Path .\supabase\seed.sql
    Test-Path .\integrations\javascript\run-etl-demo.mjs

Each command should return True.

## 5. Local Isolation and Safety

Confirm the project has not been linked
to a remote Supabase project:

    if (Test-Path ".\supabase\.temp\project-ref") {
        throw "Remote project reference detected."
    }

Inspect the local project identifier:

    Select-String -Path ".\supabase\config.toml" -Pattern "^project_id"

Expected identifier:

    data-pipeline-reliability-monitor

The absence of a remote project reference
is a preliminary isolation check, not a
complete security guarantee.

Do not execute remote linking, deployment
or database push commands.

Do not reuse company credentials.

Do not expose the local monitoring API
to the public internet.

## 6. Run Unit Tests

Unit tests can be executed without
starting the local database.

### JavaScript Normalization

    node --test tests/unit/normalize-response.test.mjs tests/unit/normalize-response-edge.test.mjs

Recorded expected result:

    Tests: 54
    Passed: 54
    Failed: 0

### TypeScript API

    node --experimental-strip-types --test tests/unit/state-api-validation.test.mjs tests/unit/state-api-handler.test.mjs tests/unit/state-api-rpc-regression.test.mjs

Recorded expected result:

    Tests: 48
    Passed: 48
    Failed: 0

These suites use synthetic inputs and
mocked dependencies.

The TypeScript command uses the experimental
type-stripping capability of the recorded
Node.js version.

## 7. Start Local Infrastructure

Start Docker Desktop and wait for its
container engine to become available.

Verify the development tools:

    docker version
    docker context show
    supabase.cmd --version
    node --version

The recorded Docker context is desktop-linux.

Confirm the required ports are available.

| Service | Port |
|---|---:|
| API | 55321 |
| PostgreSQL | 55322 |
| Studio | 55323 |
| SMTP | 55324 |
| Analytics | 55327 |
| Database pooler | 55329 |

Some configured optional services may
not be active in every local session.

Start the local stack:

    supabase.cmd start

On a fresh local instance, the CLI
initializes the database using the
repository migrations and seed configuration.

Existing local instances may retain
previous demonstration records.

Do not reset an existing database
without reviewing its contents.

The CLI may display locally generated
credentials during startup.

Do not publish those credentials or
include them in screenshots.

## 8. Verify Database Initialization

The recorded database container name is:

    supabase_db_data-pipeline-reliability-monitor

Verify the resource seed records:

    docker exec supabase_db_data-pipeline-reliability-monitor psql -U postgres -d postgres -c "SELECT resource_id, status, consecutive_failures, incident_number FROM public.resource_state ORDER BY resource_id;"

A fresh initialized database should contain:

| Resource | Status | Failures | Incidents |
|---|---|---:|---:|
| inventory_feed | UNKNOWN | 0 | 0 |
| orders_feed | UNKNOWN | 0 | 0 |
| supplier_api | UNKNOWN | 0 | 0 |

Existing local databases may contain
different resource states.

The seed uses ON CONFLICT DO NOTHING
and does not overwrite existing state.

## 9. Generate a Local Monitoring Secret

The monitoring API uses an independently
generated shared secret for local requests.

Generate a cryptographically random
32-byte value represented as 64 hexadecimal
characters.

Execute the following PowerShell commands:

    $SecretFile = Join-Path (Get-Location) "supabase\functions\.env.local"

    if (Test-Path -LiteralPath $SecretFile) {
        throw "Local secret file already exists. Do not overwrite it."
    }

    $Bytes = New-Object byte[] 32
    $Rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()

    try {
        $Rng.GetBytes($Bytes)
    }
    finally {
        $Rng.Dispose()
    }

    $Secret = [BitConverter]::ToString($Bytes).Replace("-", "").ToLowerInvariant()

    $Utf8 = New-Object System.Text.UTF8Encoding($false)

    [System.IO.File]::WriteAllText(
        $SecretFile,
        "MONITOR_SECRET=$Secret",
        $Utf8
    )

    Remove-Variable Secret, Bytes

The generated file is:

    supabase/functions/.env.local

Never publish this file.

Verify that it is excluded from Git
before staging repository files.

The local runtime supplies its internal
database service credentials separately.

Do not manually embed service-role
credentials into the ETL runner.

## 10. Start the Monitoring API

Open two PowerShell windows.

Both windows must use the repository root
as their working directory.

### Terminal A - API Runtime

Execute:

    supabase.cmd functions serve --env-file ".\supabase\functions\.env.local" --no-verify-jwt

Keep this terminal running.

The local monitoring endpoint is:

    http://127.0.0.1:55321/functions/v1/reliability-monitor

JWT gateway verification is disabled
for this isolated local demonstration.

The API applies its own monitoring-secret
authentication and request validation.

This configuration is not a recommendation
for public production deployment.

## 11. Execute the ETL Demonstration

### Terminal B - ETL Runner

Record the observation count before execution:

    docker exec supabase_db_data-pipeline-reliability-monitor psql -U postgres -d postgres -c "SELECT COUNT(*) FROM public.monitoring_events;"

Load the local monitoring secret without
displaying it:

    $SecretFile = ".\supabase\functions\.env.local"

    $SecretLine = Get-Content -LiteralPath $SecretFile |
        Where-Object { $_ -match "^MONITOR_SECRET=" } |
        Select-Object -First 1

    if (-not $SecretLine) {
        throw "Monitoring secret not found."
    }

    $Secret = $SecretLine.Substring("MONITOR_SECRET=".Length)

    if ($Secret -notmatch "^[0-9a-fA-F]{64}$") {
        throw "Invalid monitoring secret format."
    }

    $env:MONITOR_SECRET = $Secret

    try {

        node ".\integrations\javascript\run-etl-demo.mjs"

        if ($LASTEXITCODE -ne 0) {
            throw "ETL demonstration failed."
        }

    }
    finally {

        Remove-Item Env:\MONITOR_SECRET -ErrorAction SilentlyContinue

        Remove-Variable Secret, SecretLine -ErrorAction SilentlyContinue

    }

The runner extracts, transforms and loads
six synthetic monitoring observations.

The recorded demonstration accepted
all six observations.

Repeated execution may create additional
observations and incidents because the
runner uses new observation timestamps.

Do not treat the runner as a database
reset or idempotent seed operation.

## 12. Verify Database Results

Check the observation count after execution:

    docker exec supabase_db_data-pipeline-reliability-monitor psql -U postgres -d postgres -c "SELECT COUNT(*) FROM public.monitoring_events;"

For an uninterrupted successful run with
no competing observation writers,
the count should increase by six.

Inspect resource-level observation totals:

    docker exec supabase_db_data-pipeline-reliability-monitor psql -U postgres -d postgres -c "SELECT resource_id, status, COUNT(*) AS observations FROM public.monitoring_events GROUP BY resource_id, status ORDER BY resource_id, status;"

Inspect current resource state:

    docker exec supabase_db_data-pipeline-reliability-monitor psql -U postgres -d postgres -c "SELECT resource_id, status, consecutive_failures, incident_number FROM public.resource_state ORDER BY resource_id;"

The recorded ETL demonstration increased
the database event count from four to ten.

The four earlier events came from
functional API validation.

A fresh database starts with zero
monitoring events, so its first ETL
execution is expected to produce six
events rather than ten.

The bundled Power BI snapshot contains
the previously recorded ten-event history.

## 13. Database Verification Scripts

The repository includes:

- [Migration Verification](../../scripts/verification/verify-migration.ps1)
- [SQL Regression Verification](../../scripts/verification/verify-regression.ps1)
- [Full Migration Verification](../../scripts/verification/verify-full-migration.ps1)
- [Concurrency Validation](../../tests/concurrency/test-concurrent-claims.ps1)

Review each script before execution.

The recorded verification process uses
disposable local test databases.

These scripts must not be directed
toward production infrastructure.

See the [Validation Report](../testing/validation-report.md)
for recorded results and limitations.

## 14. Explore Power BI

The published repository provides a dashboard screenshot,
three synthetic CSV datasets, semantic model documentation
and DAX measure definitions.

See:

- [Power BI dashboard documentation](../../analytics/power-bi/README.md)
- [Dashboard preview](../../analytics/power-bi/screenshots/reliability-overview.png)
- [Data model](../../analytics/power-bi/data-model.md)
- [DAX measures](../../analytics/power-bi/dax-measures.md)

The original PBIX file is retained locally and is not
distributed through the public repository.

To reconstruct the dashboard, follow the Power BI
documentation using the published synthetic datasets.

The archived dashboard represents a static snapshot of
10 observations, including 6 healthy and 4 error
observations, 2 incidents and 3 currently healthy resources.

Running the local ETL demonstration does not automatically
refresh the archived analytics datasets.

Cross-machine reconstruction has not been formally tested.

## 15. Troubleshooting

| Issue | Suggested Action |
|---|---|
| Docker unavailable | Start Docker Desktop and verify the container engine |
| Port conflict | Identify the conflicting local service before continuing |
| PowerShell blocks npm command wrapper | Use supabase.cmd instead of supabase.ps1 |
| API unavailable | Confirm the local function runtime is running |
| HTTP 401 | Verify both terminals use the same local monitoring secret |
| HTTP 400 | Review request validation and the observation contract |
| Missing seed records | Review local migration and seed initialization |
| Unexpected observation count | Check the pre-run count and previous executions |
| Power BI source error | Update DatasetFolder to the correct local CSV directory |
| Unit test failure | Compare tool versions and review the failing assertion |

Do not disable system-wide security
controls to resolve local setup issues.

Do not bypass API authentication.

## 16. Safe Shutdown

Stop the function runtime using Ctrl+C
in Terminal A.

If the local function process does not
terminate, close only its dedicated terminal.

Review the local CLI shutdown command:

    supabase.cmd stop --help

Use the standard local stop command
from the verified repository root:

    supabase.cmd stop

Do not use destructive reset or
volume-removal options unless explicitly
intended for disposable local data.

## 17. Reproduction Limitations

- The recorded environment is Windows-based.
- The guide consolidates previously tested commands.
- A complete clean-machine reproduction has not been performed.
- No remote production infrastructure is required.
- No live external monitoring service is implemented.
- No actual WhatsApp notifications are sent.
- No production performance benchmark is claimed.
- Power BI uses a static synthetic snapshot.
- Cross-machine Power BI refresh remains unverified.

The implementation is intended for
portfolio evaluation and local engineering
demonstration, not production deployment.