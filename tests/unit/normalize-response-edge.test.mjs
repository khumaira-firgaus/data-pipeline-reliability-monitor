import test from "node:test";
import assert from "node:assert/strict";

import {
  normalizeResponse,
  NormalizationError
} from "../../integrations/javascript/normalize-response.mjs";

const base = {
  resource_id: "orders_feed",
  http_status: 200,
  body: { status: 200 },
  checked_at: "2026-12-01T08:00:00Z"
};

function input(overrides = {}) {
  return {
    ...structuredClone(base),
    ...overrides
  };
}

function expectError(value, code) {
  assert.throws(
    () => normalizeResponse(value),
    error =>
      error instanceof NormalizationError &&
      error.code === code
  );
}

function expectFailure(value, code) {
  const result = normalizeResponse(value);

  assert.equal(result.status, "ERROR");
  assert.equal(result.error_code, code);
}

// CATEGORY 1: INPUT VALIDATION

test("EDG-01 - Null input rejected", () => {
  expectError(null, "INVALID_INPUT");
});

test("EDG-02 - Undefined input rejected", () => {
  expectError(undefined, "INVALID_INPUT");
});

test("EDG-03 - Array input rejected", () => {
  expectError([], "INVALID_INPUT");
});

test("EDG-04 - Primitive input rejected", () => {
  expectError("invalid", "INVALID_INPUT");
});

test("EDG-05 - Missing resource rejected", () => {
  const value = input();
  delete value.resource_id;

  expectError(value, "INVALID_RESOURCE");
});

test("EDG-06 - Case-sensitive resource validation", () => {
  expectError(
    input({ resource_id: "ORDERS_FEED" }),
    "INVALID_RESOURCE"
  );
});

// CATEGORY 2: TIMESTAMP VALIDATION

test("EDG-07 - Impossible February date rejected", () => {
  expectError(
    input({ checked_at: "2026-02-30T08:00:00Z" }),
    "INVALID_TIMESTAMP"
  );
});

test("EDG-08 - Non-leap-year February 29 rejected", () => {
  expectError(
    input({ checked_at: "2026-02-29T08:00:00Z" }),
    "INVALID_TIMESTAMP"
  );
});

test("EDG-09 - Valid leap-year date accepted", () => {
  const result = normalizeResponse(
    input({ checked_at: "2024-02-29T08:00:00Z" })
  );

  assert.equal(
    result.checked_at,
    "2024-02-29T08:00:00.000Z"
  );
});

test("EDG-10 - Invalid month rejected", () => {
  expectError(
    input({ checked_at: "2026-13-01T08:00:00Z" }),
    "INVALID_TIMESTAMP"
  );
});

test("EDG-11 - Invalid hour rejected", () => {
  expectError(
    input({ checked_at: "2026-12-01T25:00:00Z" }),
    "INVALID_TIMESTAMP"
  );
});

test("EDG-12 - Invalid minute rejected", () => {
  expectError(
    input({ checked_at: "2026-12-01T08:60:00Z" }),
    "INVALID_TIMESTAMP"
  );
});

test("EDG-13 - Missing timezone rejected", () => {
  expectError(
    input({ checked_at: "2026-12-01T08:00:00" }),
    "INVALID_TIMESTAMP"
  );
});

test("EDG-14 - Numeric timestamp rejected", () => {
  expectError(
    input({ checked_at: 1796112000000 }),
    "INVALID_TIMESTAMP"
  );
});

test("EDG-15 - Negative timezone converted", () => {
  const result = normalizeResponse(
    input({
      checked_at: "2026-12-01T08:00:00-05:00"
    })
  );

  assert.equal(
    result.checked_at,
    "2026-12-01T13:00:00.000Z"
  );
});

test("EDG-16 - UTC date rollover handled", () => {
  const result = normalizeResponse(
    input({
      checked_at: "2026-12-01T01:00:00+08:00"
    })
  );

  assert.equal(
    result.checked_at,
    "2026-11-30T17:00:00.000Z"
  );
});

// CATEGORY 3: HTTP AND TRANSPORT

test("EDG-17 - String HTTP status rejected", () => {
  expectError(
    input({ http_status: "200" }),
    "INVALID_HTTP_STATUS"
  );
});

test("EDG-18 - HTTP status below range rejected", () => {
  expectError(
    input({ http_status: 99 }),
    "INVALID_HTTP_STATUS"
  );
});

test("EDG-19 - HTTP status above range rejected", () => {
  expectError(
    input({ http_status: 600 }),
    "INVALID_HTTP_STATUS"
  );
});

test("EDG-20 - HTTP redirect classified", () => {
  expectFailure(
    input({ http_status: 302 }),
    "HTTP_302"
  );
});

test("EDG-21 - Unsupported transport error rejected", () => {
  expectError(
    input({ transport_error: "UNKNOWN_ERROR" }),
    "INVALID_TRANSPORT_ERROR"
  );
});

test("EDG-22 - Transport failure takes precedence", () => {
  expectFailure(
    input({
      transport_error: "TIMEOUT",
      http_status: 503
    }),
    "TIMEOUT"
  );
});

// CATEGORY 4: RESPONSE VALIDATION

test("EDG-23 - Array response rejected", () => {
  expectFailure(
    input({ body: [] }),
    "INVALID_RESPONSE"
  );
});

test("EDG-24 - JSON null response rejected", () => {
  expectFailure(
    input({ body: "null" }),
    "INVALID_RESPONSE"
  );
});

test("EDG-25 - HTTP error precedes JSON parsing", () => {
  expectFailure(
    input({
      http_status: 503,
      body: '{"invalid":'
    }),
    "HTTP_503"
  );
});

test("EDG-26 - Unknown supplier status rejected", () => {
  expectFailure(
    input({
      resource_id: "supplier_api",
      body: { status: "unknown" }
    }),
    "INVALID_RESPONSE"
  );
});

test("EDG-27 - Missing response body rejected", () => {
  const value = input();
  delete value.body;

  expectFailure(value, "INVALID_RESPONSE");
});

// CATEGORY 5: DATA MINIMIZATION

test("EDG-28 - Raw response fields excluded", () => {
  const result = normalizeResponse(
    input({
      body: {
        status: 200,
        internal_message: "SYNTHETIC_INTERNAL_DATA",
        extra_field: "SYNTHETIC_EXTRA_DATA"
      }
    })
  );

  assert.deepEqual(
    Object.keys(result).sort(),
    [
      "resource_id",
      "status",
      "error_code",
      "checked_at"
    ].sort()
  );

  assert.equal(
    JSON.stringify(result).includes("SYNTHETIC_"),
    false
  );
});

test("EDG-29 - Synthetic credential excluded", () => {
  const result = normalizeResponse(
    input({
      authorization: "SYNTHETIC_TEST_TOKEN",
      body: {
        status: 200,
        token: "SYNTHETIC_TEST_TOKEN"
      }
    })
  );

  assert.equal(result.status, "HEALTHY");

  assert.equal(
    JSON.stringify(result).includes(
      "SYNTHETIC_TEST_TOKEN"
    ),
    false
  );
});

test("EDG-30 - Raw error details excluded", () => {
  const result = normalizeResponse(
    input({
      http_status: 500,
      body: {
        message: "SYNTHETIC_PRIVATE_ERROR",
        stack: "SYNTHETIC_STACK_TRACE"
      }
    })
  );

  assert.equal(result.error_code, "HTTP_500");

  assert.equal(
    JSON.stringify(result).includes("SYNTHETIC_"),
    false
  );
});