/**
 * Data Pipeline Reliability Monitor
 *
 * Independent synthetic ETL transformation component.
 * No production endpoints or external dependencies.
 */

const SUPPORTED_RESOURCES = new Set([
  "orders_feed",
  "inventory_feed",
  "supplier_api"
]);

const TRANSPORT_ERRORS = new Set([
  "TIMEOUT",
  "NETWORK_ERROR"
]);

export class NormalizationError extends Error {
  constructor(code) {
    super(code);
    this.name = "NormalizationError";
    this.code = code;
  }
}

function isObject(value) {
  return (
    value !== null &&
    typeof value === "object" &&
    !Array.isArray(value)
  );
}

function normalizeTimestamp(value) {
  if (typeof value !== "string") {
    throw new NormalizationError("INVALID_TIMESTAMP");
  }

  const pattern =
    /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.\d{1,3})?(Z|[+-]\d{2}:\d{2})$/;

  const match = pattern.exec(value);

  if (!match) {
    throw new NormalizationError("INVALID_TIMESTAMP");
  }

  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const hour = Number(match[4]);
  const minute = Number(match[5]);
  const second = Number(match[6]);

  const leapYear =
    year % 4 === 0 &&
    (year % 100 !== 0 || year % 400 === 0);

  const daysPerMonth = [
    31, leapYear ? 29 : 28, 31, 30,
    31, 30, 31, 31, 30, 31, 30, 31
  ];

  if (
    year < 1 ||
    month < 1 ||
    month > 12 ||
    day < 1 ||
    day > daysPerMonth[month - 1] ||
    hour > 23 ||
    minute > 59 ||
    second > 59
  ) {
    throw new NormalizationError("INVALID_TIMESTAMP");
  }

  const date = new Date(value);

  if (!Number.isFinite(date.getTime())) {
    throw new NormalizationError("INVALID_TIMESTAMP");
  }

  return date.toISOString();
}

function buildObservation(
  resourceId,
  checkedAt,
  errorCode = null
) {
  return {
    resource_id: resourceId,
    status: errorCode === null ? "HEALTHY" : "ERROR",
    error_code: errorCode,
    checked_at: checkedAt
  };
}

function classifyApplicationResponse(resourceId, body) {
  if (!isObject(body)) {
    return "INVALID_RESPONSE";
  }

  switch (resourceId) {

    case "orders_feed":
      if (
        !Object.hasOwn(body, "status") ||
        !Number.isInteger(body.status) ||
        body.status < 100 ||
        body.status > 599
      ) {
        return "INVALID_RESPONSE";
      }

      return body.status === 200
        ? null
        : "APPLICATION_ERROR";

    case "inventory_feed":
      if (
        !Object.hasOwn(body, "success") ||
        typeof body.success !== "boolean"
      ) {
        return "INVALID_RESPONSE";
      }

      return body.success
        ? null
        : "APPLICATION_ERROR";

    case "supplier_api":
      if (
        !Object.hasOwn(body, "status") ||
        typeof body.status !== "string"
      ) {
        return "INVALID_RESPONSE";
      }

      if (body.status === "ok") {
        return null;
      }

      if (body.status === "error") {
        return "APPLICATION_ERROR";
      }

      return "INVALID_RESPONSE";

    default:
      throw new NormalizationError("INVALID_RESOURCE");
  }
}

export function normalizeResponse(input) {
  if (!isObject(input)) {
    throw new NormalizationError("INVALID_INPUT");
  }

  const resourceId = input.resource_id;

  if (!SUPPORTED_RESOURCES.has(resourceId)) {
    throw new NormalizationError("INVALID_RESOURCE");
  }

  const checkedAt = normalizeTimestamp(
    input.checked_at
  );

  // Transport failures take precedence over HTTP parsing.

  if (Object.hasOwn(input, "transport_error")) {
    if (!TRANSPORT_ERRORS.has(input.transport_error)) {
      throw new NormalizationError(
        "INVALID_TRANSPORT_ERROR"
      );
    }

    return buildObservation(
      resourceId,
      checkedAt,
      input.transport_error
    );
  }

  const httpStatus = input.http_status;

  if (
    !Number.isInteger(httpStatus) ||
    httpStatus < 100 ||
    httpStatus > 599
  ) {
    throw new NormalizationError(
      "INVALID_HTTP_STATUS"
    );
  }

  // Non-success HTTP responses are classified
  // before inspecting the application response body.

  if (httpStatus < 200 || httpStatus >= 300) {
    return buildObservation(
      resourceId,
      checkedAt,
      `HTTP_${httpStatus}`
    );
  }

  let body = input.body;

  if (typeof body === "string") {
    try {
      body = JSON.parse(body);
    } catch {
      return buildObservation(
        resourceId,
        checkedAt,
        "INVALID_JSON"
      );
    }
  }

  const errorCode = classifyApplicationResponse(
    resourceId,
    body
  );

  return buildObservation(
    resourceId,
    checkedAt,
    errorCode
  );
}