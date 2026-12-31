import test from "node:test";
import assert from "node:assert/strict";

import {
  validateRequest,
  parseJsonBody
} from "../../supabase/functions/reliability-monitor/validation.ts";

import {
  ApiError
} from "../../supabase/functions/reliability-monitor/types.ts";

const reservation =
  "11111111-1111-4111-8111-111111111111";

const token =
  "22222222-2222-4222-8222-222222222222";

const healthy = {
  operation: "CHECK",
  resource_id: "orders_feed",
  status: "HEALTHY",
  error_code: null,
  checked_at: "2026-12-31T01:30:00.000Z"
};

function expectError(value, code) {

  assert.throws(
    () => validateRequest(value),
    error =>
      error instanceof ApiError &&
      error.code === code
  );
}

function request(body, headers = {}) {

  return new Request(
    "http://127.0.0.1/test",
    {
      method: "POST",
      headers: {
        "content-type": "application/json",
        ...headers
      },
      body
    }
  );
}

test("VAL-01 - Valid healthy CHECK", () => {
  assert.deepEqual(
    validateRequest(healthy),
    healthy
  );
});

test("VAL-02 - Valid error CHECK", () => {

  const input = {
    ...healthy,
    status: "ERROR",
    error_code: "HTTP_503"
  };

  assert.deepEqual(
    validateRequest(input),
    input
  );
});

test("VAL-03 - Valid CLAIM", () => {

  const input = {
    operation: "CLAIM",
    reservation_id: reservation
  };

  assert.deepEqual(
    validateRequest(input),
    input
  );
});

test("VAL-04 - Valid CONFIRM", () => {

  const input = {
    operation: "CONFIRM",
    reservation_id: reservation,
    claim_token: token
  };

  assert.deepEqual(
    validateRequest(input),
    input
  );
});

test("VAL-05 - Null request rejected", () => {
  expectError(null, "INVALID_REQUEST");
});

test("VAL-06 - Unsupported operation rejected", () => {

  expectError(
    { operation: "DELETE" },
    "INVALID_OPERATION"
  );
});

test("VAL-07 - Missing field rejected", () => {

  const input = { ...healthy };

  delete input.checked_at;

  expectError(input, "MISSING_FIELD");
});

test("VAL-08 - Unexpected field rejected", () => {

  expectError(
    {
      ...healthy,
      extra: true
    },
    "UNEXPECTED_FIELD"
  );
});

test("VAL-09 - Invalid resource rejected", () => {

  expectError(
    {
      ...healthy,
      resource_id: "unknown_feed"
    },
    "INVALID_RESOURCE"
  );
});

test("VAL-10 - Invalid health status rejected", () => {

  expectError(
    {
      ...healthy,
      status: "UNKNOWN"
    },
    "INVALID_STATUS"
  );
});

test("VAL-11 - Healthy error code rejected", () => {

  expectError(
    {
      ...healthy,
      error_code: "HTTP_503"
    },
    "INVALID_ERROR_CODE"
  );
});

test("VAL-12 - Missing failure code rejected", () => {

  expectError(
    {
      ...healthy,
      status: "ERROR"
    },
    "INVALID_ERROR_CODE"
  );
});

test("VAL-13 - Impossible calendar date rejected", () => {

  expectError(
    {
      ...healthy,
      checked_at: "2026-02-30T08:00:00.000Z"
    },
    "INVALID_TIMESTAMP"
  );
});

test("VAL-14 - Invalid reservation UUID rejected", () => {

  expectError(
    {
      operation: "CLAIM",
      reservation_id: "invalid"
    },
    "INVALID_RESERVATION_ID"
  );
});

test("VAL-15 - Invalid claim token rejected", () => {

  expectError(
    {
      operation: "CONFIRM",
      reservation_id: reservation,
      claim_token: "invalid"
    },
    "INVALID_CLAIM_TOKEN"
  );
});

test("VAL-16 - Valid JSON body accepted", async () => {

  const result = await parseJsonBody(
    request(JSON.stringify(healthy))
  );

  assert.deepEqual(result, healthy);
});

test("VAL-17 - Malformed JSON rejected", async () => {

  await assert.rejects(
    () => parseJsonBody(request('{"operation":')),
    {
      code: "INVALID_JSON",
      status: 400
    }
  );
});

test("VAL-18 - Incorrect content type rejected", async () => {

  await assert.rejects(
    () => parseJsonBody(
      request("{}", {
        "content-type": "text/plain"
      })
    ),
    {
      code: "UNSUPPORTED_CONTENT_TYPE",
      status: 415
    }
  );
});

test("VAL-19 - Oversized declared length rejected", async () => {

  await assert.rejects(
    () => parseJsonBody(
      request("{}", {
        "content-length": "16385"
      })
    ),
    {
      code: "PAYLOAD_TOO_LARGE",
      status: 413
    }
  );
});

test("VAL-20 - Oversized actual body rejected", async () => {

  await assert.rejects(
    () => parseJsonBody(
      request(
        JSON.stringify({
          data: "x".repeat(17000)
        }),
        {
          "content-length": "10"
        }
      )
    ),
    {
      code: "PAYLOAD_TOO_LARGE",
      status: 413
    }
  );
});