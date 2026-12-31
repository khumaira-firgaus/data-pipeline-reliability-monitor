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

$Database = "reliability_full_replay_${Timestamp}_${Suffix}"

$Report = Join-Path $Root `
    "docs\testing\g4-full-migration-$Timestamp-$Suffix.log"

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

Write-Log "=== FULL MIGRATION REPLAY ==="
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

    # Replay migrations in chronological order.

    foreach ($File in $Migrations) {
        Invoke-SqlFile $File.FullName
    }

    # Insert synthetic seed resources.

    Invoke-SqlFile $SeedFile

    # MIG-01: Verify table count.

    $Result = Invoke-Sql $Database @"
SELECT count(*)
FROM information_schema.tables
WHERE table_schema = 'public'
AND table_type = 'BASE TABLE';
"@

    Assert-Test "MIG-01 Three tables reconstructed" `
        ($Result -eq "3")

    # MIG-02: Verify column count.

    $Result = Invoke-Sql $Database @"
SELECT count(*)
FROM information_schema.columns
WHERE table_schema = 'public'
AND table_name IN (
    'resource_state',
    'monitoring_events',
    'notification_reservations'
);
"@

    Assert-Test "MIG-02 Twenty-five columns reconstructed" `
        ($Result -eq "25")

    # MIG-03: Verify constraints.

    $Result = Invoke-Sql $Database @"
SELECT count(*)
FROM pg_constraint c
JOIN pg_class t ON t.oid = c.conrelid
JOIN pg_namespace n ON n.oid = t.relnamespace
WHERE n.nspname = 'public'
AND t.relname IN (
    'resource_state',
    'monitoring_events',
    'notification_reservations'
);
"@

    Assert-Test "MIG-03 Twenty-one constraints reconstructed" `
        ($Result -eq "21")

    # MIG-04: Verify indexes.

    $Result = Invoke-Sql $Database @"
SELECT count(*)
FROM pg_indexes
WHERE schemaname = 'public'
AND tablename IN (
    'resource_state',
    'monitoring_events',
    'notification_reservations'
);
"@

    Assert-Test "MIG-04 Seven indexes reconstructed" `
        ($Result -eq "7")

    # MIG-05: Verify RLS.

    $Result = Invoke-Sql $Database @"
SELECT count(*)
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
AND c.relname IN (
    'resource_state',
    'monitoring_events',
    'notification_reservations'
)
AND c.relrowsecurity;
"@

    Assert-Test "MIG-05 RLS enabled on all three tables" `
        ($Result -eq "3")

    # MIG-06: Verify exact function signatures.

    $Result = Invoke-Sql $Database @"
SELECT (
    to_regprocedure(
        'public.process_observation(text,text,text,timestamptz)'
    ) IS NOT NULL
    AND
    to_regprocedure(
        'public.claim_notification(uuid)'
    ) IS NOT NULL
    AND
    to_regprocedure(
        'public.confirm_notification(uuid,uuid)'
    ) IS NOT NULL
);
"@

    Assert-Test "MIG-06 All three function signatures exist" `
        ($Result -eq "t")

    # MIG-07: Verify function execution mode.

    $Result = Invoke-Sql $Database @"
SELECT count(*)
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
AND p.proname IN (
    'process_observation',
    'claim_notification',
    'confirm_notification'
)
AND NOT p.prosecdef
AND EXISTS (
    SELECT 1
    FROM unnest(p.proconfig) AS cfg(setting)
    WHERE setting IN (
        'search_path=',
        ('search_path=' || chr(34) || chr(34))
    )
);
"@

    Assert-Test "MIG-07 Invoker mode and empty search path" `
        ($Result -eq "3")

    # MIG-08: Verify function permissions.

    $Result = Invoke-Sql $Database @"
SELECT count(*)
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
AND p.proname IN (
    'process_observation',
    'claim_notification',
    'confirm_notification'
)
AND NOT has_function_privilege(
    'anon', p.oid, 'EXECUTE'
)
AND NOT has_function_privilege(
    'authenticated', p.oid, 'EXECUTE'
)
AND has_function_privilege(
    'service_role', p.oid, 'EXECUTE'
);
"@

    Assert-Test "MIG-08 Function permissions preserved" `
        ($Result -eq "3")

    # MIG-09: Verify synthetic resource identifiers.

    $Result = Invoke-Sql $Database @"
SELECT (
    array_agg(resource_id ORDER BY resource_id)
    =
    ARRAY[
        'inventory_feed',
        'orders_feed',
        'supplier_api'
    ]::text[]
)
FROM public.resource_state;
"@

    Assert-Test "MIG-09 Synthetic resources reconstructed" `
        ($Result -eq "t")

    # MIG-10: Verify clean initial state.

    $Result = Invoke-Sql $Database @"
SELECT (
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

    Assert-Test "MIG-10 Clean initial database state" `
        ($Result -eq "t")

    Write-Log ""
    Write-Log "=== FULL MIGRATION REPLAY SUMMARY ==="
    Write-Log "Migrations replayed: 2"
    Write-Log "Seed files executed: 1"
    Write-Log "Expected assertions: 10"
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

if ($Passed -ne 10) {
    throw "Full migration replay incomplete."
}

Write-Log "[PASS] FULL_MIGRATION_REPLAY_COMPLETE"

Get-FileHash -LiteralPath $Report -Algorithm SHA256