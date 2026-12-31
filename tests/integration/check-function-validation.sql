-- Automated CHECK function integration tests.
-- Synthetic resources only.
-- All fixture changes are rolled back.

BEGIN;

CREATE FUNCTION pg_temp.assert_check(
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

-- Ensure the expected clean fixture is available.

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
    v_result jsonb;
    v_original_reservation uuid;
    v_retry_reservation uuid;
    v_before jsonb;
    v_after jsonb;
    v_events bigint;

    v_base timestamptz :=
        clock_timestamp() - interval '1 day';

BEGIN

    -- CHK-01: Establish healthy baseline.

    v_result := public.process_observation(
        'orders_feed',
        'HEALTHY',
        NULL,
        v_base
    );

    PERFORM pg_temp.assert_check(
        'CHK-01 Healthy baseline established',
        v_result->>'outcome' = 'ACCEPTED'
        AND v_result->>'status' = 'HEALTHY'
        AND (v_result->>'consecutive_failures')::int = 0
        AND (v_result->>'incident_number')::bigint = 0
        AND NOT (v_result->>'notification_required')::boolean
    );

    -- CHK-02: First failure.

    v_result := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base + interval '15 minutes'
    );

    v_original_reservation :=
        (v_result->>'reservation_id')::uuid;

    PERFORM pg_temp.assert_check(
        'CHK-02 First failure creates incident',
        v_result->>'outcome' = 'ACCEPTED'
        AND v_result->>'status' = 'ERROR'
        AND (v_result->>'consecutive_failures')::int = 1
        AND (v_result->>'incident_number')::bigint = 1
        AND v_result->>'notification_type' = 'ERROR'
        AND v_original_reservation IS NOT NULL
    );

    -- CHK-03: Consecutive failure.

    v_result := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base + interval '30 minutes'
    );

    PERFORM pg_temp.assert_check(
        'CHK-03 Consecutive failure increments count',
        v_result->>'outcome' = 'ACCEPTED'
        AND (v_result->>'consecutive_failures')::int = 2
        AND (v_result->>'incident_number')::bigint = 1
    );

    SELECT to_jsonb(s)
    INTO v_before
    FROM public.resource_state s
    WHERE resource_id = 'orders_feed';

    SELECT count(*)
    INTO v_events
    FROM public.monitoring_events;

    -- CHK-04: Duplicate observation.

    v_result := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base + interval '30 minutes'
    );

    SELECT to_jsonb(s)
    INTO v_after
    FROM public.resource_state s
    WHERE resource_id = 'orders_feed';

    PERFORM pg_temp.assert_check(
        'CHK-04 Duplicate observation causes no mutation',
        v_result->>'outcome' = 'DUPLICATE_OBSERVATION'
        AND v_before = v_after
        AND v_events = (
            SELECT count(*) FROM public.monitoring_events
        )
    );

    -- CHK-05: Stale observation.

    v_result := public.process_observation(
        'orders_feed',
        'HEALTHY',
        NULL,
        v_base + interval '20 minutes'
    );

    SELECT to_jsonb(s)
    INTO v_after
    FROM public.resource_state s
    WHERE resource_id = 'orders_feed';

    PERFORM pg_temp.assert_check(
        'CHK-05 Stale observation causes no mutation',
        v_result->>'outcome' = 'STALE_OBSERVATION'
        AND v_before = v_after
        AND v_events = (
            SELECT count(*) FROM public.monitoring_events
        )
    );

    -- CHK-06: Invalid resource.

    v_result := public.process_observation(
        'invalid_resource',
        'HEALTHY',
        NULL,
        v_base
    );

    PERFORM pg_temp.assert_check(
        'CHK-06 Invalid resource rejected',
        v_result->>'outcome' = 'INVALID_RESOURCE'
    );

    -- CHK-07: Invalid status.

    v_result := public.process_observation(
        'orders_feed',
        'INVALID',
        NULL,
        v_base + interval '45 minutes'
    );

    PERFORM pg_temp.assert_check(
        'CHK-07 Invalid status rejected',
        v_result->>'outcome' = 'INVALID_STATUS'
    );

    -- CHK-08: Missing error code.

    v_result := public.process_observation(
        'orders_feed',
        'ERROR',
        NULL,
        v_base + interval '45 minutes'
    );

    PERFORM pg_temp.assert_check(
        'CHK-08 Missing error code rejected',
        v_result->>'outcome' = 'INVALID_ERROR_CODE'
    );

    -- CHK-09: Healthy observation with error code.

    v_result := public.process_observation(
        'orders_feed',
        'HEALTHY',
        'HTTP_503',
        v_base + interval '45 minutes'
    );

    PERFORM pg_temp.assert_check(
        'CHK-09 Healthy observation with error rejected',
        v_result->>'outcome' = 'INVALID_ERROR_CODE'
    );

    -- CHK-10: Reuse active reservation.

    v_result := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base + interval '45 minutes'
    );

    PERFORM pg_temp.assert_check(
        'CHK-10 Active reservation reused',
        (v_result->>'reservation_id')::uuid
            = v_original_reservation
        AND (
            SELECT count(*)
            FROM public.notification_reservations
            WHERE resource_id = 'orders_feed'
              AND reservation_status IN (
                  'RESERVED', 'CLAIMED'
              )
        ) = 1
    );

    -- CHK-11: Simulate reservation expiry.
    -- Shift both timestamps to preserve reservation duration.

    UPDATE public.notification_reservations
    SET
        created_at = clock_timestamp() - interval '10 minutes',
        expires_at = clock_timestamp() - interval '5 minutes'
    WHERE reservation_id = v_original_reservation;

    v_result := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base + interval '60 minutes'
    );

    v_retry_reservation :=
        (v_result->>'reservation_id')::uuid;

    PERFORM pg_temp.assert_check(
        'CHK-11 Expired reservation retried',
        v_retry_reservation IS NOT NULL
        AND v_retry_reservation <> v_original_reservation
        AND v_result->>'notification_type' = 'ERROR'
        AND EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_id = v_original_reservation
              AND reservation_status = 'EXPIRED'
        )
        AND (
            SELECT count(*)
            FROM public.notification_reservations
            WHERE resource_id = 'orders_feed'
              AND reservation_status IN (
                  'RESERVED', 'CLAIMED'
              )
        ) = 1
    );


    -- CHK-12 to CHK-14:
    -- Independent inventory_feed notification lifecycle.

    DECLARE
        v_initial jsonb;
        v_claim jsonb;
        v_confirm jsonb;
        v_observation jsonb;

        v_alert_id uuid;
        v_reminder_id uuid;
        v_recovery_id uuid;
        v_token uuid;

        v_old_confirmation timestamptz;

    BEGIN

        -- Establish a confirmed initial failure alert.

        v_initial := public.process_observation(
            'inventory_feed',
            'ERROR',
            'HTTP_503',
            v_base
        );

        v_alert_id :=
            (v_initial->>'reservation_id')::uuid;

        v_claim := public.claim_notification(
            v_alert_id
        );

        v_token :=
            (v_claim->>'claim_token')::uuid;

        v_confirm := public.confirm_notification(
            v_alert_id,
            v_token
        );

        IF v_confirm->>'outcome'
            IS DISTINCT FROM 'CONFIRMED'
        THEN
            RAISE EXCEPTION
                'Additional CHECK fixture setup failed';
        END IF;

        -- CHK-12: Reminder suppressed within 60 minutes.

        v_observation := public.process_observation(
            'inventory_feed',
            'ERROR',
            'HTTP_503',
            v_base + interval '15 minutes'
        );

        PERFORM pg_temp.assert_check(
            'CHK-12 Reminder suppressed within 60 minutes',

            v_observation->>'outcome' = 'ACCEPTED'

            AND NOT (
                v_observation->>'notification_required'
            )::boolean

            AND (
                v_observation->>'consecutive_failures'
            )::int = 2

            AND NOT EXISTS (
                SELECT 1
                FROM public.notification_reservations
                WHERE resource_id = 'inventory_feed'
                  AND notification_type = 'REMINDER'
            )
        );

        -- Simulate elapsed processing time.
        -- Shift reservation timestamps consistently.

        v_old_confirmation :=
            clock_timestamp() - interval '61 minutes';

        UPDATE public.notification_reservations
        SET
            created_at =
                v_old_confirmation - interval '2 minutes',

            claimed_at =
                v_old_confirmation - interval '1 minute',

            confirmed_at =
                v_old_confirmation,

            expires_at =
                v_old_confirmation + interval '3 minutes'

        WHERE reservation_id = v_alert_id;

        UPDATE public.resource_state
        SET last_alert_confirmed_at = v_old_confirmation
        WHERE resource_id = 'inventory_feed';

        -- CHK-13: Reminder becomes eligible.

        v_observation := public.process_observation(
            'inventory_feed',
            'ERROR',
            'HTTP_503',
            v_base + interval '30 minutes'
        );

        v_reminder_id :=
            (v_observation->>'reservation_id')::uuid;

        PERFORM pg_temp.assert_check(
            'CHK-13 Reminder eligible after 60 minutes',

            v_observation->>'outcome' = 'ACCEPTED'

            AND (
                v_observation->>'notification_required'
            )::boolean

            AND v_observation->>'notification_type'
                = 'REMINDER'

            AND v_reminder_id IS NOT NULL

            AND EXISTS (
                SELECT 1
                FROM public.notification_reservations
                WHERE reservation_id = v_reminder_id
                  AND reservation_status = 'RESERVED'
                  AND incident_number = 1
            )
        );

        -- CHK-14: Recovery after confirmed failure.

        v_observation := public.process_observation(
            'inventory_feed',
            'HEALTHY',
            NULL,
            v_base + interval '45 minutes'
        );

        v_recovery_id :=
            (v_observation->>'reservation_id')::uuid;

        PERFORM pg_temp.assert_check(
            'CHK-14 Recovery after confirmed failure alert',

            v_observation->>'outcome' = 'ACCEPTED'

            AND v_observation->>'status' = 'HEALTHY'

            AND (
                v_observation->>'consecutive_failures'
            )::int = 0

            AND (
                v_observation->>'notification_required'
            )::boolean

            AND v_observation->>'notification_type'
                = 'RECOVERY'

            AND v_recovery_id IS NOT NULL

            AND EXISTS (
                SELECT 1
                FROM public.notification_reservations
                WHERE reservation_id = v_recovery_id
                  AND reservation_status = 'RESERVED'
                  AND incident_number = 1
            )

            AND EXISTS (
                SELECT 1
                FROM public.notification_reservations
                WHERE reservation_id = v_reminder_id
                  AND reservation_status = 'INVALIDATED'
            )
        );

    END;


    -- CHK-15: Recovery without confirmed alert.

    v_result := public.process_observation(
        'orders_feed',
        'HEALTHY',
        NULL,
        v_base + interval '75 minutes'
    );

    PERFORM pg_temp.assert_check(
        'CHK-15 Unconfirmed incident recovery suppressed',
        v_result->>'status' = 'HEALTHY'
        AND (v_result->>'consecutive_failures')::int = 0
        AND NOT (v_result->>'notification_required')::boolean
        AND EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_id = v_retry_reservation
              AND reservation_status = 'INVALIDATED'
        )
        AND NOT EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE resource_id = 'orders_feed'
              AND notification_type = 'RECOVERY'
        )
    );

    -- CHK-16: Start another incident.

    v_result := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base + interval '90 minutes'
    );

    PERFORM pg_temp.assert_check(
        'CHK-16 New incident increments incident number',
        v_result->>'outcome' = 'ACCEPTED'
        AND (v_result->>'incident_number')::bigint = 2
        AND (v_result->>'consecutive_failures')::int = 1
        AND v_result->>'notification_type' = 'ERROR'
        AND (
            SELECT count(*)
            FROM public.monitoring_events
            WHERE resource_id = 'orders_feed'
        ) = 7
    );

END;

$tests$;

ROLLBACK;

SELECT 'CHECK_VALIDATION_COMPLETE' AS result;