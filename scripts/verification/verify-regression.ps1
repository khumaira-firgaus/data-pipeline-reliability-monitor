param(
    [string]$Root = (
        Split-Path -Parent (
            Split-Path -Parent $PSScriptRoot
        )
    )
)

$ErrorActionPreference = "Stop"

$Container = "supabase_db_data-pipeline-reliability-monitor"

$Timestamp = Get-Date -Format "yyyyMMddHHmmss"

$Suffix = [guid]::NewGuid().ToString("N").Substring(0,8)

$Database = "reliability_regression_${Timestamp}_${Suffix}"

$Report = Join-Path $Root `
    "docs\testing\g4-regression-$Timestamp-$Suffix.log"

$MigrationDir = Join-Path $Root "supabase\migrations"

$SeedFile = Join-Path $Root "supabase\seed.sql"

$Created = $false
$Passed = 0

function Write-Log {
    param([string]$Message)

    Write-Host $Message

    Add-Content -LiteralPath $Report `
        -Value $Message -Encoding UTF8
}

function Assert-Test {
    param(
        [string]$Name,
        [bool]$Condition
    )

    if (-not $Condition) {
        Write-Log "[FAIL] $Name"
        throw "Assertion failed: $Name"
    }

    $script:Passed++

    Write-Log "[PASS] $Name"
}

function Invoke-Sql {
    param(
        [string]$Db,
        [string]$Sql
    )

    $Result = docker exec $Container psql `
        -U postgres `
        -d $Db `
        -X -q -A -t `
        -v ON_ERROR_STOP=1 `
        -c $Sql

    if ($LASTEXITCODE -ne 0) {
        throw "SQL execution failed in $Db"
    }

    return ($Result -join "`n").Trim()
}

