-- Migration unit 1: schema_changes
-- Transaction mode: transactional
-- Boundary reason: default

SET check_function_bodies = false;

CREATE FUNCTION public.claim_notification (
  p_reservation_id uuid
)
  RETURNS jsonb
  LANGUAGE plpgsql
  SET search_path TO ''
  AS $function$

DECLARE
    v_resource_id text;

    v_state public.resource_state%ROWTYPE;

    v_reservation
        public.notification_reservations%ROWTYPE;

    v_now timestamptz;

    v_claim_token uuid;

BEGIN

    -- 1. Validate reservation identifier.

    IF p_reservation_id IS NULL THEN
        RETURN jsonb_build_object(
            'outcome', 'INVALID_RESERVATION'
        );
    END IF;

    -- 2. Identify the associated resource.

    SELECT resource_id
    INTO v_resource_id
    FROM public.notification_reservations
    WHERE reservation_id = p_reservation_id;

    IF NOT FOUND THEN
        RETURN jsonb_build_object(
            'outcome', 'NOT_FOUND'
        );
    END IF;

    -- 3. Lock the resource first.
    -- All reliability functions use the same lock order.

    SELECT *
    INTO v_state
    FROM public.resource_state
    WHERE resource_id = v_resource_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN jsonb_build_object(
            'outcome', 'NOT_ELIGIBLE'
        );
    END IF;

    -- 4. Lock and reread the reservation.

    SELECT *
    INTO v_reservation
    FROM public.notification_reservations
    WHERE reservation_id = p_reservation_id
      AND resource_id = v_resource_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN jsonb_build_object(
            'outcome', 'NOT_FOUND'
        );
    END IF;

    -- Read current time after obtaining locks.

    v_now := clock_timestamp();

    -- 5. Handle terminal reservation states.

    IF v_reservation.reservation_status = 'CONFIRMED'
    THEN
        RETURN jsonb_build_object(
            'outcome', 'ALREADY_CONFIRMED',
            'reservation_id', p_reservation_id
        );
    END IF;

    IF v_reservation.reservation_status = 'INVALIDATED'
    THEN
        RETURN jsonb_build_object(
            'outcome', 'NOT_ELIGIBLE',
            'reservation_id', p_reservation_id
        );
    END IF;

    IF v_reservation.reservation_status = 'EXPIRED'
    THEN
        RETURN jsonb_build_object(
            'outcome', 'EXPIRED',
            'reservation_id', p_reservation_id
        );
    END IF;

    -- 6. Reject expired active reservations.

    IF v_reservation.expires_at <= v_now THEN

        UPDATE public.notification_reservations
        SET reservation_status = 'EXPIRED'
        WHERE reservation_id = p_reservation_id
          AND reservation_status IN (
              'RESERVED', 'CLAIMED'
          );

        RETURN jsonb_build_object(
            'outcome', 'EXPIRED',
            'reservation_id', p_reservation_id
        );

    END IF;

    -- 7. Validate incident and resource relevance.

    IF v_reservation.incident_number
           <> v_state.incident_number

       OR (
           v_reservation.notification_type IN (
               'ERROR', 'REMINDER'
           )
           AND v_state.status <> 'ERROR'
       )

       OR (
           v_reservation.notification_type = 'RECOVERY'
           AND v_state.status <> 'HEALTHY'
       )
    THEN

        UPDATE public.notification_reservations
        SET reservation_status = 'INVALIDATED'
        WHERE reservation_id = p_reservation_id
          AND reservation_status IN (
              'RESERVED', 'CLAIMED'
          );

        RETURN jsonb_build_object(
            'outcome', 'NOT_ELIGIBLE',
            'reservation_id', p_reservation_id
        );

    END IF;

    -- 8. Prevent repeated successful claims.

    IF v_reservation.reservation_status = 'CLAIMED'
    THEN
        RETURN jsonb_build_object(
            'outcome', 'ALREADY_CLAIMED',
            'reservation_id', p_reservation_id
        );
    END IF;

    IF v_reservation.reservation_status <> 'RESERVED'
    THEN
        RETURN jsonb_build_object(
            'outcome', 'NOT_ELIGIBLE',
            'reservation_id', p_reservation_id
        );
    END IF;

    -- 9. Generate a unique claim token.

    v_claim_token := gen_random_uuid();

    -- 10. Atomically claim the reservation.

    UPDATE public.notification_reservations
    SET
        reservation_status = 'CLAIMED',
        claim_token = v_claim_token,
        claimed_at = v_now
    WHERE reservation_id = p_reservation_id
      AND reservation_status = 'RESERVED'
      AND expires_at > v_now;

    IF NOT FOUND THEN
        RETURN jsonb_build_object(
            'outcome', 'NOT_ELIGIBLE',
            'reservation_id', p_reservation_id
        );
    END IF;

    -- 11. Return token only to the successful claimant.

    RETURN jsonb_build_object(
        'outcome', 'CLAIMED',
        'reservation_id', p_reservation_id,
        'resource_id', v_resource_id,
        'incident_number',
            v_reservation.incident_number,
        'notification_type',
            v_reservation.notification_type,
        'claim_token', v_claim_token,
        'claimed_at', v_now,
        'expires_at', v_reservation.expires_at
    );

