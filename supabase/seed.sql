-- Synthetic portfolio resources.
-- No production data or external connections.

INSERT INTO public.resource_state (
    resource_id,
    status,
    consecutive_failures,
    incident_number
)
VALUES
    ('orders_feed', 'UNKNOWN', 0, 0),
    ('inventory_feed', 'UNKNOWN', 0, 0),
    ('supplier_api', 'UNKNOWN', 0, 0)
ON CONFLICT (resource_id) DO NOTHING;