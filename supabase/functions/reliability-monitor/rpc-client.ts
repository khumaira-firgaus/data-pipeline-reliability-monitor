import { ApiError } from "./types.ts";

import type {
  StateRequest
} from "./types.ts";

export interface RpcCall {
  functionName: string;
  parameters: Record<string, unknown>;
}

export function buildRpcCall(
  request: StateRequest
): RpcCall {

  switch (request.operation) {

    case "CHECK":

      return {
        functionName: "process_observation",
        parameters: {
          p_resource_id: request.resource_id,
          p_status: request.status,
          p_error_code: request.error_code,
          p_checked_at: request.checked_at
        }
      };

    case "CLAIM":

      return {
        functionName: "claim_notification",
        parameters: {
          p_reservation_id: request.reservation_id
        }
      };

    case "CONFIRM":

      return {
        functionName: "confirm_notification",
        parameters: {
          p_reservation_id: request.reservation_id,
          p_claim_token: request.claim_token
        }
      };
  }
}

export interface RpcConfig {
  supabaseUrl: string | undefined;
  serviceRoleKey: string | undefined;
}

const recognizedInputErrors = new Set([
  "INVALID_RESOURCE",
  "INVALID_STATUS",
  "INVALID_ERROR_CODE",
  "INVALID_TIMESTAMP"
]);

export async function executeRpc(
  request: StateRequest,
  config: RpcConfig,
  fetcher: typeof fetch = fetch
): Promise<unknown> {

  if (
    !config.supabaseUrl ||
    !config.serviceRoleKey
  ) {

    throw new ApiError(
      "CONFIGURATION_ERROR",
      "Database configuration unavailable.",
      500
    );
  }

  let baseUrl: URL;

  try {

    baseUrl = new URL(config.supabaseUrl);

  } catch {

    throw new ApiError(
      "CONFIGURATION_ERROR",
      "Database configuration unavailable.",
      500
    );
  }

  // Restrict this demonstration to local infrastructure.

  const localHosts = new Set([
    "127.0.0.1",
    "localhost",
    "kong",
    "supabase_kong_data-pipeline-reliability-monitor"
  ]);

  if (
    !localHosts.has(baseUrl.hostname) ||
    !["http:", "https:"].includes(baseUrl.protocol) ||
    baseUrl.username ||
    baseUrl.password
  ) {

    throw new ApiError(
      "CONFIGURATION_ERROR",
      "Unsupported database environment.",
      500
    );
  }

  const call = buildRpcCall(request);

  const endpoint = new URL(
    `/rest/v1/rpc/${call.functionName}`,
    baseUrl
  );

  let response: Response;

  try {

    response = await fetcher(endpoint, {
      method: "POST",
      headers: {
        "apikey": config.serviceRoleKey,
        "authorization":
          `Bearer ${config.serviceRoleKey}`,
        "content-type": "application/json",
        "accept": "application/json"
      },
      body: JSON.stringify(call.parameters),
      signal: AbortSignal.timeout(10000),
      redirect: "error"
    });

  } catch {

    throw new ApiError(
      "DATABASE_UNAVAILABLE",
      "Database request could not be completed.",
      503
    );
  }

  if (!response.ok) {

    let errorBody: unknown;

    try {

      errorBody = await response.json();

    } catch {

      errorBody = null;
    }

    if (
      response.status === 400 &&
      errorBody !== null &&
      typeof errorBody === "object"
    ) {

      const message = (
        errorBody as Record<string, unknown>
      ).message;

      if (
        typeof message === "string" &&
        recognizedInputErrors.has(message)
      ) {

        throw new ApiError(
          message,
          "Database rejected the observation.",
          400
        );
      }
    }

    if ([502, 503, 504].includes(response.status)) {

      throw new ApiError(
        "DATABASE_UNAVAILABLE",
        "Database temporarily unavailable.",
        503
      );
    }

    throw new ApiError(
      "DATABASE_ERROR",
      "Database operation failed.",
      500
    );
  }

  let result: unknown;

  try {

    result = await response.json();

  } catch {

    throw new ApiError(
      "INVALID_DATABASE_RESPONSE",
      "Unexpected database response.",
      500
    );
  }

  if (
    result === null ||
    typeof result !== "object" ||
    Array.isArray(result) ||
    typeof (
      result as Record<string, unknown>
    ).outcome !== "string"
  ) {

    throw new ApiError(
      "INVALID_DATABASE_RESPONSE",
      "Unexpected database response.",
      500
    );
  }

  // RPC transport success does not guarantee business success.
  const outcome = (
    result as Record<string, unknown>
  ).outcome;

  if (
    typeof outcome === "string" &&
    recognizedInputErrors.has(outcome)
  ) {

    throw new ApiError(
      outcome,
      "Database rejected the observation.",
      400
    );
  }

  return result;
}