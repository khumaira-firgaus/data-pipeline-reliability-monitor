import { ApiError } from "./types.ts";

import type {
  ApiResponse,
  Operation
} from "./types.ts";

function jsonResponse(
  body: ApiResponse,
  status: number
): Response {

  const headers = new Headers({
    "content-type": "application/json; charset=utf-8",
    "cache-control": "no-store",
    "x-content-type-options": "nosniff"
  });

  if (status === 405) {

    headers.set("allow", "POST");
  }

  return new Response(
    JSON.stringify(body),
    {
      status,
      headers
    }
  );
}

export function successResponse(
  operation: Operation,
  data: unknown
): Response {

  return jsonResponse(
    {
      ok: true,
      operation,
      data
    },
    200
  );
}

export function errorResponse(
  error: unknown
): Response {

  if (error instanceof ApiError) {

    return jsonResponse(
      {
        ok: false,
        error: {
          code: error.code,
          message: error.message
        }
      },
      error.status
    );
  }

  return jsonResponse(
    {
      ok: false,
      error: {
        code: "INTERNAL_ERROR",
        message: "Unexpected service failure."
      }
    },
    500
  );
}