/**
 * Fixture-driven ETL transformation tests.
 *
 * Uses the native Node.js test framework.
 * No external services or dependencies required.
 */

import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

import {
  normalizeResponse,
  NormalizationError
} from "../../integrations/javascript/normalize-response.mjs";

const fixturePath = new URL(
  "../fixtures/api-response-fixtures.json",
  import.meta.url
);

const fixtures = JSON.parse(
  readFileSync(fixturePath, "utf8")
);

assert.equal(fixtures.length, 24);

assert.equal(
  new Set(fixtures.map(fixture => fixture.id)).size,
  24
);

for (const fixture of fixtures) {

  test(
    `${fixture.id} - ${fixture.description}`,
    () => {

      const input = structuredClone(fixture.input);

      const originalInput = structuredClone(input);

      if (fixture.expected.throws) {

        assert.throws(
          () => normalizeResponse(input),
          error => {
            assert.ok(
              error instanceof NormalizationError
            );

            assert.equal(
              error.code,
              fixture.expected.throws
            );

            return true;
          }
        );

        assert.deepEqual(input, originalInput);

        return;
      }

      const result = normalizeResponse(input);

      const expectedTimestamp =
        fixture.expected.checked_at ??
        new Date(fixture.input.checked_at).toISOString();

      const expected = {
        resource_id: fixture.input.resource_id,
        status: fixture.expected.status,
        error_code: fixture.expected.error_code,
        checked_at: expectedTimestamp
      };

      // Verify the complete normalized observation.

      assert.deepEqual(result, expected);

      // Verify the exact output schema.

      assert.deepEqual(
        Object.keys(result).sort(),
        [
          "resource_id",
          "status",
          "error_code",
          "checked_at"
        ].sort()
      );

      // Verify status and error consistency.

      if (result.status === "HEALTHY") {

        assert.equal(result.error_code, null);

      } else {

        assert.equal(result.status, "ERROR");

        assert.equal(
          typeof result.error_code,
          "string"
        );

        assert.ok(
          result.error_code.trim().length > 0
        );
      }

      // Verify canonical UTC timestamp.

      assert.equal(
        new Date(result.checked_at).toISOString(),
        result.checked_at
      );

      // Verify that transformation is non-mutating.

      assert.deepEqual(input, originalInput);

      // Verify deterministic output.

      assert.deepEqual(
        normalizeResponse(input),
        result
      );
    }
  );
}