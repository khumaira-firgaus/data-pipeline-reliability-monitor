import assert from "node:assert/strict";

import {
  normalizeResponse
} from "../../integrations/javascript/normalize-response.mjs";

const checkedAt = "2026-12-01T08:00:00Z";

const healthy = normalizeResponse({
  resource_id: "orders_feed",
  http_status: 200,
  body: { status: 200 },
  checked_at: checkedAt
});

assert.deepEqual(healthy, {
  resource_id: "orders_feed",
  status: "HEALTHY",
  error_code: null,
  checked_at: "2026-12-01T08:00:00.000Z"
});

console.log("[PASS] SMK-01 Healthy response");

const failed = normalizeResponse({
  resource_id: "supplier_api",
  http_status: 503,
  body: {},
  checked_at: checkedAt
});

assert.equal(failed.status, "ERROR");
assert.equal(failed.error_code, "HTTP_503");

console.log("[PASS] SMK-02 HTTP failure");

const timeout = normalizeResponse({
  resource_id: "inventory_feed",
  transport_error: "TIMEOUT",
  checked_at: checkedAt
});

assert.equal(timeout.status, "ERROR");
assert.equal(timeout.error_code, "TIMEOUT");

console.log("[PASS] SMK-03 Transport timeout");

const malformed = normalizeResponse({
  resource_id: "orders_feed",
  http_status: 200,
  body: '{"status":',
  checked_at: checkedAt
});

assert.equal(malformed.status, "ERROR");
assert.equal(malformed.error_code, "INVALID_JSON");

console.log("[PASS] SMK-04 Malformed JSON");

const timezone = normalizeResponse({
  resource_id: "orders_feed",
  http_status: 200,
  body: '{"status":200}',
  checked_at: "2026-12-01T18:00:00+08:00"
});

assert.equal(
  timezone.checked_at,
  "2026-12-01T10:00:00.000Z"
);

console.log("[PASS] SMK-05 UTC normalization");

assert.throws(
  () => normalizeResponse({
    resource_id: "unknown_feed",
    checked_at: checkedAt
  }),
  { code: "INVALID_RESOURCE" }
);

console.log("[PASS] SMK-06 Invalid resource");

console.log("");
console.log("Smoke test scenarios: 6");
console.log("Passed scenarios: 6");
console.log("[PASS] NORMALIZER_SMOKE_TEST_COMPLETE");