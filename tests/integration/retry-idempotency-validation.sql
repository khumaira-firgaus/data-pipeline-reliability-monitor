-- =====================================================
-- Reliability Monitor: Retry and Idempotency Validation
-- Synthetic integration tests.
-- All fixture changes are rolled back.
-- =====================================================

BEGIN;

CREATE FUNCTION pg_temp.assert_retry(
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

-- Verify clean synthetic fixtures.

DO $$
BEGIN
    IF (
        SELECT count(*)
        FROM public.resource_state
    ) <> 3
    OR (
        SELECT count(*)
        FROM public.resource_state
        WHERE status = 'UNKNOWN'
          AND consecutive_failures = 0
          AND incident_number = 0
          AND last_alert_confirmed_at IS NULL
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
    v_confirm jsonb;
    v_replay jsonb;

    v_original_id uuid;
    v_replacement_id uuid;

    v_original_token uuid;
    v_replacement_token uuid;

    v_state_before jsonb;
    v_state_after jsonb;

    v_reservations_before jsonb;
    v_reservations_after jsonb;

    v_events_before jsonb;
    v_events_after jsonb;

    v_base timestamptz :=
        clock_timestamp() - interval '1 day';

BEGIN

    -- RTY-01: Create and claim initial reservation.

    v_check := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base
    );

    v_original_id :=
        (v_check->>'reservation_id')::uuid;

    v_claim := public.claim_notification(
        v_original_id
    );

    v_original_token :=
        (v_claim->>'claim_token')::uuid;

    PERFORM pg_temp.assert_retry(
        'RTY-01 Initial reservation claimed',
        v_check->>'outcome' = 'ACCEPTED'
        AND v_claim->>'outcome' = 'CLAIMED'
        AND v_original_id IS NOT NULL
        AND v_original_token IS NOT NULL
    );

    -- Simulate interrupted processing and expiry.
    -- Shift timestamps together to preserve constraints.

    UPDATE public.notification_reservations
    SET
        created_at =
            created_at - interval '10 minutes',
        claimed_at =
            claimed_at - interval '10 minutes',
        expires_at =
            expires_at - interval '10 minutes'
    WHERE reservation_id = v_original_id;

    -- RTY-02: Expired confirmation rejected.

    v_confirm := public.confirm_notification(
        v_original_id,
        v_original_token
    );

    PERFORM pg_temp.assert_retry(
        'RTY-02 Expired confirmation rejected',
        v_confirm->>'outcome' = 'EXPIRED'
        AND EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_id = v_original_id
              AND confirmed_at IS NULL
        )
    );

    -- RTY-03: New observation creates replacement.

    v_check := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base + interval '15 minutes'
    );

    v_replacement_id :=
        (v_check->>'reservation_id')::uuid;

    PERFORM pg_temp.assert_retry(
        'RTY-03 Replacement reservation created',
        v_check->>'outcome' = 'ACCEPTED'
        AND v_check->>'notification_type' = 'ERROR'
        AND (v_check->>'notification_required')::boolean
        AND v_replacement_id IS NOT NULL
        AND v_replacement_id <> v_original_id
    );

    -- RTY-04: Original reservation expired.

    PERFORM pg_temp.assert_retry(
        'RTY-04 Original reservation marked expired',
        EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_id = v_original_id
              AND reservation_status = 'EXPIRED'
              AND confirmed_at IS NULL
        )
    );

    -- RTY-05: Replacement remains in same incident.

    PERFORM pg_temp.assert_retry(
        'RTY-05 Replacement belongs to same incident',
        EXISTS (
            SELECT 1
            FROM public.notification_reservations a
            JOIN public.notification_reservations b
              ON a.resource_id = b.resource_id
             AND a.incident_number = b.incident_number
            WHERE a.reservation_id = v_original_id
              AND b.reservation_id = v_replacement_id
              AND b.reservation_status = 'RESERVED'
              AND b.notification_type = 'ERROR'
        )
    );

    -- RTY-06: Replacement claimed with new token.

    v_claim := public.claim_notification(
        v_replacement_id
    );

    v_replacement_token :=
        (v_claim->>'claim_token')::uuid;

    PERFORM pg_temp.assert_retry(
        'RTY-06 Replacement claimed with new token',
        v_claim->>'outcome' = 'CLAIMED'
        AND v_replacement_token IS NOT NULL
        AND v_replacement_token <> v_original_token
    );

    -- RTY-07: Old token cannot confirm replacement.

    v_confirm := public.confirm_notification(
        v_replacement_id,
        v_original_token
    );

    PERFORM pg_temp.assert_retry(
        'RTY-07 Old token rejected',
        v_confirm->>'outcome' = 'INVALID_TOKEN'
        AND EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_id = v_replacement_id
              AND reservation_status = 'CLAIMED'
              AND claim_token = v_replacement_token
              AND confirmed_at IS NULL
        )
    );

    -- RTY-08: Correct token confirms replacement.

    v_confirm := public.confirm_notification(
        v_replacement_id,
        v_replacement_token
    );

    PERFORM pg_temp.assert_retry(
        'RTY-08 Replacement successfully confirmed',
        v_confirm->>'outcome' = 'CONFIRMED'
        AND EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_id = v_replacement_id
              AND reservation_status = 'CONFIRMED'
              AND confirmed_at IS NOT NULL
        )
    );

    -- Capture complete database state before replay.

    SELECT to_jsonb(s)
    INTO v_state_before
    FROM public.resource_state s
    WHERE resource_id = 'orders_feed';

    SELECT jsonb_agg(
        to_jsonb(r) ORDER BY reservation_id
    )
    INTO v_reservations_before
    FROM public.notification_reservations r;

    SELECT jsonb_agg(
        to_jsonb(e) ORDER BY event_id
    )
    INTO v_events_before
    FROM public.monitoring_events e;

    -- RTY-09: Replay confirmation.

    v_replay := public.confirm_notification(
        v_replacement_id,
        v_replacement_token
    );

    SELECT to_jsonb(s)
    INTO v_state_after
    FROM public.resource_state s
    WHERE resource_id = 'orders_feed';

    SELECT jsonb_agg(
        to_jsonb(r) ORDER BY reservation_id
    )
    INTO v_reservations_after
    FROM public.notification_reservations r;

    SELECT jsonb_agg(
        to_jsonb(e) ORDER BY event_id
    )
    INTO v_events_after
    FROM public.monitoring_events e;

    PERFORM pg_temp.assert_retry(
        'RTY-09 Confirmation replay is idempotent',
        v_replay->>'outcome' = 'ALREADY_CONFIRMED'
        AND v_replay->>'confirmed_at' =
            v_confirm->>'confirmed_at'
        AND v_state_before = v_state_after
        AND v_reservations_before =
            v_reservations_after
        AND v_events_before = v_events_after
    );

    -- RTY-10: Replay identical observation.

    v_replay := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base + interval '15 minutes'
    );

    SELECT to_jsonb(s)
    INTO v_state_after
    FROM public.resource_state s
    WHERE resource_id = 'orders_feed';

    SELECT jsonb_agg(
        to_jsonb(r) ORDER BY reservation_id
    )
    INTO v_reservations_after
    FROM public.notification_reservations r;

    SELECT jsonb_agg(
        to_jsonb(e) ORDER BY event_id
    )
    INTO v_events_after
    FROM public.monitoring_events e;

    PERFORM pg_temp.assert_retry(
        'RTY-10 Duplicate observation is idempotent',
        v_replay->>'outcome' = 'DUPLICATE_OBSERVATION'
        AND v_state_before = v_state_after
        AND v_reservations_before =
            v_reservations_after
        AND v_events_before = v_events_after
    );

    -- RTY-11: No outstanding reservations.

    PERFORM pg_temp.assert_retry(
        'RTY-11 No active reservations remain',
        NOT EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_status IN (
                'RESERVED', 'CLAIMED'
            )
        )
    );

    -- RTY-12: Verify final database consistency.

    PERFORM pg_temp.assert_retry(
        'RTY-12 Final incident history consistent',

        EXISTS (
            SELECT 1
            FROM public.resource_state
            WHERE resource_id = 'orders_feed'
              AND status = 'ERROR'
              AND consecutive_failures = 2
              AND incident_number = 1
              AND first_failure_at = v_base
              AND last_checked_at =
                  v_base + interval '15 minutes'
              AND last_alert_confirmed_at =
                  (v_confirm->>'confirmed_at')::timestamptz
        )

        AND (
            SELECT count(*)
            FROM public.monitoring_events
        ) = 2

        AND (
            SELECT count(*)
            FROM public.notification_reservations
        ) = 2

        AND (
            SELECT count(*)
            FROM public.notification_reservations
            WHERE reservation_status = 'EXPIRED'
        ) = 1

        AND (
            SELECT count(*)
            FROM public.notification_reservations
            WHERE reservation_status = 'CONFIRMED'
        ) = 1

        AND (
            SELECT count(*)
            FROM public.resource_state
            WHERE resource_id IN (
                'inventory_feed', 'supplier_api'
            )
              AND status = 'UNKNOWN'
              AND incident_number = 0
        ) = 2
    );

END;

$tests$;

-- Display synthetic results without claim tokens.

SELECT
    resource_id,
    status,
    consecutive_failures,
    incident_number
FROM public.resource_state
ORDER BY resource_id;

SELECT
    notification_type,
    reservation_status,
    count(*) AS reservations
FROM public.notification_reservations
GROUP BY notification_type, reservation_status
ORDER BY reservation_status;

ROLLBACK;

SELECT 'RETRY_IDEMPOTENCY_VALIDATION_COMPLETE' AS result;