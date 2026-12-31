-- =====================================================
-- Reliability Monitor: Function Security Validation
-- Synthetic portfolio project.
-- =====================================================

BEGIN;

CREATE FUNCTION pg_temp.assert_security(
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

-- Verify function metadata and execution privileges.

DO $audit$

DECLARE
    v_signature text;
    v_oid oid;
    v_counter integer := 0;
    v_prefix text;

BEGIN

    FOREACH v_signature IN ARRAY ARRAY[
        'public.process_observation(text,text,text,timestamptz)',
        'public.claim_notification(uuid)',
        'public.confirm_notification(uuid,uuid)'
    ]
    LOOP

        v_oid := to_regprocedure(v_signature);

        IF v_oid IS NULL THEN
            RAISE EXCEPTION
                'Required function missing: %',
                v_signature;
        END IF;

        -- Anonymous execution denied.

        v_counter := v_counter + 1;
        v_prefix := 'FSEC-' || lpad(v_counter::text, 2, '0');

        PERFORM pg_temp.assert_security(
            v_prefix || ' Anonymous execution denied: '
                || v_signature,
            NOT has_function_privilege(
                'anon', v_oid, 'EXECUTE'
            )
        );

        -- Authenticated execution denied.

        v_counter := v_counter + 1;
        v_prefix := 'FSEC-' || lpad(v_counter::text, 2, '0');

        PERFORM pg_temp.assert_security(
            v_prefix || ' Authenticated execution denied: '
                || v_signature,
            NOT has_function_privilege(
                'authenticated', v_oid, 'EXECUTE'
            )
        );

        -- Trusted backend execution allowed.

        v_counter := v_counter + 1;
        v_prefix := 'FSEC-' || lpad(v_counter::text, 2, '0');

        PERFORM pg_temp.assert_security(
            v_prefix || ' Backend execution allowed: '
                || v_signature,
            has_function_privilege(
                'service_role', v_oid, 'EXECUTE'
            )
        );

        -- No elevated function execution privileges.

        v_counter := v_counter + 1;
        v_prefix := 'FSEC-' || lpad(v_counter::text, 2, '0');

        PERFORM pg_temp.assert_security(
            v_prefix || ' SECURITY INVOKER: '
                || v_signature,
            EXISTS (
                SELECT 1
                FROM pg_proc
                WHERE oid = v_oid
                  AND prosecdef = false
            )
        );

        -- Empty search path.

        v_counter := v_counter + 1;
        v_prefix := 'FSEC-' || lpad(v_counter::text, 2, '0');

        PERFORM pg_temp.assert_security(
            v_prefix || ' Empty search path: '
                || v_signature,
            EXISTS (
                SELECT 1
                FROM pg_proc
                CROSS JOIN LATERAL
                    unnest(proconfig) AS cfg(setting)
                WHERE oid = v_oid
                  AND setting IN (
                      'search_path=',
                      'search_path=""'
                  )
            )
        );

    END LOOP;

END;

$audit$;

-- Verify actual unauthorized execution attempts.

DO $execution$

DECLARE
    v_role text;
    v_statement text;
    v_denied boolean;
    v_counter integer := 15;

BEGIN

    FOREACH v_role IN ARRAY ARRAY[
        'anon',
        'authenticated'
    ]
    LOOP

        FOREACH v_statement IN ARRAY ARRAY[
            'SELECT public.process_observation(
                NULL::text,
                NULL::text,
                NULL::text,
                NULL::timestamptz
            )',
            'SELECT public.claim_notification(NULL::uuid)',
            'SELECT public.confirm_notification(
                NULL::uuid,
                NULL::uuid
            )'
        ]
        LOOP

            v_counter := v_counter + 1;
            v_denied := false;

            EXECUTE format(
                'SET LOCAL ROLE %I',
                v_role
            );

            BEGIN

                EXECUTE v_statement;

            EXCEPTION
                WHEN insufficient_privilege THEN
                    v_denied := true;
            END;

            RESET ROLE;

            PERFORM pg_temp.assert_security(
                'FSEC-' ||
                lpad(v_counter::text, 2, '0') ||
                ' Unauthorized call rejected: ' ||
                v_role || ' / ' ||
                v_statement,
                v_denied
            );

        END LOOP;

    END LOOP;

END;

$execution$;

ROLLBACK;

SELECT 'FUNCTION_SECURITY_VALIDATION_COMPLETE' AS result;