-- Automated CONFIRM function integration tests.
-- Synthetic fixtures only.
-- All test records are rolled back.

BEGIN;

CREATE FUNCTION pg_temp.assert_confirm(
    p_name text,
    p_condition boolean
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_condition IS DISTINCT FROM true THEN
        RAISE EXCEPTION '[FAIL] %', p_name;
    END IF;

    RAISE NOTICE '[PASS] %', p_name;
END;
$$;

DO $$
BEGIN
    IF (
        SELECT count(*)
        FROM public.resource_state
        WHERE status = 'UNKNOWN'
          AND consecutive_failures = 0
          AND incident_number = 0
    ) <> 3
    OR EXISTS (
        SELECT 1 FROM public.monitoring_events
    )
    OR EXISTS (
        SELECT 1 FROM public.notification_reservations
    )
    THEN
        RAISE EXCEPTION 'Expected clean synthetic fixtures';
    END IF;
END;
$$;

SET LOCAL ROLE service_role;

DO $tests$

DECLARE
    v_check jsonb;
    v_claim jsonb;
    v_result jsonb;

    v_reservation_id uuid;
    v_token uuid;
    v_wrong_token uuid := gen_random_uuid();

    v_confirmed_at timestamptz;

    v_base timestamptz :=
        clock_timestamp() - interval '1 day';

BEGIN

    -- Create first failure reservation.

    v_check := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base
    );

    v_reservation_id :=
        (v_check->>'reservation_id')::uuid;

    -- CNF-01: Reject unclaimed reservation.

    v_result := public.confirm_notification(
        v_reservation_id,
        v_wrong_token
    );

    PERFORM pg_temp.assert_confirm(
        'CNF-01 Unclaimed reservation rejected',
        v_result->>'outcome' = 'NOT_CLAIMED'
    );

    -- Claim the reservation.

    v_claim := public.claim_notification(
        v_reservation_id
    );

    v_token := (v_claim->>'claim_token')::uuid;

    IF v_claim->>'outcome' IS DISTINCT FROM 'CLAIMED'
       OR v_token IS NULL
    THEN
        RAISE EXCEPTION 'Fixture claim failed';
    END IF;

    -- CNF-02: Incorrect token.

    v_result := public.confirm_notification(
        v_reservation_id,
        v_wrong_token
    );

    PERFORM pg_temp.assert_confirm(
        'CNF-02 Incorrect token rejected',
        v_result->>'outcome' = 'INVALID_TOKEN'
        AND EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_id = v_reservation_id
              AND reservation_status = 'CLAIMED'
              AND confirmed_at IS NULL
        )
    );

    -- CNF-03: Successful confirmation.

    v_result := public.confirm_notification(
        v_reservation_id,
        v_token
    );

    v_confirmed_at :=
        (v_result->>'confirmed_at')::timestamptz;

    PERFORM pg_temp.assert_confirm(
        'CNF-03 Valid confirmation accepted',
        v_result->>'outcome' = 'CONFIRMED'
        AND v_confirmed_at IS NOT NULL
        AND EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_id = v_reservation_id
              AND reservation_status = 'CONFIRMED'
              AND confirmed_at = v_confirmed_at
        )
    );

    -- CNF-04: Resource timestamp updated.

    PERFORM pg_temp.assert_confirm(
        'CNF-04 Resource alert timestamp updated',
        EXISTS (
            SELECT 1
            FROM public.resource_state
            WHERE resource_id = 'orders_feed'
              AND last_alert_confirmed_at = v_confirmed_at
        )
    );

    -- CNF-05: Repeat valid confirmation.

    v_result := public.confirm_notification(
        v_reservation_id,
        v_token
    );

    PERFORM pg_temp.assert_confirm(
        'CNF-05 Repeat confirmation is idempotent',
        v_result->>'outcome' = 'ALREADY_CONFIRMED'
    );

    -- CNF-06: Original timestamp preserved.

    PERFORM pg_temp.assert_confirm(
        'CNF-06 Original timestamp preserved',
        (v_result->>'confirmed_at')::timestamptz
            = v_confirmed_at
        AND EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_id = v_reservation_id
              AND confirmed_at = v_confirmed_at
        )
        AND EXISTS (
            SELECT 1
            FROM public.resource_state
            WHERE resource_id = 'orders_feed'
              AND last_alert_confirmed_at = v_confirmed_at
        )
    );

    -- CNF-07: Wrong token after confirmation.

    v_result := public.confirm_notification(
        v_reservation_id,
        v_wrong_token
    );

    PERFORM pg_temp.assert_confirm(
        'CNF-07 Wrong token after confirmation rejected',
        v_result->>'outcome' = 'INVALID_TOKEN'
    );

    -- CNF-08: Create and expire another claimed reservation.

    v_check := public.process_observation(
        'inventory_feed',
        'ERROR',
        'HTTP_500',
        v_base
    );

    v_reservation_id :=
        (v_check->>'reservation_id')::uuid;

    v_claim := public.claim_notification(
        v_reservation_id
    );

    v_token := (v_claim->>'claim_token')::uuid;

    UPDATE public.notification_reservations
    SET
        created_at =
            clock_timestamp() - interval '10 minutes',
        claimed_at =
            clock_timestamp() - interval '9 minutes',
        expires_at =
            clock_timestamp() - interval '5 minutes'
    WHERE reservation_id = v_reservation_id;

    v_result := public.confirm_notification(
        v_reservation_id,
        v_token
    );

    PERFORM pg_temp.assert_confirm(
        'CNF-08 Expired confirmation rejected',
        v_result->>'outcome' = 'EXPIRED'
        AND EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_id = v_reservation_id
              AND reservation_status = 'EXPIRED'
              AND confirmed_at IS NULL
        )
        AND EXISTS (
            SELECT 1
            FROM public.resource_state
            WHERE resource_id = 'inventory_feed'
              AND last_alert_confirmed_at IS NULL
        )
    );

    -- CNF-09: Claim invalidated by resource recovery.

    v_check := public.process_observation(
        'supplier_api',
        'ERROR',
        'HTTP_503',
        v_base
    );

    v_reservation_id :=
        (v_check->>'reservation_id')::uuid;

    v_claim := public.claim_notification(
        v_reservation_id
    );

    v_token := (v_claim->>'claim_token')::uuid;

    v_check := public.process_observation(
        'supplier_api',
        'HEALTHY',
        NULL,
        v_base + interval '15 minutes'
    );

    v_result := public.confirm_notification(
        v_reservation_id,
        v_token
    );

    PERFORM pg_temp.assert_confirm(
        'CNF-09 Invalidated confirmation rejected',
        v_result->>'outcome' = 'NOT_ELIGIBLE'
        AND EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_id = v_reservation_id
              AND reservation_status = 'INVALIDATED'
              AND confirmed_at IS NULL
        )
        AND EXISTS (
            SELECT 1
            FROM public.resource_state
            WHERE resource_id = 'supplier_api'
              AND status = 'HEALTHY'
              AND last_alert_confirmed_at IS NULL
        )
    );

    -- CNF-10: Missing token.

    v_result := public.confirm_notification(
        v_reservation_id,
        NULL
    );

    PERFORM pg_temp.assert_confirm(
        'CNF-10 Missing token rejected',
        v_result->>'outcome' = 'INVALID_TOKEN'
    );

END;

$tests$;

ROLLBACK;

SELECT 'CONFIRM_VALIDATION_COMPLETE' AS result;