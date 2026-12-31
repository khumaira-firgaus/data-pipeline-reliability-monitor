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

$Database = "reliability_concurrency_${Timestamp}_${Suffix}"

$Report = Join-Path $Root `
    "docs\testing\g4-concurrency-$Timestamp-$Suffix.log"

$Jobs = @()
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

Write-Log "=== CONCURRENT CLAIM VALIDATION ==="
Write-Log "Workers: 5"
Write-Log "Environment: Local synthetic database"
Write-Log "Temporary database: $Database"

try {

    # Verify clean source database.

    $Clean = Invoke-Sql "postgres" @"
SELECT (
    (SELECT count(*) FROM public.resource_state) = 3
    AND
    (SELECT count(*) FROM public.resource_state
     WHERE status = 'UNKNOWN'
       AND consecutive_failures = 0
       AND incident_number = 0) = 3
    AND
    (SELECT count(*) FROM public.monitoring_events) = 0
    AND
    (SELECT count(*) FROM public.notification_reservations) = 0
);
"@

    if ($Clean -ne "t") {
        throw "Expected clean synthetic source database."
    }

    # Create an isolated database without cloning postgres.

    Invoke-Sql "postgres" `
        "CREATE DATABASE $Database WITH TEMPLATE template0;" |
        Out-Null

    $Created = $true

    Write-Log "Temporary database created."

    # Initialize permissions in the disposable database.

    Invoke-Sql $Database @"
GRANT USAGE ON SCHEMA public
TO anon, authenticated, service_role;
"@ | Out-Null

    # Install independently developed portfolio SQL.

    $SetupFiles = @(
        "supabase\migrations\20261230090619_initial_reliability_schema.sql",
        "supabase\migrations\20261230094149_reliability_functions.sql",
        "supabase\seed.sql"
    )

    foreach ($RelativePath in $SetupFiles) {

        $SqlFile = Join-Path $Root $RelativePath

        if (-not (Test-Path -LiteralPath $SqlFile)) {
            throw "Required setup file missing: $RelativePath"
        }

        $SetupLog = Join-Path $env:TEMP `
            ("reliability-setup-" +
            [guid]::NewGuid().ToString("N") + ".log")

        try {

            $Command = 'docker exec -i {0} psql -U postgres -d {1} -X -v ON_ERROR_STOP=1 < "{2}" > "{3}" 2>&1' -f `
                $Container, $Database, $SqlFile, $SetupLog

            cmd.exe /d /c $Command

            if ($LASTEXITCODE -ne 0) {

                Get-Content -LiteralPath $SetupLog

                throw "Setup failed: $RelativePath"
            }

            Write-Log "[SETUP PASS] $RelativePath"

        }
        finally {

            if (Test-Path -LiteralPath $SetupLog) {
                Remove-Item -LiteralPath $SetupLog -Force
            }

        }
    }

    $FixtureReady = Invoke-Sql $Database @"
SELECT (
    (SELECT count(*) FROM public.resource_state) = 3
    AND
    (SELECT count(*) FROM public.resource_state
     WHERE status = 'UNKNOWN') = 3
    AND
    (SELECT count(*) FROM public.monitoring_events) = 0
    AND
    (SELECT count(*) FROM public.notification_reservations) = 0
);
"@

    if ($FixtureReady -ne "t") {
        throw "Disposable database initialization failed."
    }

    Write-Log "Disposable database initialization: PASS"


    # Create one committed notification reservation.

    $FixtureSql = @"
SET ROLE service_role;

SELECT public.process_observation(
    'orders_feed',
    'ERROR',
    'HTTP_503',
    clock_timestamp() - interval '1 day'
);
"@

    $Fixture = (
        Invoke-Sql $Database $FixtureSql
    ) | ConvertFrom-Json

    if ($Fixture.outcome -ne "ACCEPTED" -or
        $Fixture.notification_type -ne "ERROR" -or
        -not $Fixture.reservation_id) {
        throw "Synthetic reservation creation failed."
    }

    $ReservationId = (
        [guid]$Fixture.reservation_id
    ).ToString()

    Write-Log "Synthetic reservation created."

    # Set a common future start time.
    # Each independent PostgreSQL session waits until it.

    $StartAt = Invoke-Sql $Database @"