function Invoke-SqlFile {
    param([string]$File)

    if (-not (Test-Path -LiteralPath $File)) {
        throw "SQL file not found: $File"
    }

    $TempLog = Join-Path $env:TEMP `
        ("migration-" +
        [guid]::NewGuid().ToString("N") + ".log")

    try {

        $Command = 'docker exec -i {0} psql -U postgres -d {1} -X -v ON_ERROR_STOP=1 < "{2}" > "{3}" 2>&1' -f `
            $Container, $Database, $File, $TempLog

        cmd.exe /d /c $Command

        $ExitCode = $LASTEXITCODE

        $Output = Get-Content -LiteralPath $TempLog

        $Output | Add-Content `
            -LiteralPath $Report -Encoding UTF8

        if ($ExitCode -ne 0) {

            $Output | Write-Host

            throw "SQL file execution failed: $File"
        }

        Write-Log (
            "[REPLAY PASS] " +
            (Split-Path $File -Leaf)
        )

    }
    finally {

        if (Test-Path -LiteralPath $TempLog) {
            Remove-Item -LiteralPath $TempLog -Force
        }

    }
}

# Verify local environment.

$Running = docker inspect `
    --format '{{.State.Running}}' $Container

if ($LASTEXITCODE -ne 0 -or $Running -ne "true") {
    throw "Local portfolio database is not running."
}

$PortMapping = docker port $Container 5432/tcp

if ($LASTEXITCODE -ne 0 -or
    $PortMapping -notmatch ':55322\s*$') {
    throw "Unexpected database port."
}

$Migrations = @(
    Get-ChildItem `
        -LiteralPath $MigrationDir `
        -Filter "*.sql" |
        Sort-Object Name
)

if ($Migrations.Count -ne 2) {
    throw "Expected exactly two migration files."
}

if ($Migrations[0].Name -ne
    "20261230090619_initial_reliability_schema.sql") {
    throw "Unexpected initial migration."
}

if ($Migrations[1].Name -notmatch
    '^\d{14}_reliability_functions\.sql$') {
    throw "Unexpected function migration filename."
}

if (-not (Test-Path -LiteralPath $SeedFile)) {
    throw "Synthetic seed file missing."
}

Write-Log "=== DATABASE REGRESSION VALIDATION ==="
Write-Log "Environment: Local synthetic database"
Write-Log "Temporary database: $Database"
Write-Log "Migration files: $($Migrations.Count)"

foreach ($File in $Migrations) {

    $Hash = Get-FileHash `
        -LiteralPath $File.FullName `
        -Algorithm SHA256

    Write-Log "$($File.Name)"
    Write-Log "SHA256: $($Hash.Hash)"
}

try {

    # Create empty disposable database.

    Invoke-Sql "postgres" `
        "CREATE DATABASE $Database WITH TEMPLATE template0;" |
        Out-Null

    $Created = $true

    Write-Log "Temporary database created."

    # Simulate Supabase baseline permissions.
    # Existing cluster roles are reused.

    Invoke-Sql $Database @"
GRANT USAGE ON SCHEMA public
TO anon, authenticated, service_role;

ALTER DEFAULT PRIVILEGES
FOR ROLE postgres IN SCHEMA public
GRANT ALL ON TABLES
TO anon, authenticated, service_role;

ALTER DEFAULT PRIVILEGES
FOR ROLE postgres IN SCHEMA public
GRANT ALL ON SEQUENCES
TO anon, authenticated, service_role;

ALTER DEFAULT PRIVILEGES
FOR ROLE postgres IN SCHEMA public
GRANT EXECUTE ON FUNCTIONS
TO anon, authenticated, service_role;
"@ | Out-Null

    Write-Log "Baseline permissions initialized."

    # Replay schema migration before seeding.

    Invoke-SqlFile $Migrations[0].FullName

    $TestCases = @(
        @{
            File = "schema-validation.sql"
            Expected = 44
        },
        @{
            File = "check-function-validation.sql"
            Expected = 16
        },
        @{
            File = "claim-function-validation.sql"
            Expected = 6
        },
        @{
            File = "confirm-function-validation.sql"
            Expected = 10
        },
        @{
            File = "function-security-validation.sql"
            Expected = 21
        },
        @{
            File = "notification-lifecycle-validation.sql"
            Expected = 8
        },
        @{
            File = "retry-idempotency-validation.sql"
            Expected = 12
        }
    )

    foreach ($Test in $TestCases) {

        # Install functions and seed after schema tests.

        if ($Test.File -eq "check-function-validation.sql") {

            Invoke-SqlFile $Migrations[1].FullName

            Invoke-SqlFile $SeedFile

        }

        $TestFile = Join-Path $Root `
            ("tests\integration\" + $Test.File)

        $Before = @(
            Get-Content -LiteralPath $Report |
                Where-Object {
                    $_ -match '\[PASS\]'
                }
        ).Count

        Write-Log ""
        Write-Log "Running: $($Test.File)"

        Invoke-SqlFile $TestFile

        $After = @(
            Get-Content -LiteralPath $Report |
                Where-Object {
                    $_ -match '\[PASS\]'
                }
        ).Count

        $Actual = $After - $Before

        if ($Actual -ne $Test.Expected) {
            throw (
                "Unexpected assertion count in " +
                $Test.File +
                ": expected " +
                $Test.Expected +
                ", received " +
                $Actual
            )
        }

        $Passed += $Actual

        Write-Log (
            "[SUITE PASS] " +
            $Test.File +
            " | " +
            $Actual +
            "/" +
            $Test.Expected
        )

    }

    # Verify that all test transactions rolled back.

    $Clean = Invoke-Sql $Database @"
SELECT (
    (SELECT count(*) FROM public.resource_state) = 3
    AND
    (SELECT count(*) FROM public.resource_state
     WHERE status = 'UNKNOWN'
       AND consecutive_failures = 0
       AND incident_number = 0
       AND last_checked_at IS NULL
       AND last_alert_confirmed_at IS NULL) = 3
    AND
    (SELECT count(*) FROM public.monitoring_events) = 0
    AND
    (SELECT count(*) FROM public.notification_reservations) = 0
);
"@

    if ($Clean -ne "t") {
        throw "Regression test rollback verification failed."
    }

    Write-Log "Regression rollback verification: PASS"

    Write-Log ""
    Write-Log "=== REGRESSION TEST SUMMARY ==="
    Write-Log "SQL test suites: 7"
    Write-Log "Expected assertions: 117"
    Write-Log "Passed assertions: $Passed"

}

finally {

    if ($Created) {

        Invoke-Sql "postgres" `
            "DROP DATABASE $Database WITH (FORCE);" |
            Out-Null

        $Remaining = Invoke-Sql "postgres" @"
SELECT count(*)
FROM pg_database
WHERE datname = '$Database';
"@

        if ($Remaining -ne "0") {
            throw "Temporary database cleanup failed."
        }

        Write-Log "Temporary database cleanup: PASS"
    }
}

if ($Passed -ne 117) {
    throw "Regression validation incomplete."
}

Write-Log "[PASS] REGRESSION_VALIDATION_COMPLETE"

Get-FileHash -LiteralPath $Report -Algorithm SHA256