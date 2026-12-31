-- =====================================================
-- Reliability Monitor: CLAIM operation
-- Independently developed synthetic portfolio example.
-- =====================================================

BEGIN;

CREATE FUNCTION public.claim_notification(
    p_reservation_id uuid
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

-- Explicit least-privilege execution permissions.

REVOKE ALL ON FUNCTION
    public.claim_notification(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
    public.claim_notification(uuid)
TO service_role;

COMMIT;