SELECT (
    clock_timestamp() + interval '30 seconds'
)::text;
"@

    # Launch five independent background workers.

    foreach ($Worker in 1..5) {

        $Job = Start-Job -ArgumentList @(
            $Container,
            $Database,
            $ReservationId,
            $Worker,
            $StartAt
        ) -ScriptBlock {

            param(
                $Container,
                $Database,
                $ReservationId,
                $Worker,
                $StartAt
            )

            $ErrorActionPreference = "Stop"

            $Sql = @"
SET ROLE service_role;

SELECT pg_sleep(
    greatest(
        0,
        extract(epoch FROM (
            '$StartAt'::timestamptz -
            clock_timestamp()
        ))
    )
);

SELECT jsonb_build_object(
    'worker', $Worker,
    'backend_pid', pg_backend_pid(),
    'started_at', clock_timestamp(),
    'result', public.claim_notification(
        '$ReservationId'::uuid
    )
);
"@

            $Raw = docker exec $Container psql `
                -U postgres `
                -d $Database `
                -X -q -A -t `
                -v ON_ERROR_STOP=1 `
                -c $Sql

            if ($LASTEXITCODE -ne 0) {
                throw "Worker $Worker failed."
            }

            $Json = @(
                $Raw | Where-Object {
                    $_ -match '^\s*\{'
                }
            )

            if ($Json.Count -ne 1) {
                throw "Worker $Worker returned invalid output."
            }

            $Json[0]

        }

        $Jobs += $Job
    }

    Wait-Job -Job $Jobs -Timeout 90 |
        Out-Null

    $Results = @()

    foreach ($Job in $Jobs) {

        if ($Job.State -ne "Completed") {
            throw "Worker job failed or timed out: $($Job.Id)"
        }

        $Raw = Receive-Job -Job $Job -ErrorAction Stop

        $Results += (
            ($Raw -join "`n") | ConvertFrom-Json
        )
    }

    # Do not expose raw claim tokens in the report.

    foreach ($Result in (
        $Results | Sort-Object worker
    )) {

        $HasToken = [bool]$Result.result.claim_token

        Write-Log (
            "Worker {0} | PID {1} | {2} | Token: {3}" -f `
                $Result.worker,
                $Result.backend_pid,
                $Result.result.outcome,
                $HasToken
        )
    }

    $UniqueSessions = @(
        $Results.backend_pid |
            Sort-Object -Unique
    ).Count

    Assert-Test "CON-01 Five independent sessions" `
        ($UniqueSessions -eq 5)

    Assert-Test "CON-02 Five completed workers" `
        ($Results.Count -eq 5)

    $Winners = @(
        $Results | Where-Object {
            $_.result.outcome -eq "CLAIMED"
        }
    )

    $Rejected = @(
        $Results | Where-Object {
            $_.result.outcome -eq "ALREADY_CLAIMED"
        }
    )

    Assert-Test "CON-03 Exactly one successful claim" `
        ($Winners.Count -eq 1)

    Assert-Test "CON-04 Four duplicate claims rejected" `
        ($Rejected.Count -eq 4)

    $TokenHolders = @(
        $Results | Where-Object {
            $_.result.claim_token
        }
    )

    Assert-Test "CON-05 Token returned only to winner" `
        ($TokenHolders.Count -eq 1 -and
         [bool]$Winners[0].result.claim_token)

    # Check independent database evidence.

    $ClaimedCount = Invoke-Sql $Database @"
SELECT count(*)
FROM public.notification_reservations
WHERE reservation_id = '$ReservationId'::uuid
AND reservation_status = 'CLAIMED';
"@

    Assert-Test "CON-06 One claimed database reservation" `
        ($ClaimedCount -eq "1")

    $WinningToken = (
        [guid]$Winners[0].result.claim_token
    ).ToString()

    $TokenMatches = Invoke-Sql $Database @"
SELECT EXISTS (
    SELECT 1
    FROM public.notification_reservations
    WHERE reservation_id = '$ReservationId'::uuid
      AND claim_token = '$WinningToken'::uuid
      AND reservation_status = 'CLAIMED'
);
"@

    Assert-Test "CON-07 Winning token matches database" `
        ($TokenMatches -eq "t")

    # Confirm using only the winning token.

    $ConfirmSql = @"
SET ROLE service_role;

SELECT public.confirm_notification(
    '$ReservationId'::uuid,
    '$WinningToken'::uuid
);
"@

    $Confirmation = (
        Invoke-Sql $Database $ConfirmSql
    ) | ConvertFrom-Json

    Assert-Test "CON-08 Winning claim confirmed" `
        ($Confirmation.outcome -eq "CONFIRMED")

    $ConfirmedCount = Invoke-Sql $Database @"
SELECT count(*)
FROM public.notification_reservations
WHERE reservation_status = 'CONFIRMED';
"@

    Assert-Test "CON-09 One confirmed reservation" `
        ($ConfirmedCount -eq "1")

    $Replay = (
        Invoke-Sql $Database $ConfirmSql
    ) | ConvertFrom-Json

    Assert-Test "CON-10 Confirmation replay idempotent" `
        ($Replay.outcome -eq "ALREADY_CONFIRMED" -and
         $Replay.confirmed_at -eq $Confirmation.confirmed_at)

    Write-Log ""
    Write-Log "=== CONCURRENCY TEST SUMMARY ==="
    Write-Log "Expected assertions: 10"
    Write-Log "Passed assertions: $Passed"
    Write-Log "Workers: 5"
    Write-Log "Successful claims: $($Winners.Count)"
    Write-Log "Rejected claims: $($Rejected.Count)"
    Write-Log "Confirmed reservations: $ConfirmedCount"

}
finally {

    foreach ($Job in $Jobs) {

        if ($Job.State -eq "Running") {
            Stop-Job -Job $Job
        }

        Remove-Job -Job $Job -Force
    }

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
    throw "Concurrency validation incomplete."
}

Write-Log "[PASS] CONCURRENCY_VALIDATION_COMPLETE"

Get-FileHash -LiteralPath $Report -Algorithm SHA256