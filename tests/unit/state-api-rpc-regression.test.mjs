import test from "node:test";
import assert from "node:assert/strict";

import {
  createHandler
} from "../../supabase/functions/reliability-monitor/index.ts";

const secret = "a".repeat(64);

const config = {
  monitorSecret: secret,
  supabaseUrl: "http://127.0.0.1:55321",
  serviceRoleKey: "SYNTHETIC_TEST_KEY"
};

const check = {
  operation: "CHECK",
  resource_id: "orders_feed",
  status: "HEALTHY",
  error_code: null,
  checked_at: "2026-12-31T01:30:00.000Z"
};

const confirm = {
  operation: "CONFIRM",
  reservation_id:
    "11111111-1111-4111-8111-111111111111",
  claim_token:
    "22222222-2222-4222-8222-222222222222"
};

function makeRequest(payload) {

  return new Request(
    "http://127.0.0.1/test",
    {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-monitor-secret": secret
      },
      body: JSON.stringify(payload)
    }
  );
}

const cases = [
  {
    id: "RPC-REG-01",
    outcome: "INVALID_RESOURCE",
    expectedStatus: 400,
    payload: check
  },
  {
    id: "RPC-REG-02",
    outcome: "INVALID_STATUS",
    expectedStatus: 400,
    payload: check
  },
  {
    id: "RPC-REG-03",
    outcome: "INVALID_ERROR_CODE",
    expectedStatus: 400,
    payload: check
  },
  {
    id: "RPC-REG-04",
    outcome: "INVALID_TIMESTAMP",
    expectedStatus: 400,
    payload: check
  },
  {
    id: "RPC-REG-05",
    outcome: "ACCEPTED",
    expectedStatus: 200,
    payload: check
  },
  {
    id: "RPC-REG-06",
    outcome: "DUPLICATE_OBSERVATION",
    expectedStatus: 200,
    payload: check
  },
  {
    id: "RPC-REG-07",
    outcome: "STALE_OBSERVATION",
    expectedStatus: 200,
    payload: check
  },
  {
    id: "RPC-REG-08",
    outcome: "ALREADY_CONFIRMED",
    expectedStatus: 200,
    payload: confirm
  }
];

assert.equal(cases.length, 8);

assert.equal(
  new Set(cases.map(item => item.id)).size,
  8
);

for (const item of cases) {

  test(
    `${item.id} - ${item.outcome}`,
    async () => {

      const calls = [];

      const fetcher = async (url, options) => {

        calls.push({
          url: String(url),
          method: options.method
        });

        return new Response(
          JSON.stringify({
            outcome: item.outcome
          }),
          {
            status: 200,
            headers: {
              "content-type": "application/json"
            }
          }
        );
      };

      const handler = createHandler(
        config,
        fetcher
      );

      const response = await handler(
        makeRequest(item.payload)
      );

      assert.equal(calls.length, 1);

      assert.equal(calls[0].method, "POST");

      const expectedRpc =
        item.payload.operation === "CONFIRM"
          ? "confirm_notification"
          : "process_observation";

      assert.ok(
        calls[0].url.endsWith(
          `/rest/v1/rpc/${expectedRpc}`
        )
      );

      assert.equal(
        response.status,
        item.expectedStatus
      );

      const body = await response.json();

      if (item.expectedStatus === 400) {

        assert.deepEqual(body, {
          ok: false,
          error: {
            code: item.outcome,
            message:
              "Database rejected the observation."
          }
        });

      } else {

        assert.deepEqual(body, {
          ok: true,
          operation: item.payload.operation,
          data: {
            outcome: item.outcome
          }
        });
      }

      assert.equal(
        response.headers.get("cache-control"),
        "no-store"
      );

      assert.equal(
        response.headers.get(
          "x-content-type-options"
        ),
        "nosniff"
      );

      const serialized = JSON.stringify(body);

      assert.equal(
        serialized.includes(secret),
        false
      );

      assert.equal(
        serialized.includes(config.serviceRoleKey),
        false
      );
    }
  );
}