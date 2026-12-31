import test from "node:test";
import assert from "node:assert/strict";

import {
  createHandler
} from "../../supabase/functions/reliability-monitor/index.ts";

import {
  buildRpcCall
} from "../../supabase/functions/reliability-monitor/rpc-client.ts";

const secret = "a".repeat(64);

const config = {
  monitorSecret: secret,
  supabaseUrl: "http://127.0.0.1:55321",
  serviceRoleKey: "SYNTHETIC_TEST_KEY"
};

const reservation =
  "11111111-1111-4111-8111-111111111111";

const token =
  "22222222-2222-4222-8222-222222222222";

const check = {
  operation: "CHECK",
  resource_id: "orders_feed",
  status: "HEALTHY",
  error_code: null,
  checked_at: "2026-12-31T01:30:00.000Z"
};

const claim = {
  operation: "CLAIM",
  reservation_id: reservation
};

const confirm = {
  operation: "CONFIRM",
  reservation_id: reservation,
  claim_token: token
};

function makeRequest(
  body = check,
  options = {}
) {

  const headers = {
    "content-type": "application/json",
    "x-monitor-secret": secret,
    ...options.headers
  };

  const method = options.method ?? "POST";

  return new Request(
    "http://127.0.0.1/test",
    {
      method,
      headers,
      ...(method === "GET" ? {} : {
        body: JSON.stringify(body)
      })
    }
  );
}

function mockHandler(
  result = { outcome: "ACCEPTED" },
  status = 200,
  overrides = {}
) {

  const calls = [];

  const fetcher = async (url, options) => {

    calls.push({
      url: String(url),
      options
    });

    return new Response(
      JSON.stringify(result),
      { status }
    );
  };

  return {
    calls,
    handler: createHandler(
      { ...config, ...overrides },
      fetcher
    )
  };
}

test("API-01 - Correct authentication", async () => {

  const { handler, calls } = mockHandler();

  const response = await handler(makeRequest());

  assert.equal(response.status, 200);
  assert.equal(calls.length, 1);
});

test("API-02 - Missing authentication", async () => {

  const { handler, calls } = mockHandler();

  const request = makeRequest();

  request.headers.delete("x-monitor-secret");

  const response = await handler(request);

  assert.equal(response.status, 401);
  assert.equal(calls.length, 0);
});

test("API-03 - Incorrect authentication", async () => {

  const { handler, calls } = mockHandler();

  const response = await handler(
    makeRequest(check, {
      headers: {
        "x-monitor-secret": "b".repeat(64)
      }
    })
  );

  assert.equal(response.status, 401);
  assert.equal(calls.length, 0);
});

test("API-04 - Missing server secret", async () => {

  const { handler, calls } = mockHandler(
    undefined,
    200,
    { monitorSecret: undefined }
  );

  const response = await handler(makeRequest());

  assert.equal(response.status, 500);
  assert.equal(calls.length, 0);
});

test("API-05 - Invalid server secret", async () => {

  const { handler, calls } = mockHandler(
    undefined,
    200,
    { monitorSecret: "short" }
  );

  const response = await handler(makeRequest());

  assert.equal(response.status, 500);
  assert.equal(calls.length, 0);
});

test("API-06 - CHECK parameter mapping", () => {

  assert.deepEqual(buildRpcCall(check), {
    functionName: "process_observation",
    parameters: {
      p_resource_id: "orders_feed",
      p_status: "HEALTHY",
      p_error_code: null,
      p_checked_at: check.checked_at
    }
  });
});

test("API-07 - CLAIM parameter mapping", () => {

  assert.deepEqual(buildRpcCall(claim), {
    functionName: "claim_notification",
    parameters: {
      p_reservation_id: reservation
    }
  });
});

test("API-08 - CONFIRM parameter mapping", () => {

  assert.deepEqual(buildRpcCall(confirm), {
    functionName: "confirm_notification",
    parameters: {
      p_reservation_id: reservation,
      p_claim_token: token
    }
  });
});