END;

$function$;

REVOKE ALL ON FUNCTION public.claim_notification(uuid) FROM PUBLIC;

GRANT ALL ON FUNCTION public.claim_notification(uuid) TO service_role;

CREATE FUNCTION public.confirm_notification (
  p_reservation_id uuid,
  p_claim_token    uuid
)
  RETURNS jsonb
  LANGUAGE plpgsql
  SET search_path TO ''
  AS $function$

DECLARE
    v_resource_id text;

    v_state public.resource_state%ROWTYPE;

    v_reservation
        public.notification_reservations%ROWTYPE;

    v_now timestamptz;

BEGIN

    -- 1. Validate input.

    IF p_reservation_id IS NULL THEN
        RETURN jsonb_build_object(
            'outcome', 'INVALID_RESERVATION'
        );
    END IF;

    IF p_claim_token IS NULL THEN
        RETURN jsonb_build_object(
            'outcome', 'INVALID_TOKEN'
        );
    END IF;

    -- 2. Identify associated resource.

    SELECT resource_id
    INTO v_resource_id
    FROM public.notification_reservations
    WHERE reservation_id = p_reservation_id;

    IF NOT FOUND THEN
        RETURN jsonb_build_object(
            'outcome', 'NOT_FOUND'
        );
    END IF;

    -- 3. Lock resource first.

    SELECT *
    INTO v_state
    FROM public.resource_state
    WHERE resource_id = v_resource_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN jsonb_build_object(
            'outcome', 'NOT_ELIGIBLE'
        );
    END IF;

    -- 4. Lock and reread reservation.

    SELECT *
    INTO v_reservation
    FROM public.notification_reservations
    WHERE reservation_id = p_reservation_id
      AND resource_id = v_resource_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN jsonb_build_object(
            'outcome', 'NOT_FOUND'
        );
    END IF;

    v_now := clock_timestamp();

    -- 5. Reject reservations that were never claimed.

    IF v_reservation.reservation_status = 'RESERVED'
    THEN
        RETURN jsonb_build_object(
            'outcome', 'NOT_CLAIMED',
            'reservation_id', p_reservation_id
        );
    END IF;

    -- 6. Validate claim token before confirmation.

    IF v_reservation.claim_token
       IS DISTINCT FROM p_claim_token
    THEN
        RETURN jsonb_build_object(
            'outcome', 'INVALID_TOKEN',
            'reservation_id', p_reservation_id
        );
    END IF;

    -- 7. Handle repeated successful confirmation.
    -- Do not modify the original confirmation timestamp.

    IF v_reservation.reservation_status = 'CONFIRMED'
    THEN
        RETURN jsonb_build_object(
            'outcome', 'ALREADY_CONFIRMED',
            'reservation_id', p_reservation_id,
            'confirmed_at', v_reservation.confirmed_at
        );
    END IF;

    -- 8. Reject invalidated or expired reservations.

    IF v_reservation.reservation_status = 'INVALIDATED'
    THEN
        RETURN jsonb_build_object(
            'outcome', 'NOT_ELIGIBLE',
            'reservation_id', p_reservation_id
        );
    END IF;

    IF v_reservation.reservation_status = 'EXPIRED'
    THEN
        RETURN jsonb_build_object(
            'outcome', 'EXPIRED',
            'reservation_id', p_reservation_id
        );
    END IF;

    IF v_reservation.expires_at <= v_now THEN

        UPDATE public.notification_reservations
        SET reservation_status = 'EXPIRED'
        WHERE reservation_id = p_reservation_id
          AND reservation_status = 'CLAIMED';

        RETURN jsonb_build_object(
            'outcome', 'EXPIRED',
            'reservation_id', p_reservation_id
        );

    END IF;

    -- 9. Verify incident relevance.

    IF v_reservation.incident_number
           <> v_state.incident_number

       OR (
           v_reservation.notification_type IN (
               'ERROR', 'REMINDER'
           )
           AND v_state.status <> 'ERROR'
       )

       OR (
           v_reservation.notification_type = 'RECOVERY'
           AND v_state.status <> 'HEALTHY'
       )
    THEN

        UPDATE public.notification_reservations
        SET reservation_status = 'INVALIDATED'
        WHERE reservation_id = p_reservation_id
          AND reservation_status = 'CLAIMED';

        RETURN jsonb_build_object(
            'outcome', 'NOT_ELIGIBLE',
            'reservation_id', p_reservation_id
        );

    END IF;

    -- 10. Require an active claimed reservation.

    IF v_reservation.reservation_status <> 'CLAIMED'
    THEN
        RETURN jsonb_build_object(
            'outcome', 'NOT_ELIGIBLE',
            'reservation_id', p_reservation_id
        );
    END IF;

    -- 11. Atomically confirm the reservation.

    UPDATE public.notification_reservations
    SET
        reservation_status = 'CONFIRMED',
        confirmed_at = v_now
    WHERE reservation_id = p_reservation_id
      AND reservation_status = 'CLAIMED'
      AND claim_token = p_claim_token
      AND expires_at > v_now;

    IF NOT FOUND THEN
        RETURN jsonb_build_object(
            'outcome', 'NOT_ELIGIBLE',
            'reservation_id', p_reservation_id
        );
    END IF;

    -- 12. Update failure alert confirmation time.

    IF v_reservation.notification_type IN (
        'ERROR', 'REMINDER'
    )
    THEN

        UPDATE public.resource_state
        SET
            last_alert_confirmed_at = v_now,
            updated_at = v_now
        WHERE resource_id = v_resource_id;

    END IF;

    -- 13. Return successful confirmation.

    RETURN jsonb_build_object(
        'outcome', 'CONFIRMED',
        'reservation_id', p_reservation_id,
        'resource_id', v_resource_id,
        'incident_number',
            v_reservation.incident_number,
        'notification_type',
            v_reservation.notification_type,
        'confirmed_at', v_now
    );

