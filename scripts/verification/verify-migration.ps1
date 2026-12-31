$ErrorActionPreference = "Stop"

$Root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent

$Container = "supabase_db_data-pipeline-reliability-monitor"

$MigrationDir = Join-Path $Root "supabase\migrations"

$TestFile = Join-Path $Root "tests\integration\schema-validation.sql"

$Timestamp = Get-Date -Format "yyyyMMddHHmmss"

$Suffix = [guid]::NewGuid().ToString("N").Substring(0,8)

$ReplayDb = "reliability_replay_${Timestamp}_${Suffix}"

$Report = Join-Path $Root "docs\testing\g4-migration-replay-${Timestamp}-${Suffix}.log"

$Migrations = @(
    Get-ChildItem -LiteralPath $MigrationDir `
        -Filter "*_initial_reliability_schema.sql" `
        -File
)

if ($Migrations.Count -ne 1) {
    throw "Expected exactly one initial migration."
}

$Migration = $Migrations[0]

if (-not (Test-Path -LiteralPath $TestFile -PathType Leaf)) {
    throw "Database test file not found."
}

$Running = docker inspect --format '{{.State.Running}}' $Container

if ($LASTEXITCODE -ne 0 -or $Running -ne "true") {
    throw "Expected local portfolio container is not running."
}

$PortMapping = docker port $Container 5432/tcp

if ($LASTEXITCODE -ne 0 -or $PortMapping -notmatch ':55322\s*$') {
    throw "Unexpected database port."
}

if ($ReplayDb -notmatch '^reliability_replay_\d{14}_[a-f0-9]{8}$') {
    throw "Invalid temporary database name."
}

$Created = $false

try {

    Write-Host "`n=== CREATE TEMPORARY DATABASE ===" `
        -ForegroundColor Cyan

    docker exec $Container createdb `
        -U postgres `
        -T template0 `
        $ReplayDb

    if ($LASTEXITCODE -ne 0) {
        throw "Temporary database creation failed."
    }

    $Created = $true

    Write-Host "[PASS] Temporary database created." `
        -ForegroundColor Green

    # Reproduce the expected application-role access
    # and common Supabase public-schema default grants.

    $Bootstrap = @"
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
GRANT ALL ON TABLES TO anon, authenticated, service_role;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
GRANT ALL ON SEQUENCES TO anon, authenticated, service_role;
"@

    docker exec $Container psql `
        -U postgres `
        -d $ReplayDb `
        -X `
        -v ON_ERROR_STOP=1 `
        -c $Bootstrap

    if ($LASTEXITCODE -ne 0) {
        throw "Temporary database bootstrap failed."
    }

    Write-Host "`n=== REPLAY INITIAL MIGRATION ===" `
        -ForegroundColor Cyan

    $Command = 'docker exec -i {0} psql -U postgres -d {1} -X -v ON_ERROR_STOP=1 < "{2}" > "{3}" 2>&1' -f `
        $Container, $ReplayDb, $Migration.FullName, $Report

    cmd.exe /d /c $Command

    $MigrationExitCode = $LASTEXITCODE

    if ($MigrationExitCode -ne 0) {
        Get-Content -LiteralPath $Report
        throw "Migration replay failed."
    }

    Write-Host "[PASS] Migration replay completed." `
        -ForegroundColor Green

    Write-Host "`n=== RUN DATABASE TESTS ===" `
        -ForegroundColor Cyan

    $Command = 'docker exec -i {0} psql -U postgres -d {1} -X -v ON_ERROR_STOP=1 < "{2}" >> "{3}" 2>&1' -f `
        $Container, $ReplayDb, $TestFile, $Report

    cmd.exe /d /c $Command

    $TestExitCode = $LASTEXITCODE

    $Lines = @(Get-Content -LiteralPath $Report)

    $Passed = @(
        $Lines | Where-Object {
            $_ -match '\[PASS\]\s+(DB|SEC)-\d{2}'
        }
    ).Count

    $Failed = @(
        $Lines | Where-Object {
            $_ -match '\[FAIL\]'
        }
    ).Count

    $Lines | Where-Object {
        $_ -match '\[PASS\]|\[FAIL\]|ERROR:'
    } | ForEach-Object {
        if ($_ -match '\[PASS\]') {
            Write-Host $_ -ForegroundColor Green
        }
        else {
            Write-Host $_ -ForegroundColor Red
        }
    }

    $Summary = @(
        ""
        "=== MIGRATION REPLAY SUMMARY ==="
        "Migration: $($Migration.Name)"
        "Migration exit code: $MigrationExitCode"
        "Test exit code: $TestExitCode"
        "Expected tests: 44"
        "Passed tests: $Passed"
        "Failed assertions: $Failed"
    )

    $Summary | Add-Content -LiteralPath $Report -Encoding UTF8

    $Summary | ForEach-Object {
        Write-Host $_
    }

    if (
        $TestExitCode -ne 0 -or
        $Passed -ne 44 -or
        $Failed -ne 0 -or
        -not ($Lines -match 'SCHEMA_VALIDATION_COMPLETE')
    ) {
        throw "Migration validation failed."
    }

    Write-Host "[PASS] Migration passed all 44 database tests." `
        -ForegroundColor Green
}
finally {

    if ($Created) {

        Write-Host "`n=== CLEANUP TEMPORARY DATABASE ===" `
            -ForegroundColor Cyan

        docker exec $Container dropdb `
            -U postgres `
            $ReplayDb

        if ($LASTEXITCODE -eq 0) {

            Write-Host "[PASS] Temporary database removed." `
                -ForegroundColor Green

            if (Test-Path -LiteralPath $Report) {
                Add-Content -LiteralPath $Report `
                    -Value "Temporary database cleanup: PASS"
            }
        }
        else {
            throw "Temporary database cleanup failed: $ReplayDb"
        }
    }
}

Write-Host "`n[PASS] Migration replay verification completed." `
    -ForegroundColor Green

Get-FileHash -LiteralPath $Report -Algorithm SHA256