test("API-09 - Successful CHECK response", async () => {

  const { handler, calls } = mockHandler();

  const response = await handler(makeRequest());

  assert.deepEqual(await response.json(), {
    ok: true,
    operation: "CHECK",
    data: { outcome: "ACCEPTED" }
  });

  assert.ok(
    calls[0].url.endsWith(
      "/rest/v1/rpc/process_observation"
    )
  );
});

test("API-10 - Successful CLAIM response", async () => {

  const { handler } = mockHandler({
    outcome: "CLAIMED",
    claim_token: token
  });

  const response = await handler(
    makeRequest(claim)
  );

  const body = await response.json();

  assert.equal(response.status, 200);
  assert.equal(body.operation, "CLAIM");
  assert.equal(body.data.claim_token, token);
});

test("API-11 - Successful CONFIRM response", async () => {

  const { handler } = mockHandler({
    outcome: "CONFIRMED"
  });

  const response = await handler(
    makeRequest(confirm)
  );

  const body = await response.json();

  assert.equal(response.status, 200);
  assert.equal(body.data.outcome, "CONFIRMED");
});

test("API-12 - Duplicate business outcome", async () => {

  const { handler } = mockHandler({
    outcome: "DUPLICATE_OBSERVATION"
  });

  const response = await handler(makeRequest());

  const body = await response.json();

  assert.equal(response.status, 200);
  assert.equal(
    body.data.outcome,
    "DUPLICATE_OBSERVATION"
  );
});

test("API-13 - Unsupported method", async () => {

  const { handler, calls } = mockHandler();

  const response = await handler(
    makeRequest(check, { method: "GET" })
  );

  assert.equal(response.status, 405);
  assert.equal(response.headers.get("allow"), "POST");
  assert.equal(calls.length, 0);
});

test("API-14 - Invalid operation", async () => {

  const { handler, calls } = mockHandler();

  const response = await handler(
    makeRequest({ operation: "DELETE" })
  );

  assert.equal(response.status, 400);
  assert.equal(calls.length, 0);
});

test("API-15 - Database unavailable", async () => {

  const { handler } = mockHandler(
    { message: "SYNTHETIC_ERROR" },
    503
  );

  const response = await handler(makeRequest());

  assert.equal(response.status, 503);
});

test("API-16 - Database input rejection", async () => {

  const { handler } = mockHandler(
    { message: "INVALID_TIMESTAMP" },
    400
  );

  const response = await handler(makeRequest());

  const body = await response.json();

  assert.equal(response.status, 400);
  assert.equal(
    body.error.code,
    "INVALID_TIMESTAMP"
  );
});

test("API-17 - Unexpected database failure", async () => {

  const { handler } = mockHandler(
    { message: "SYNTHETIC_PRIVATE_ERROR" },
    500
  );

  const response = await handler(makeRequest());

  const body = await response.text();

  assert.equal(response.status, 500);

  assert.equal(
    body.includes("SYNTHETIC_PRIVATE_ERROR"),
    false
  );
});

test("API-18 - Network failure", async () => {

  const handler = createHandler(
    config,
    async () => {
      throw new Error("SYNTHETIC_NETWORK_FAILURE");
    }
  );

  const response = await handler(makeRequest());

  assert.equal(response.status, 503);

  const body = await response.json();

  assert.equal(
    body.error.code,
    "DATABASE_UNAVAILABLE"
  );
});

test("API-19 - Remote database URL blocked", async () => {

  const { handler, calls } = mockHandler(
    undefined,
    200,
    {
      supabaseUrl:
        "https://synthetic-project.example.com"
    }
  );

  const response = await handler(makeRequest());

  assert.equal(response.status, 500);
  assert.equal(calls.length, 0);
});

test("API-20 - Response security headers", async () => {

  const { handler } = mockHandler();

  const response = await handler(makeRequest());

  assert.equal(
    response.headers.get("cache-control"),
    "no-store"
  );

  assert.equal(
    response.headers.get("x-content-type-options"),
    "nosniff"
  );

  assert.ok(
    response.headers.get("content-type")
      .startsWith("application/json")
  );

  const body = await response.text();

  assert.equal(
    body.includes(config.serviceRoleKey),
    false
  );

  assert.equal(body.includes(secret), false);
});