END;

$function$;

REVOKE ALL ON FUNCTION public.confirm_notification(uuid, uuid) FROM PUBLIC;

GRANT ALL ON FUNCTION public.confirm_notification(uuid, uuid) TO service_role;

CREATE FUNCTION public.process_observation (
  p_resource_id text,
  p_status      text,
  p_error_code  text,
  p_checked_at  timestamp with time zone
)
  RETURNS jsonb
  LANGUAGE plpgsql
  SET search_path TO ''
  AS $function$

DECLARE
    v_state public.resource_state%ROWTYPE;

    v_now timestamptz;

    v_notification_type text;

    v_reservation_id uuid;

    v_reservation_status text;

    v_outcome text := 'ACCEPTED';

BEGIN

    -- 1. Validate resource identifier.

    IF p_resource_id IS NULL
       OR p_resource_id NOT IN (
           'orders_feed',
           'inventory_feed',
           'supplier_api'
       )
    THEN
        RETURN jsonb_build_object(
            'outcome', 'INVALID_RESOURCE'
        );
    END IF;

    -- 2. Validate observation status.

    IF p_status IS NULL
       OR p_status NOT IN ('HEALTHY', 'ERROR')
    THEN
        RETURN jsonb_build_object(
            'outcome', 'INVALID_STATUS'
        );
    END IF;

    -- 3. Validate observation timestamp.

    IF p_checked_at IS NULL
       OR NOT isfinite(p_checked_at)
       OR p_checked_at >
          clock_timestamp() + interval '5 minutes'
    THEN
        RETURN jsonb_build_object(
            'outcome', 'INVALID_TIMESTAMP'
        );
    END IF;

    -- 4. Validate error code consistency.

    IF (
        p_status = 'ERROR'
        AND (
            p_error_code IS NULL
            OR length(btrim(p_error_code)) = 0
        )
    )
    OR (
        p_status = 'HEALTHY'
        AND p_error_code IS NOT NULL
    )
    THEN
        RETURN jsonb_build_object(
            'outcome', 'INVALID_ERROR_CODE'
        );
    END IF;

    -- 5. Lock the resource before changing its state.

    SELECT *
    INTO v_state
    FROM public.resource_state
    WHERE resource_id = p_resource_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN jsonb_build_object(
            'outcome', 'RESOURCE_NOT_INITIALIZED'
        );
    END IF;

    v_now := clock_timestamp();

    -- 6. Detect duplicate observations.

    IF EXISTS (
        SELECT 1
        FROM public.monitoring_events
        WHERE resource_id = p_resource_id
          AND checked_at = p_checked_at
    )
    THEN
        RETURN jsonb_build_object(
            'outcome', 'DUPLICATE_OBSERVATION',
            'resource_id', p_resource_id,
            'notification_required', false
        );
    END IF;

    -- 7. Reject observations older than current state.

    IF v_state.last_checked_at IS NOT NULL
       AND p_checked_at <= v_state.last_checked_at
    THEN
        RETURN jsonb_build_object(
            'outcome', 'STALE_OBSERVATION',
            'resource_id', p_resource_id,
            'notification_required', false
        );
    END IF;

    -- 8. Expire old notification reservations.

    UPDATE public.notification_reservations
    SET reservation_status = 'EXPIRED'
    WHERE resource_id = p_resource_id
      AND reservation_status IN ('RESERVED', 'CLAIMED')
      AND expires_at <= v_now;

    -- 9. Process failed observation.

    IF p_status = 'ERROR' THEN

        IF v_state.status <> 'ERROR' THEN

            -- Start a new incident.

            UPDATE public.notification_reservations
            SET reservation_status = 'INVALIDATED'
            WHERE resource_id = p_resource_id
              AND reservation_status IN (
                  'RESERVED', 'CLAIMED'
              );

            v_state.incident_number :=
                v_state.incident_number + 1;

            v_state.consecutive_failures := 1;

            v_state.first_failure_at := p_checked_at;

            v_state.last_alert_confirmed_at := NULL;

        ELSE

            -- Continue existing incident.

            v_state.consecutive_failures :=
                v_state.consecutive_failures + 1;

        END IF;

        v_state.status := 'ERROR';

        -- Determine alert eligibility.

        IF v_state.last_alert_confirmed_at IS NULL THEN

            v_notification_type := 'ERROR';

        ELSIF v_now >=
              v_state.last_alert_confirmed_at
              + interval '60 minutes'
        THEN

            v_notification_type := 'REMINDER';

        END IF;

    ELSE

        -- 10. Process healthy observation.

        IF v_state.status = 'ERROR' THEN

            -- Invalidate unfinished failure alerts.

            UPDATE public.notification_reservations
            SET reservation_status = 'INVALIDATED'
            WHERE resource_id = p_resource_id
              AND reservation_status IN (
                  'RESERVED', 'CLAIMED'
              );

            v_state.last_recovered_at := p_checked_at;

        END IF;

        v_state.status := 'HEALTHY';

        v_state.consecutive_failures := 0;

        v_state.first_failure_at := NULL;

        -- Recovery is eligible only if a failure alert
        -- was previously confirmed for this incident.
        -- An expired recovery may be retried.

        IF v_state.incident_number > 0
           AND EXISTS (
               SELECT 1
               FROM public.notification_reservations
               WHERE resource_id = p_resource_id
                 AND incident_number =
                     v_state.incident_number
                 AND notification_type IN (
                     'ERROR', 'REMINDER'
                 )
                 AND reservation_status = 'CONFIRMED'
           )
           AND NOT EXISTS (
               SELECT 1
               FROM public.notification_reservations
               WHERE resource_id = p_resource_id
                 AND incident_number =
                     v_state.incident_number
                 AND notification_type = 'RECOVERY'
                 AND reservation_status = 'CONFIRMED'
           )
        THEN
            v_notification_type := 'RECOVERY';
        END IF;

    END IF;

    -- 11. Persist current resource state.

    UPDATE public.resource_state
    SET
        status = v_state.status,
        consecutive_failures =
            v_state.consecutive_failures,
        last_checked_at = p_checked_at,
        first_failure_at =
            v_state.first_failure_at,
        last_recovered_at =
            v_state.last_recovered_at,
        last_alert_confirmed_at =
            v_state.last_alert_confirmed_at,
        incident_number =
            v_state.incident_number,
        updated_at = v_now
    WHERE resource_id = p_resource_id;

    -- 12. Append accepted observation to event history.

    INSERT INTO public.monitoring_events (
        resource_id,
        status,
        error_code,
        checked_at,
        received_at
    )
    VALUES (
        p_resource_id,
        p_status,
        p_error_code,
        p_checked_at,
        v_now
    );

    -- 13. Find an existing active reservation.

    SELECT
        reservation_id,
        notification_type,
        reservation_status
    INTO
        v_reservation_id,
        v_notification_type,
        v_reservation_status
    FROM public.notification_reservations
    WHERE resource_id = p_resource_id
      AND reservation_status IN (
          'RESERVED', 'CLAIMED'
      );

    IF NOT FOUND THEN

        -- SELECT INTO clears variables when no row exists.
        -- Recalculate eligibility before creating a reservation.

        v_notification_type := NULL;

        IF v_state.status = 'ERROR' THEN

            IF v_state.last_alert_confirmed_at IS NULL THEN
                v_notification_type := 'ERROR';

            ELSIF v_now >=
                  v_state.last_alert_confirmed_at
                  + interval '60 minutes'
            THEN
                v_notification_type := 'REMINDER';
            END IF;

        ELSIF v_state.incident_number > 0
           AND EXISTS (
               SELECT 1
               FROM public.notification_reservations
               WHERE resource_id = p_resource_id
                 AND incident_number =
                     v_state.incident_number
                 AND notification_type IN (
                     'ERROR', 'REMINDER'
                 )
                 AND reservation_status = 'CONFIRMED'
           )
           AND NOT EXISTS (
               SELECT 1
               FROM public.notification_reservations
               WHERE resource_id = p_resource_id
                 AND incident_number =
                     v_state.incident_number
                 AND notification_type = 'RECOVERY'
                 AND reservation_status = 'CONFIRMED'
           )
        THEN
            v_notification_type := 'RECOVERY';
        END IF;

        -- 14. Create a reservation when eligible.

        IF v_notification_type IS NOT NULL THEN

            INSERT INTO public.notification_reservations (
                resource_id,
                incident_number,
                notification_type,
                reservation_status,
                created_at,
                expires_at
            )
            VALUES (
                p_resource_id,
                v_state.incident_number,
                v_notification_type,
                'RESERVED',
                v_now,
                v_now + interval '5 minutes'
            )
            RETURNING reservation_id
            INTO v_reservation_id;

            v_reservation_status := 'RESERVED';

        END IF;

    END IF;

    -- 15. Return structured result.

    RETURN jsonb_build_object(
        'outcome', v_outcome,
        'resource_id', p_resource_id,
        'status', v_state.status,
        'consecutive_failures',
            v_state.consecutive_failures,
        'incident_number',
            v_state.incident_number,
        'notification_required',
            COALESCE(
                v_reservation_status = 'RESERVED',
                false
            ),
        'notification_type', v_notification_type,
        'reservation_id', v_reservation_id,
        'reservation_status', v_reservation_status,
        'processed_at', v_now
    );

