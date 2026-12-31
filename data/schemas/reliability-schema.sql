-- Data Pipeline Reliability Monitor
-- Independently developed portfolio schema
-- Synthetic data only
-- Intended exclusively for local development

BEGIN;

-- =====================================================
-- 1. RESOURCE STATE
-- =====================================================

CREATE TABLE public.resource_state (
    resource_id text PRIMARY KEY,

    status text NOT NULL DEFAULT 'UNKNOWN',

    consecutive_failures integer NOT NULL DEFAULT 0,

    last_checked_at timestamptz,

    first_failure_at timestamptz,

    last_recovered_at timestamptz,

    last_alert_confirmed_at timestamptz,

    incident_number bigint NOT NULL DEFAULT 0,

    updated_at timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT resource_id_allowed
        CHECK (
            resource_id IN (
                'orders_feed',
                'inventory_feed',
                'supplier_api'
            )
        ),

    CONSTRAINT resource_status_allowed
        CHECK (
            status IN (
                'UNKNOWN',
                'HEALTHY',
                'ERROR'
            )
        ),

    CONSTRAINT failure_count_nonnegative
        CHECK (consecutive_failures >= 0),

    CONSTRAINT incident_number_nonnegative
        CHECK (incident_number >= 0),

    CONSTRAINT resource_state_consistency
        CHECK (
            (
                status = 'UNKNOWN'
                AND consecutive_failures = 0
                AND last_checked_at IS NULL
                AND first_failure_at IS NULL
            )
            OR
            (
                status = 'HEALTHY'
                AND consecutive_failures = 0
                AND last_checked_at IS NOT NULL
                AND first_failure_at IS NULL
            )
            OR
            (
                status = 'ERROR'
                AND consecutive_failures > 0
                AND incident_number > 0
                AND last_checked_at IS NOT NULL
                AND first_failure_at IS NOT NULL
                AND first_failure_at <= last_checked_at
            )
        )
);

-- =====================================================
-- 2. MONITORING EVENT HISTORY
-- =====================================================

CREATE TABLE public.monitoring_events (
    event_id bigint GENERATED ALWAYS AS IDENTITY
        PRIMARY KEY,

    resource_id text NOT NULL
        REFERENCES public.resource_state(resource_id),

    status text NOT NULL,

    error_code text,

    checked_at timestamptz NOT NULL,

    received_at timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT event_status_allowed
        CHECK (
            status IN ('HEALTHY', 'ERROR')
        ),

    CONSTRAINT event_error_consistency
        CHECK (
            (
                status = 'HEALTHY'
                AND error_code IS NULL
            )
            OR
            (
                status = 'ERROR'
                AND error_code IS NOT NULL
                AND length(btrim(error_code)) > 0
            )
        ),

    CONSTRAINT unique_resource_observation
        UNIQUE (resource_id, checked_at)
);

-- =====================================================
-- 3. NOTIFICATION RESERVATIONS
-- =====================================================

CREATE TABLE public.notification_reservations (
    reservation_id uuid PRIMARY KEY
        DEFAULT gen_random_uuid(),

    resource_id text NOT NULL
        REFERENCES public.resource_state(resource_id),

    incident_number bigint NOT NULL,

    notification_type text NOT NULL,

    reservation_status text NOT NULL
        DEFAULT 'RESERVED',

    created_at timestamptz NOT NULL DEFAULT now(),

    expires_at timestamptz NOT NULL,

    claimed_at timestamptz,

    confirmed_at timestamptz,

    claim_token uuid,

    CONSTRAINT reservation_incident_positive
        CHECK (incident_number > 0),

    CONSTRAINT notification_type_allowed
        CHECK (
            notification_type IN (
                'ERROR',
                'REMINDER',
                'RECOVERY'
            )
        ),

    CONSTRAINT reservation_status_allowed
        CHECK (
            reservation_status IN (
                'RESERVED',
                'CLAIMED',
                'CONFIRMED',
                'EXPIRED',
                'INVALIDATED'
            )
        ),

    CONSTRAINT reservation_expiry_valid
        CHECK (expires_at > created_at),

    CONSTRAINT claim_timestamp_valid
        CHECK (
            claimed_at IS NULL
            OR (
                claimed_at >= created_at
                AND claimed_at < expires_at
            )
        ),

    CONSTRAINT confirmation_timestamp_valid
        CHECK (
            confirmed_at IS NULL
            OR (
                claimed_at IS NOT NULL
                AND confirmed_at >= claimed_at
                AND confirmed_at < expires_at
            )
        ),

    CONSTRAINT claim_token_consistency
        CHECK (
            (claimed_at IS NULL AND claim_token IS NULL)
            OR
            (claimed_at IS NOT NULL AND claim_token IS NOT NULL)
        ),

    CONSTRAINT reservation_state_consistency
        CHECK (
            (
                reservation_status = 'RESERVED'
                AND claimed_at IS NULL
                AND confirmed_at IS NULL
            )
            OR
            (
                reservation_status = 'CLAIMED'
                AND claimed_at IS NOT NULL
                AND confirmed_at IS NULL
            )
            OR
            (
                reservation_status = 'CONFIRMED'
                AND claimed_at IS NOT NULL
                AND confirmed_at IS NOT NULL
            )
            OR
            (
                reservation_status IN (
                    'EXPIRED',
                    'INVALIDATED'
                )
                AND confirmed_at IS NULL
            )
        )
);

-- =====================================================
-- 4. INDEXES
-- =====================================================

CREATE INDEX monitoring_events_checked_at_idx
    ON public.monitoring_events (checked_at);

CREATE INDEX reservations_resource_incident_idx
    ON public.notification_reservations (
        resource_id,
        incident_number,
        notification_type
    );

CREATE UNIQUE INDEX one_active_reservation_per_resource
    ON public.notification_reservations (resource_id)
    WHERE reservation_status IN (
        'RESERVED',
        'CLAIMED'
    );

-- =====================================================
-- 5. ROW LEVEL SECURITY
-- =====================================================

ALTER TABLE public.resource_state
    ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.monitoring_events
    ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.notification_reservations
    ENABLE ROW LEVEL SECURITY;

-- No anonymous or authenticated access policies.
-- Backend processing will use restricted server-side access.

-- =====================================================
-- 6. EXPLICIT DATABASE PERMISSIONS
-- =====================================================

REVOKE ALL PRIVILEGES ON TABLE
    public.resource_state,
    public.monitoring_events,
    public.notification_reservations
FROM PUBLIC, anon, authenticated, service_role;

GRANT SELECT, UPDATE
    ON public.resource_state
    TO service_role;

GRANT SELECT, INSERT
    ON public.monitoring_events
    TO service_role;

GRANT SELECT, INSERT, UPDATE
    ON public.notification_reservations
    TO service_role;

REVOKE ALL PRIVILEGES
    ON SEQUENCE public.monitoring_events_event_id_seq
    FROM PUBLIC, anon, authenticated, service_role;

GRANT USAGE, SELECT
    ON SEQUENCE public.monitoring_events_event_id_seq
    TO service_role;

COMMIT;