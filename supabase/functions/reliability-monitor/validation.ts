import {
  ApiError,
  SUPPORTED_RESOURCES,
  MAX_BODY_BYTES
} from "./types.ts";

import type {
  ResourceId,
  StateRequest
} from "./types.ts";

function isObject(
  value: unknown
): value is Record<string, unknown> {

  return (
    value !== null &&
    typeof value === "object" &&
    !Array.isArray(value)
  );
}

function validateFields(
  value: Record<string, unknown>,
  required: readonly string[]
): void {

  for (const field of required) {

    if (!Object.hasOwn(value, field)) {

      throw new ApiError(
        "MISSING_FIELD",
        `Required field is missing: ${field}.`
      );
    }
  }

  for (const field of Object.keys(value)) {

    if (!required.includes(field)) {

      throw new ApiError(
        "UNEXPECTED_FIELD",
        "Request contains an unsupported field."
      );
    }
  }
}

function validateUuid(
  value: unknown,
  code: string
): string {

  const pattern =
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

  if (
    typeof value !== "string" ||
    !pattern.test(value)
  ) {

    throw new ApiError(
      code,
      "Invalid UUID format."
    );
  }

  return value.toLowerCase();
}

function validateTimestamp(
  value: unknown
): string {

  const pattern =
    /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/;

  if (
    typeof value !== "string" ||
    !pattern.test(value) ||
    value.startsWith("0000-")
  ) {

    throw new ApiError(
      "INVALID_TIMESTAMP",
      "A canonical UTC timestamp is required."
    );
  }

  const date = new Date(value);

  if (
    !Number.isFinite(date.getTime()) ||
    date.toISOString() !== value
  ) {

    throw new ApiError(
      "INVALID_TIMESTAMP",
      "Invalid calendar date or time."
    );
  }

  return value;
}

export function validateRequest(
  value: unknown
): StateRequest {

  if (!isObject(value)) {

    throw new ApiError(
      "INVALID_REQUEST",
      "Request must be a JSON object."
    );
  }

  switch (value.operation) {

    case "CHECK": {

      validateFields(value, [
        "operation",
        "resource_id",
        "status",
        "error_code",
        "checked_at"
      ]);

      if (
        typeof value.resource_id !== "string" ||
        !SUPPORTED_RESOURCES.includes(
          value.resource_id as ResourceId
        )
      ) {

        throw new ApiError(
          "INVALID_RESOURCE",
          "Unsupported resource identifier."
        );
      }

      if (
        value.status !== "HEALTHY" &&
        value.status !== "ERROR"
      ) {

        throw new ApiError(
          "INVALID_STATUS",
          "Unsupported health status."
        );
      }

      let errorCode: string | null = null;

      if (value.status === "HEALTHY") {

        if (value.error_code !== null) {

          throw new ApiError(
            "INVALID_ERROR_CODE",
            "Healthy observations require a null error code."
          );
        }

      } else {

        if (
          typeof value.error_code !== "string" ||
          value.error_code.trim().length === 0
        ) {

          throw new ApiError(
            "INVALID_ERROR_CODE",
            "Failed observations require an error code."
          );
        }

        errorCode = value.error_code;
      }

      return {
        operation: "CHECK",
        resource_id: value.resource_id as ResourceId,
        status: value.status,
        error_code: errorCode,
        checked_at: validateTimestamp(value.checked_at)
      };
    }

    case "CLAIM": {

      validateFields(value, [
        "operation",
        "reservation_id"
      ]);

      return {
        operation: "CLAIM",
        reservation_id: validateUuid(
          value.reservation_id,
          "INVALID_RESERVATION_ID"
        )
      };
    }

    case "CONFIRM": {

      validateFields(value, [
        "operation",
        "reservation_id",
        "claim_token"
      ]);

      return {
        operation: "CONFIRM",
        reservation_id: validateUuid(
          value.reservation_id,
          "INVALID_RESERVATION_ID"
        ),
        claim_token: validateUuid(
          value.claim_token,
          "INVALID_CLAIM_TOKEN"
        )
      };
    }

    default:

      throw new ApiError(
        "INVALID_OPERATION",
        "Supported operations are CHECK, CLAIM and CONFIRM."
      );
  }
}

export async function parseJsonBody(
  request: Request
): Promise<unknown> {

  const contentType =
    request.headers.get("content-type")
      ?.split(";")[0]
      .trim()
      .toLowerCase();

  if (contentType !== "application/json") {

    throw new ApiError(
      "UNSUPPORTED_CONTENT_TYPE",
      "Content type must be application/json.",
      415
    );
  }

  const contentLength =
    request.headers.get("content-length");

  if (
    contentLength !== null &&
    Number(contentLength) > MAX_BODY_BYTES
  ) {

    throw new ApiError(
      "PAYLOAD_TOO_LARGE",
      "Request body exceeds the permitted size.",
      413
    );
  }

  if (!request.body) {

    throw new ApiError(
      "INVALID_JSON",
      "A JSON request body is required."
    );
  }

  const reader = request.body.getReader();

  const decoder = new TextDecoder(
    "utf-8",
    { fatal: true }
  );

  let totalBytes = 0;
  let text = "";

  try {

    while (true) {

      const { done, value } = await reader.read();

      if (done) {
        break;
      }

      totalBytes += value.byteLength;

      if (totalBytes > MAX_BODY_BYTES) {

        await reader.cancel().catch(() => {});

        throw new ApiError(
          "PAYLOAD_TOO_LARGE",
          "Request body exceeds the permitted size.",
          413
        );
      }

      text += decoder.decode(
        value,
        { stream: true }
      );
    }

    text += decoder.decode();

    return JSON.parse(text);

  } catch (error) {

    if (error instanceof ApiError) {
      throw error;
    }

    throw new ApiError(
      "INVALID_JSON",
      "Request body contains invalid JSON."
    );

  } finally {

    reader.releaseLock();
  }
}