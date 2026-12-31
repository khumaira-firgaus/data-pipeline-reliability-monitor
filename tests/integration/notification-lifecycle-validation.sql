-- =====================================================
-- Reliability Monitor: Complete Notification Lifecycle
-- Synthetic integration tests.
-- All fixture changes are rolled back.
-- =====================================================

BEGIN;

CREATE FUNCTION pg_temp.assert_lifecycle(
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

    v_error_id uuid;
    v_reminder_id uuid;
    v_recovery_id uuid;

    v_error_confirmed_at timestamptz;
    v_reminder_confirmed_at timestamptz;
    v_simulated_confirmed_at timestamptz;

    v_base timestamptz :=
        clock_timestamp() - interval '1 day';

BEGIN

    -- Establish healthy baseline.

    v_check := public.process_observation(
        'orders_feed',
        'HEALTHY',
        NULL,
        v_base
    );

    IF v_check->>'outcome' IS DISTINCT FROM 'ACCEPTED'
    THEN
        RAISE EXCEPTION 'Baseline fixture failed';
    END IF;

    -- =============================================
    -- LFC-01: Complete initial ERROR lifecycle.
    -- =============================================

    v_check := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base + interval '15 minutes'
    );

    v_error_id :=
        (v_check->>'reservation_id')::uuid;

    v_claim := public.claim_notification(
        v_error_id
    );

    v_confirm := public.confirm_notification(
        v_error_id,
        (v_claim->>'claim_token')::uuid
    );

    v_error_confirmed_at :=
        (v_confirm->>'confirmed_at')::timestamptz;

    PERFORM pg_temp.assert_lifecycle(
        'LFC-01 Initial ERROR lifecycle completed',
        v_check->>'outcome' = 'ACCEPTED'
        AND v_check->>'notification_type' = 'ERROR'
        AND v_claim->>'outcome' = 'CLAIMED'
        AND v_confirm->>'outcome' = 'CONFIRMED'
        AND EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_id = v_error_id
              AND reservation_status = 'CONFIRMED'
              AND notification_type = 'ERROR'
        )
        AND EXISTS (
            SELECT 1
            FROM public.resource_state
            WHERE resource_id = 'orders_feed'
              AND status = 'ERROR'
              AND consecutive_failures = 1
              AND last_alert_confirmed_at =
                  v_error_confirmed_at
        )
    );

    -- =============================================
    -- LFC-06: Suppress premature reminders.
    -- =============================================

    v_check := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base + interval '30 minutes'
    );

    PERFORM pg_temp.assert_lifecycle(
        'LFC-06 Reminder suppressed within interval',
        v_check->>'outcome' = 'ACCEPTED'
        AND NOT (
            v_check->>'notification_required'
        )::boolean
        AND v_check->>'reservation_id' IS NULL
        AND (
            SELECT count(*)
            FROM public.notification_reservations
            WHERE resource_id = 'orders_feed'
        ) = 1
    );

    -- Continue receiving failed observations.

    v_check := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base + interval '45 minutes'
    );

    v_check := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base + interval '60 minutes'
    );

    -- Simulate elapsed reminder interval.
    -- Move all reservation timestamps together
    -- to preserve their chronological relationships.

    UPDATE public.notification_reservations
    SET
        created_at =
            created_at - interval '61 minutes',
        claimed_at =
            claimed_at - interval '61 minutes',
        confirmed_at =
            confirmed_at - interval '61 minutes',
        expires_at =
            expires_at - interval '61 minutes'
    WHERE reservation_id = v_error_id
    RETURNING confirmed_at
    INTO v_simulated_confirmed_at;

    UPDATE public.resource_state
    SET last_alert_confirmed_at =
        v_simulated_confirmed_at
    WHERE resource_id = 'orders_feed';

    -- =============================================
    -- LFC-07: Reminder becomes eligible.
    -- =============================================

    v_check := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        v_base + interval '75 minutes'
    );

    v_reminder_id :=
        (v_check->>'reservation_id')::uuid;

    PERFORM pg_temp.assert_lifecycle(
        'LFC-07 Reminder reserved after interval',
        v_check->>'outcome' = 'ACCEPTED'
        AND v_check->>'notification_type' = 'REMINDER'
        AND (v_check->>'notification_required')::boolean
        AND (v_check->>'consecutive_failures')::int = 5
        AND v_reminder_id IS NOT NULL
        AND v_reminder_id <> v_error_id
    );

    -- =============================================
    -- LFC-02: Complete REMINDER lifecycle.
    -- =============================================

    v_claim := public.claim_notification(
        v_reminder_id
    );

    v_confirm := public.confirm_notification(
        v_reminder_id,
        (v_claim->>'claim_token')::uuid
    );

    v_reminder_confirmed_at :=
        (v_confirm->>'confirmed_at')::timestamptz;

    PERFORM pg_temp.assert_lifecycle(
        'LFC-02 REMINDER lifecycle completed',
        v_claim->>'outcome' = 'CLAIMED'
        AND v_confirm->>'outcome' = 'CONFIRMED'
        AND v_reminder_confirmed_at >
            v_simulated_confirmed_at
        AND EXISTS (
            SELECT 1
            FROM public.resource_state
            WHERE resource_id = 'orders_feed'
              AND last_alert_confirmed_at =
                  v_reminder_confirmed_at
        )
    );

    -- =============================================
    -- LFC-08: Recovery becomes eligible.
    -- =============================================

    v_check := public.process_observation(
        'orders_feed',
        'HEALTHY',
        NULL,
        v_base + interval '90 minutes'
    );

    v_recovery_id :=
        (v_check->>'reservation_id')::uuid;

    PERFORM pg_temp.assert_lifecycle(
        'LFC-08 Recovery notification reserved',
        v_check->>'outcome' = 'ACCEPTED'
        AND v_check->>'status' = 'HEALTHY'
        AND (v_check->>'consecutive_failures')::int = 0
        AND v_check->>'notification_type' = 'RECOVERY'
        AND v_recovery_id IS NOT NULL
    );

    -- =============================================
    -- LFC-03: Complete RECOVERY lifecycle.
    -- =============================================

    v_claim := public.claim_notification(
        v_recovery_id
    );

    v_confirm := public.confirm_notification(
        v_recovery_id,
        (v_claim->>'claim_token')::uuid
    );

    PERFORM pg_temp.assert_lifecycle(
        'LFC-03 RECOVERY lifecycle completed',
        v_claim->>'outcome' = 'CLAIMED'
        AND v_confirm->>'outcome' = 'CONFIRMED'
        AND EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_id = v_recovery_id
              AND notification_type = 'RECOVERY'
              AND reservation_status = 'CONFIRMED'
        )
        AND EXISTS (
            SELECT 1
            FROM public.resource_state
            WHERE resource_id = 'orders_feed'
              AND status = 'HEALTHY'
              AND last_alert_confirmed_at =
                  v_reminder_confirmed_at
        )
    );

    -- =============================================
    -- LFC-04: Prevent repeated recovery alerts.
    -- =============================================

    v_check := public.process_observation(
        'orders_feed',
        'HEALTHY',
        NULL,
        v_base + interval '105 minutes'
    );

    PERFORM pg_temp.assert_lifecycle(
        'LFC-04 Repeated recovery suppressed',
        v_check->>'outcome' = 'ACCEPTED'
        AND NOT (
            v_check->>'notification_required'
        )::boolean
        AND v_check->>'reservation_id' IS NULL
        AND (
            SELECT count(*)
            FROM public.notification_reservations
            WHERE resource_id = 'orders_feed'
              AND notification_type = 'RECOVERY'
        ) = 1
    );

    -- =============================================
    -- LFC-05: Verify final database consistency.
    -- =============================================

    PERFORM pg_temp.assert_lifecycle(
        'LFC-05 Final database consistency verified',

        EXISTS (
            SELECT 1
            FROM public.resource_state
            WHERE resource_id = 'orders_feed'
              AND status = 'HEALTHY'
              AND consecutive_failures = 0
              AND incident_number = 1
              AND first_failure_at IS NULL
              AND last_checked_at =
                  v_base + interval '105 minutes'
              AND last_recovered_at =
                  v_base + interval '90 minutes'
        )

        AND (
            SELECT count(*)
            FROM public.monitoring_events
            WHERE resource_id = 'orders_feed'
        ) = 8

        AND (
            SELECT count(*)
            FROM public.monitoring_events
            WHERE resource_id = 'orders_feed'
              AND status = 'ERROR'
        ) = 5

        AND (
            SELECT count(*)
            FROM public.monitoring_events
            WHERE resource_id = 'orders_feed'
              AND status = 'HEALTHY'
        ) = 3

        AND (
            SELECT count(*)
            FROM public.notification_reservations
            WHERE resource_id = 'orders_feed'
        ) = 3

        AND (
            SELECT count(*)
            FROM public.notification_reservations
            WHERE resource_id = 'orders_feed'
              AND reservation_status = 'CONFIRMED'
        ) = 3

        AND NOT EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE resource_id = 'orders_feed'
              AND reservation_status IN (
                  'RESERVED', 'CLAIMED'
              )
        )

        AND (
            SELECT count(*)
            FROM public.resource_state
            WHERE resource_id IN (
                'inventory_feed', 'supplier_api'
            )
              AND status = 'UNKNOWN'
              AND incident_number = 0
              AND consecutive_failures = 0
        ) = 2
    );

END;

$tests$;

-- Display synthetic results before rollback.

SELECT
    resource_id,
    status,
    consecutive_failures,
    incident_number
FROM public.resource_state
ORDER BY resource_id;

SELECT
    status,
    count(*) AS observations
FROM public.monitoring_events
GROUP BY status
ORDER BY status;

SELECT
    notification_type,
    reservation_status,
    count(*) AS notifications
FROM public.notification_reservations
GROUP BY notification_type, reservation_status
ORDER BY notification_type;

ROLLBACK;

SELECT 'LIFECYCLE_VALIDATION_COMPLETE' AS result;