-- Independent portfolio database validation
-- Run using psql with ON_ERROR_STOP=1
-- Synthetic data only
-- All test rows are rolled back

BEGIN;

SET LOCAL TIME ZONE 'UTC';

-- Require an empty demonstration database.

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM public.resource_state)
       OR EXISTS (SELECT 1 FROM public.monitoring_events)
       OR EXISTS (SELECT 1 FROM public.notification_reservations)
    THEN
        RAISE EXCEPTION
            'Test requires empty demonstration tables';
    END IF;
END;
$$;

-- Temporary assertion helpers.

CREATE FUNCTION pg_temp.assert_true(
    test_name text,
    actual boolean
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
    IF actual IS DISTINCT FROM true THEN
        RAISE EXCEPTION '[FAIL] %', test_name;
    END IF;

    RAISE NOTICE '[PASS] %', test_name;
END;
$$;

CREATE FUNCTION pg_temp.expect_error(
    test_name text,
    statement text,
    expected_state text
)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
    actual_state text;
BEGIN
    BEGIN
        EXECUTE statement;
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS
            actual_state = RETURNED_SQLSTATE;
    END;

    IF actual_state IS DISTINCT FROM expected_state THEN
        RAISE EXCEPTION
            '[FAIL] %: expected %, received %',
            test_name,
            expected_state,
            coalesce(actual_state, 'NO ERROR');
    END IF;

    RAISE NOTICE '[PASS] %', test_name;
END;
$$;

-- =====================================================
-- RESOURCE STATE VALIDATION
-- =====================================================

INSERT INTO public.resource_state (resource_id)
VALUES ('orders_feed');

SELECT pg_temp.assert_true(
    'DB-01 Valid resource accepted',
    EXISTS (
        SELECT 1
        FROM public.resource_state
        WHERE resource_id = 'orders_feed'
          AND status = 'UNKNOWN'
          AND consecutive_failures = 0
    )
);

SELECT pg_temp.expect_error(
    'DB-02 Invalid resource identifier rejected',
    $q$
        INSERT INTO public.resource_state (resource_id)
        VALUES ('invalid_resource')
    $q$,
    '23514'
);

SELECT pg_temp.expect_error(
    'DB-03 Invalid status rejected',
    $q$
        UPDATE public.resource_state
        SET status = 'INVALID'
        WHERE resource_id = 'orders_feed'
    $q$,
    '23514'
);

SELECT pg_temp.expect_error(
    'DB-04 Negative failure count rejected',
    $q$
        UPDATE public.resource_state
        SET consecutive_failures = -1
        WHERE resource_id = 'orders_feed'
    $q$,
    '23514'
);

SELECT pg_temp.expect_error(
    'DB-05 Inconsistent healthy state rejected',
    $q$
        UPDATE public.resource_state
        SET status = 'HEALTHY',
            consecutive_failures = 3,
            last_checked_at = '2026-12-01T08:00:00Z'
        WHERE resource_id = 'orders_feed'
    $q$,
    '23514'
);

UPDATE public.resource_state
SET status = 'ERROR',
    consecutive_failures = 1,
    incident_number = 1,
    last_checked_at = '2026-12-01T08:00:00Z',
    first_failure_at = '2026-12-01T08:00:00Z'
WHERE resource_id = 'orders_feed';

SELECT pg_temp.assert_true(
    'DB-06 Valid failed state accepted',
    EXISTS (
        SELECT 1
        FROM public.resource_state
        WHERE resource_id = 'orders_feed'
          AND status = 'ERROR'
          AND consecutive_failures = 1
    )
);

-- =====================================================
-- MONITORING EVENT VALIDATION
-- =====================================================

INSERT INTO public.monitoring_events (
    resource_id,
    status,
    error_code,
    checked_at
)
VALUES (
    'orders_feed',
    'ERROR',
    'HTTP_503',
    '2026-12-01T08:00:00Z'
);

SELECT pg_temp.assert_true(
    'DB-07 Valid monitoring event accepted',
    (SELECT count(*) FROM public.monitoring_events) = 1
);

SELECT pg_temp.expect_error(
    'DB-08 Duplicate observation rejected',
    $q$
        INSERT INTO public.monitoring_events (
            resource_id, status, error_code, checked_at
        )
        VALUES (
            'orders_feed', 'ERROR', 'HTTP_503',
            '2026-12-01T08:00:00Z'
        )
    $q$,
    '23505'
);

SELECT pg_temp.expect_error(
    'DB-09 Missing error code rejected',
    $q$
        INSERT INTO public.monitoring_events (
            resource_id, status, checked_at
        )
        VALUES (
            'orders_feed', 'ERROR',
            '2026-12-01T08:15:00Z'
        )
    $q$,
    '23514'
);

SELECT pg_temp.expect_error(
    'DB-10 Healthy event with error code rejected',
    $q$
        INSERT INTO public.monitoring_events (
            resource_id, status, error_code, checked_at
        )
        VALUES (
            'orders_feed', 'HEALTHY', 'HTTP_503',
            '2026-12-01T08:15:00Z'
        )
    $q$,
    '23514'
);

SELECT pg_temp.expect_error(
    'DB-11 Invalid foreign key rejected',
    $q$
        INSERT INTO public.monitoring_events (
            resource_id, status, checked_at
        )
        VALUES (
            'inventory_feed', 'HEALTHY',
            '2026-12-01T08:15:00Z'
        )
    $q$,
    '23503'
);

-- =====================================================
-- NOTIFICATION RESERVATION VALIDATION
-- =====================================================

INSERT INTO public.notification_reservations (
    resource_id,
    incident_number,
    notification_type,
    created_at,
    expires_at
)
VALUES (
    'orders_feed',
    1,
    'ERROR',
    '2026-12-01T08:00:00Z',
    '2026-12-01T08:05:00Z'
);

SELECT pg_temp.assert_true(
    'DB-12 Valid reservation accepted',
    EXISTS (
        SELECT 1
        FROM public.notification_reservations
        WHERE reservation_status = 'RESERVED'
    )
);

SELECT pg_temp.expect_error(
    'DB-13 Multiple active reservations rejected',
    $q$
        INSERT INTO public.notification_reservations (
            resource_id, incident_number,
            notification_type, created_at, expires_at
        )
        VALUES (
            'orders_feed', 1, 'ERROR',
            '2026-12-01T08:00:00Z',
            '2026-12-01T08:05:00Z'
        )
    $q$,
    '23505'
);

SELECT pg_temp.expect_error(
    'DB-14 Invalid reservation expiry rejected',
    $q$
        UPDATE public.notification_reservations
        SET expires_at = '2026-12-01T07:59:00Z'
        WHERE resource_id = 'orders_feed'
    $q$,
    '23514'
);

SELECT pg_temp.expect_error(
    'DB-15 Claim without token rejected',
    $q$
        UPDATE public.notification_reservations
        SET reservation_status = 'CLAIMED',
            claimed_at = '2026-12-01T08:01:00Z'
        WHERE resource_id = 'orders_feed'
    $q$,
    '23514'
);

SELECT pg_temp.expect_error(
    'DB-16 Confirmation without claim rejected',
    $q$
        UPDATE public.notification_reservations
        SET reservation_status = 'CONFIRMED',
            confirmed_at = '2026-12-01T08:02:00Z'
        WHERE resource_id = 'orders_feed'
    $q$,
    '23514'
);

UPDATE public.notification_reservations
SET reservation_status = 'CLAIMED',
    claimed_at = '2026-12-01T08:01:00Z',
    claim_token = gen_random_uuid()
WHERE resource_id = 'orders_feed';

SELECT pg_temp.assert_true(
    'DB-17 Valid claim accepted',
    EXISTS (
        SELECT 1
        FROM public.notification_reservations
        WHERE reservation_status = 'CLAIMED'
          AND claim_token IS NOT NULL
    )
);

SELECT pg_temp.expect_error(
    'DB-18 Late confirmation rejected',
    $q$
        UPDATE public.notification_reservations
        SET reservation_status = 'CONFIRMED',
            confirmed_at = '2026-12-01T08:06:00Z'
        WHERE resource_id = 'orders_feed'
    $q$,
    '23514'
);

UPDATE public.notification_reservations
SET reservation_status = 'CONFIRMED',
    confirmed_at = '2026-12-01T08:02:00Z'
WHERE resource_id = 'orders_feed';

SELECT pg_temp.assert_true(
    'DB-19 Valid confirmation accepted',
    EXISTS (
        SELECT 1
        FROM public.notification_reservations
        WHERE reservation_status = 'CONFIRMED'
          AND confirmed_at IS NOT NULL
    )
);

-- =====================================================
-- SECURITY AND PERMISSION VALIDATION
-- =====================================================

SELECT pg_temp.assert_true(
    'SEC-01 RLS enabled on all three tables',
    (
        SELECT count(*)
        FROM pg_tables
        WHERE schemaname = 'public'
          AND tablename IN (
              'resource_state',
              'monitoring_events',
              'notification_reservations'
          )
          AND rowsecurity
    ) = 3
);

SELECT pg_temp.assert_true(
    'SEC-02 Anonymous table privileges denied',
    NOT EXISTS (
        SELECT 1
        FROM unnest(ARRAY[
            'public.resource_state',
            'public.monitoring_events',
            'public.notification_reservations'
        ]) AS t(table_name)
        CROSS JOIN unnest(ARRAY[
            'SELECT', 'INSERT', 'UPDATE', 'DELETE',
            'TRUNCATE', 'REFERENCES', 'TRIGGER'
        ]) AS p(privilege_name)
        WHERE has_table_privilege(
            'anon', t.table_name, p.privilege_name
        )
    )
);

SELECT pg_temp.assert_true(
    'SEC-03 Authenticated table privileges denied',
    NOT EXISTS (
        SELECT 1
        FROM unnest(ARRAY[
            'public.resource_state',
            'public.monitoring_events',
            'public.notification_reservations'
        ]) AS t(table_name)
        CROSS JOIN unnest(ARRAY[
            'SELECT', 'INSERT', 'UPDATE', 'DELETE',
            'TRUNCATE', 'REFERENCES', 'TRIGGER'
        ]) AS p(privilege_name)
        WHERE has_table_privilege(
            'authenticated',
            t.table_name,
            p.privilege_name
        )
    )
);

SELECT pg_temp.assert_true(
    'SEC-04 Backend read access granted',
    has_table_privilege(
        'service_role', 'public.resource_state', 'SELECT'
    )
    AND has_table_privilege(
        'service_role', 'public.monitoring_events', 'SELECT'
    )
    AND has_table_privilege(
        'service_role', 'public.notification_reservations',
        'SELECT'
    )
);

SELECT pg_temp.assert_true(
    'SEC-05 Backend state update granted',
    has_table_privilege(
        'service_role', 'public.resource_state', 'UPDATE'
    )
);

SELECT pg_temp.assert_true(
    'SEC-06 Backend event insertion granted',
    has_table_privilege(
        'service_role', 'public.monitoring_events', 'INSERT'
    )
);

SELECT pg_temp.assert_true(
    'SEC-07 Backend reservation processing granted',
    has_table_privilege(
        'service_role',
        'public.notification_reservations',
        'INSERT'
    )
    AND has_table_privilege(
        'service_role',
        'public.notification_reservations',
        'UPDATE'
    )
);

SELECT pg_temp.assert_true(
    'SEC-08 Backend delete and truncate denied',
    NOT EXISTS (
        SELECT 1
        FROM unnest(ARRAY[
            'public.resource_state',
            'public.monitoring_events',
            'public.notification_reservations'
        ]) AS t(table_name)
        CROSS JOIN unnest(ARRAY[
            'DELETE', 'TRUNCATE'
        ]) AS p(privilege_name)
        WHERE has_table_privilege(
            'service_role',
            t.table_name,
            p.privilege_name
        )
    )
);

SELECT pg_temp.assert_true(
    'SEC-09 Backend cannot directly insert resources',
    NOT has_table_privilege(
        'service_role', 'public.resource_state', 'INSERT'
    )
);

SELECT pg_temp.assert_true(
    'SEC-10 Backend cannot rewrite event history',
    NOT has_table_privilege(
        'service_role', 'public.monitoring_events', 'UPDATE'
    )
);

-- Actual role-based execution tests.

DO $$
BEGIN
    EXECUTE 'SET LOCAL ROLE anon';

    BEGIN
        PERFORM * FROM public.resource_state;

        RAISE EXCEPTION
            '[FAIL] SEC-11 Anonymous read unexpectedly allowed';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE
            '[PASS] SEC-11 Anonymous read denied';
    END;

    EXECUTE 'RESET ROLE';

    EXECUTE 'SET LOCAL ROLE authenticated';

    BEGIN
        PERFORM * FROM public.resource_state;

        RAISE EXCEPTION
            '[FAIL] SEC-12 Authenticated read unexpectedly allowed';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE
            '[PASS] SEC-12 Authenticated read denied';
    END;

    EXECUTE 'RESET ROLE';

    EXECUTE 'SET LOCAL ROLE service_role';

    IF NOT EXISTS (
        SELECT 1
        FROM public.resource_state
        WHERE resource_id = 'orders_feed'
    ) THEN
        RAISE EXCEPTION
            '[FAIL] SEC-13 Backend read failed';
    END IF;

    RAISE NOTICE '[PASS] SEC-13 Backend read succeeded';

    EXECUTE 'RESET ROLE';
END;
$$;

-- =====================================================
-- ADDITIONAL SEQUENCE SECURITY VALIDATION
-- =====================================================

SELECT pg_temp.assert_true(
    'SEC-14 Anonymous sequence USAGE denied',
    NOT has_sequence_privilege(
        'anon',
        'public.monitoring_events_event_id_seq',
        'USAGE'
    )
);

SELECT pg_temp.assert_true(
    'SEC-15 Anonymous sequence SELECT denied',
    NOT has_sequence_privilege(
        'anon',
        'public.monitoring_events_event_id_seq',
        'SELECT'
    )
);

SELECT pg_temp.assert_true(
    'SEC-16 Anonymous sequence UPDATE denied',
    NOT has_sequence_privilege(
        'anon',
        'public.monitoring_events_event_id_seq',
        'UPDATE'
    )
);

SELECT pg_temp.assert_true(
    'SEC-17 Authenticated sequence USAGE denied',
    NOT has_sequence_privilege(
        'authenticated',
        'public.monitoring_events_event_id_seq',
        'USAGE'
    )
);

SELECT pg_temp.assert_true(
    'SEC-18 Authenticated sequence SELECT denied',
    NOT has_sequence_privilege(
        'authenticated',
        'public.monitoring_events_event_id_seq',
        'SELECT'
    )
);

SELECT pg_temp.assert_true(
    'SEC-19 Authenticated sequence UPDATE denied',
    NOT has_sequence_privilege(
        'authenticated',
        'public.monitoring_events_event_id_seq',
        'UPDATE'
    )
);

SELECT pg_temp.assert_true(
    'SEC-20 Backend sequence USAGE granted',
    has_sequence_privilege(
        'service_role',
        'public.monitoring_events_event_id_seq',
        'USAGE'
    )
);

SELECT pg_temp.assert_true(
    'SEC-21 Backend sequence SELECT granted',
    has_sequence_privilege(
        'service_role',
        'public.monitoring_events_event_id_seq',
        'SELECT'
    )
);

SELECT pg_temp.assert_true(
    'SEC-22 Backend sequence UPDATE denied',
    NOT has_sequence_privilege(
        'service_role',
        'public.monitoring_events_event_id_seq',
        'UPDATE'
    )
);

-- PostgreSQL 17 table maintenance privileges.

SELECT pg_temp.assert_true(
    'SEC-23 Anonymous MAINTAIN denied',
    NOT EXISTS (
        SELECT 1
        FROM unnest(ARRAY[
            'public.resource_state',
            'public.monitoring_events',
            'public.notification_reservations'
        ]) AS t(table_name)
        WHERE has_table_privilege(
            'anon', t.table_name, 'MAINTAIN'
        )
    )
);

SELECT pg_temp.assert_true(
    'SEC-24 Authenticated MAINTAIN denied',
    NOT EXISTS (
        SELECT 1
        FROM unnest(ARRAY[
            'public.resource_state',
            'public.monitoring_events',
            'public.notification_reservations'
        ]) AS t(table_name)
        WHERE has_table_privilege(
            'authenticated', t.table_name, 'MAINTAIN'
        )
    )
);

SELECT pg_temp.assert_true(
    'SEC-25 Backend MAINTAIN denied',
    NOT EXISTS (
        SELECT 1
        FROM unnest(ARRAY[
            'public.resource_state',
            'public.monitoring_events',
            'public.notification_reservations'
        ]) AS t(table_name)
        WHERE has_table_privilege(
            'service_role', t.table_name, 'MAINTAIN'
        )
    )
);

ROLLBACK;

SELECT 'SCHEMA_VALIDATION_COMPLETE' AS result;