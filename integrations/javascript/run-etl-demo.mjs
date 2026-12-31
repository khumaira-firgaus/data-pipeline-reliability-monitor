import { normalizeResponse } from "./normalize-response.mjs";
import assert from "node:assert/strict";

const endpoint =
  "http://127.0.0.1:55321/functions/v1/reliability-monitor";

const secret = process.env.MONITOR_SECRET;

if (!secret || !/^[a-f0-9]{64}$/.test(secret)) {
  throw new Error("Local monitor secret unavailable.");
}

const scenarios = [
  {
    resource_id: "orders_feed",
    http_status: 200,
    body: { status: 200 }
  },
  {
    resource_id: "inventory_feed",
    http_status: 200,
    body: { success: true }
  },
  {
    resource_id: "supplier_api",
    http_status: 200,
    body: { status: "ok" }
  },
  {
    resource_id: "orders_feed",
    http_status: 503,
    body: {}
  },
  {
    resource_id: "orders_feed",
    transport_error: "TIMEOUT"
  },
  {
    resource_id: "orders_feed",
    http_status: 200,
    body: { status: 200 }
  }
];

const expected = [
  ["HEALTHY", null],
  ["HEALTHY", null],
  ["HEALTHY", null],
  ["ERROR", "HTTP_503"],
  ["ERROR", "TIMEOUT"],
  ["HEALTHY", null]
];

let extracted = 0;
let transformed = 0;
let loaded = 0;

const results = [];

for (const [index, scenario] of scenarios.entries()) {

  await new Promise(resolve => setTimeout(resolve, 100));

  // EXTRACT: Read a synthetic source response.

  const raw = {
    ...scenario,
    checked_at: new Date().toISOString()
  };

  extracted++;

  // TRANSFORM: Standardize the source response.

  const observation = normalizeResponse(raw);

  assert.equal(observation.status, expected[index][0]);
  assert.equal(observation.error_code, expected[index][1]);

  transformed++;

  // LOAD: Submit the observation to the local State API.

  const response = await fetch(endpoint, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-monitor-secret": secret
    },
    body: JSON.stringify({
      operation: "CHECK",
      ...observation
    }),
    signal: AbortSignal.timeout(15000),
    redirect: "error"
  });

  const result = await response.json();

  assert.equal(response.status, 200);
  assert.equal(result.ok, true);
  assert.equal(result.data.outcome, "ACCEPTED");

  loaded++;

  results.push({
    observation: index + 1,
    resource: observation.resource_id,
    status: observation.status,
    error_code: observation.error_code,
    checked_at: observation.checked_at,
    outcome: result.data.outcome
  });

  console.log(
    `[PASS] ETL-${String(index + 1).padStart(2, "0")} ` +
    `${observation.resource_id} ` +
    `${observation.status} ` +
    `${observation.error_code ?? "-"}`
  );
}

console.table(results);

console.log(`Extracted: ${extracted}/6`);
console.log(`Transformed: ${transformed}/6`);
console.log(`Loaded: ${loaded}/6`);

assert.equal(loaded, 6);

console.log("[PASS] END_TO_END_ETL_COMPLETE");