END;

$function$;

REVOKE ALL ON FUNCTION public.process_observation(text, text, text, timestamp WITH time zone) FROM PUBLIC;

GRANT ALL ON FUNCTION public.process_observation(text, text, text, timestamp WITH time zone) TO service_role;


-- EXPLICIT FUNCTION SECURITY HARDENING
-- Restrict execution to the trusted backend role.

BEGIN;

REVOKE ALL PRIVILEGES ON FUNCTION
    public.process_observation(
        text, text, text, timestamptz
    )
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
    public.process_observation(
        text, text, text, timestamptz
    )
TO service_role;


REVOKE ALL PRIVILEGES ON FUNCTION
    public.claim_notification(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
    public.claim_notification(uuid)
TO service_role;


REVOKE ALL PRIVILEGES ON FUNCTION
    public.confirm_notification(uuid, uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
    public.confirm_notification(uuid, uuid)
TO service_role;


ALTER FUNCTION public.process_observation(
    text, text, text, timestamptz
)
SECURITY INVOKER;

ALTER FUNCTION public.claim_notification(uuid)
SECURITY INVOKER;

ALTER FUNCTION public.confirm_notification(uuid, uuid)
SECURITY INVOKER;


ALTER FUNCTION public.process_observation(
    text, text, text, timestamptz
)
SET search_path = '';

ALTER FUNCTION public.claim_notification(uuid)
SET search_path = '';

ALTER FUNCTION public.confirm_notification(uuid, uuid)
SET search_path = '';

COMMIT;
