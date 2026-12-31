-- =====================================================
-- Reliability Monitor: CONFIRM operation
-- Independently developed synthetic portfolio example.
-- =====================================================

BEGIN;

CREATE FUNCTION public.confirm_notification(
    p_reservation_id uuid,
    p_claim_token uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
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

-- Explicit least-privilege execution permissions.

REVOKE ALL ON FUNCTION
    public.confirm_notification(uuid, uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
    public.confirm_notification(uuid, uuid)
TO service_role;

COMMIT;