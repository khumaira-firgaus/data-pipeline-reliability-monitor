-- Migration unit 1: schema_changes
-- Transaction mode: transactional
-- Boundary reason: default

CREATE TABLE public.monitoring_events (
  event_id    bigint                   GENERATED ALWAYS AS IDENTITY NOT NULL,
  resource_id text                     NOT NULL,
  status      text                     NOT NULL,
  error_code  text,
  checked_at  timestamp with time zone NOT NULL,
  received_at timestamp with time zone DEFAULT now() NOT NULL
);

ALTER TABLE public.monitoring_events
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.monitoring_events
  ADD CONSTRAINT event_error_consistency CHECK (status = 'HEALTHY'::text AND error_code IS NULL OR status = 'ERROR'::text AND error_code IS
    NOT NULL AND length(btrim(error_code)) > 0);

ALTER TABLE public.monitoring_events
  ADD CONSTRAINT event_status_allowed CHECK (status = ANY (ARRAY['HEALTHY'::text, 'ERROR'::text]));

ALTER TABLE public.monitoring_events
  ADD CONSTRAINT monitoring_events_pkey PRIMARY KEY (event_id);

ALTER TABLE public.monitoring_events
  ADD CONSTRAINT unique_resource_observation UNIQUE (resource_id, checked_at);

GRANT INSERT, SELECT ON public.monitoring_events TO service_role;

CREATE INDEX monitoring_events_checked_at_idx ON public.monitoring_events (checked_at);

CREATE TABLE public.notification_reservations (
  reservation_id     uuid                     DEFAULT gen_random_uuid() NOT NULL,
  resource_id        text                     NOT NULL,
  incident_number    bigint                   NOT NULL,
  notification_type  text                     NOT NULL,
  reservation_status text                     DEFAULT 'RESERVED'::text NOT NULL,
  created_at         timestamp with time zone DEFAULT now() NOT NULL,
  expires_at         timestamp with time zone NOT NULL,
  claimed_at         timestamp with time zone,
  confirmed_at       timestamp with time zone,
  claim_token        uuid
);

ALTER TABLE public.notification_reservations
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.notification_reservations
  ADD CONSTRAINT claim_timestamp_valid CHECK (claimed_at IS NULL OR claimed_at >= created_at AND claimed_at < expires_at);

ALTER TABLE public.notification_reservations
  ADD CONSTRAINT claim_token_consistency CHECK (claimed_at IS NULL AND claim_token IS NULL OR claimed_at IS NOT NULL AND claim_token IS NOT NULL);

ALTER TABLE public.notification_reservations
  ADD CONSTRAINT confirmation_timestamp_valid CHECK (confirmed_at IS NULL OR claimed_at IS NOT NULL AND confirmed_at >= claimed_at AND confirmed_at < expires_at);

ALTER TABLE public.notification_reservations
  ADD CONSTRAINT notification_reservations_pkey PRIMARY KEY (reservation_id);

ALTER TABLE public.notification_reservations
  ADD CONSTRAINT notification_type_allowed CHECK (notification_type = ANY (ARRAY['ERROR'::text, 'REMINDER'::text, 'RECOVERY'::text]));

ALTER TABLE public.notification_reservations
  ADD CONSTRAINT reservation_expiry_valid CHECK (expires_at > created_at);

ALTER TABLE public.notification_reservations
  ADD CONSTRAINT reservation_incident_positive CHECK (incident_number > 0);

ALTER TABLE public.notification_reservations
  ADD CONSTRAINT reservation_state_consistency
    CHECK (reservation_status = 'RESERVED'::text AND claimed_at IS NULL AND confirmed_at IS NULL OR reservation_status = 'CLAIMED'::text AND claimed_at IS
    NOT NULL AND confirmed_at IS NULL OR reservation_status = 'CONFIRMED'::text AND claimed_at IS NOT NULL AND confirmed_at IS
    NOT NULL OR (reservation_status = ANY (ARRAY['EXPIRED'::text, 'INVALIDATED'::text])) AND confirmed_at IS NULL);

ALTER TABLE public.notification_reservations
  ADD CONSTRAINT reservation_status_allowed CHECK (reservation_status = ANY (ARRAY['RESERVED'::text, 'CLAIMED'::text, 'CONFIRMED'::text, 'EXPIRED'::text, 'INVALIDATED'::text]));

GRANT INSERT, SELECT, UPDATE ON public.notification_reservations TO service_role;

CREATE UNIQUE INDEX one_active_reservation_per_resource ON public.notification_reservations (resource_id)
  WHERE reservation_status = ANY (ARRAY['RESERVED'::text, 'CLAIMED'::text]);

CREATE INDEX reservations_resource_incident_idx ON public.notification_reservations (resource_id, incident_number, notification_type);

CREATE TABLE public.resource_state (
  resource_id             text                     NOT NULL,
  status                  text                     DEFAULT 'UNKNOWN'::text NOT NULL,
  consecutive_failures    integer                  DEFAULT 0 NOT NULL,
  last_checked_at         timestamp with time zone,
  first_failure_at        timestamp with time zone,
  last_recovered_at       timestamp with time zone,
  last_alert_confirmed_at timestamp with time zone,
  incident_number         bigint                   DEFAULT 0 NOT NULL,
  updated_at              timestamp with time zone DEFAULT now() NOT NULL
);

ALTER TABLE public.resource_state
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.resource_state
  ADD CONSTRAINT failure_count_nonnegative CHECK (consecutive_failures >= 0);

ALTER TABLE public.resource_state
  ADD CONSTRAINT incident_number_nonnegative CHECK (incident_number >= 0);

ALTER TABLE public.resource_state
  ADD CONSTRAINT resource_id_allowed CHECK (resource_id = ANY (ARRAY['orders_feed'::text, 'inventory_feed'::text, 'supplier_api'::text]));

ALTER TABLE public.resource_state
  ADD CONSTRAINT resource_state_consistency
    CHECK
    (status = 'UNKNOWN'::text AND consecutive_failures = 0 AND last_checked_at IS NULL AND first_failure_at IS NULL OR status = 'HEALTHY'::text AND consecutive_failures = 0 AND
    last_checked_at IS NOT NULL AND first_failure_at IS NULL OR status = 'ERROR'::text AND consecutive_failures > 0 AND incident_number > 0 AND last_checked_at IS
    NOT NULL AND first_failure_at IS NOT NULL AND first_failure_at <= last_checked_at);

ALTER TABLE public.resource_state
  ADD CONSTRAINT resource_state_pkey PRIMARY KEY (resource_id);

ALTER TABLE public.monitoring_events
  ADD CONSTRAINT monitoring_events_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES public.resource_state(resource_id);

ALTER TABLE public.notification_reservations
  ADD CONSTRAINT notification_reservations_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES public.resource_state(resource_id);

ALTER TABLE public.resource_state
  ADD CONSTRAINT resource_status_allowed CHECK (status = ANY (ARRAY['UNKNOWN'::text, 'HEALTHY'::text, 'ERROR'::text]));

GRANT SELECT, UPDATE ON public.resource_state TO service_role;

-- =====================================================
-- EXPLICIT PRIVILEGE HARDENING
-- Preserve least-privilege access across environments.
-- Do not depend on database default privileges.
-- =====================================================

BEGIN;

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
