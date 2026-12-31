BEGIN;

SET LOCAL ROLE service_role;

DO $test$

DECLARE
    v_check jsonb;
    v_first jsonb;
    v_second jsonb;
    v_result jsonb;
    v_reservation_id uuid;
    v_token uuid;

BEGIN

    -- Create an ERROR notification reservation.

    v_check := public.process_observation(
        'orders_feed',
        'ERROR',
        'HTTP_503',
        clock_timestamp() - interval '1 day'
    );

    v_reservation_id :=
        (v_check->>'reservation_id')::uuid;

    IF v_reservation_id IS NULL THEN
        RAISE EXCEPTION 'Reservation creation failed';
    END IF;

    -- CLM-01: First claim succeeds.

    v_first := public.claim_notification(
        v_reservation_id
    );

    v_token := (v_first->>'claim_token')::uuid;

    IF v_first->>'outcome'
        IS DISTINCT FROM 'CLAIMED'
        OR v_token IS NULL
    THEN
        RAISE EXCEPTION '[FAIL] CLM-01';
    END IF;

    RAISE NOTICE '[PASS] CLM-01 First claim succeeds';

    -- CLM-02: Repeated claim rejected.

    v_second := public.claim_notification(
        v_reservation_id
    );

    IF v_second->>'outcome'
        IS DISTINCT FROM 'ALREADY_CLAIMED'
    THEN
        RAISE EXCEPTION '[FAIL] CLM-02';
    END IF;

    RAISE NOTICE '[PASS] CLM-02 Duplicate claim rejected';

    -- CLM-03: Existing token is not exposed or changed.

    IF v_second ? 'claim_token'
       OR NOT EXISTS (
           SELECT 1
           FROM public.notification_reservations
           WHERE reservation_id = v_reservation_id
             AND claim_token = v_token
             AND reservation_status = 'CLAIMED'
       )
    THEN
        RAISE EXCEPTION '[FAIL] CLM-03';
    END IF;

    RAISE NOTICE '[PASS] CLM-03 Claim token protected';

    -- CLM-04: Missing identifier rejected.

    v_result := public.claim_notification(NULL);

    IF v_result->>'outcome'
        IS DISTINCT FROM 'INVALID_RESERVATION'
    THEN
        RAISE EXCEPTION '[FAIL] CLM-04';
    END IF;

    RAISE NOTICE '[PASS] CLM-04 Missing identifier rejected';

    -- CLM-05: Unknown reservation rejected.

    v_result := public.claim_notification(
        '00000000-0000-0000-0000-000000000000'
    );

    IF v_result->>'outcome'
        IS DISTINCT FROM 'NOT_FOUND'
    THEN
        RAISE EXCEPTION '[FAIL] CLM-05';
    END IF;

    RAISE NOTICE '[PASS] CLM-05 Unknown reservation rejected';

    -- CLM-06: Simulate expiration of claimed reservation.

    UPDATE public.notification_reservations
    SET
        created_at =
            clock_timestamp() - interval '10 minutes',
        claimed_at =
            clock_timestamp() - interval '9 minutes',
        expires_at =
            clock_timestamp() - interval '5 minutes'
    WHERE reservation_id = v_reservation_id;

    v_result := public.claim_notification(
        v_reservation_id
    );

    IF v_result->>'outcome'
        IS DISTINCT FROM 'EXPIRED'
        OR NOT EXISTS (
            SELECT 1
            FROM public.notification_reservations
            WHERE reservation_id = v_reservation_id
              AND reservation_status = 'EXPIRED'
        )
    THEN
        RAISE EXCEPTION '[FAIL] CLM-06';
    END IF;

    RAISE NOTICE '[PASS] CLM-06 Expired claim rejected';

END;

$test$;

ROLLBACK;

SELECT 'CLAIM_SMOKE_TEST_COMPLETE' AS result;