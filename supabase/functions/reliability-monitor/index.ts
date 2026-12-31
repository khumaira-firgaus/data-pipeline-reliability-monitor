import { ApiError } from "./types.ts";

import {
  authenticate
} from "./authentication.ts";

import {
  parseJsonBody,
  validateRequest
} from "./validation.ts";

import {
  executeRpc
} from "./rpc-client.ts";

import {
  successResponse,
  errorResponse
} from "./responses.ts";

export interface HandlerConfig {
  monitorSecret: string | undefined;
  supabaseUrl: string | undefined;
  serviceRoleKey: string | undefined;
}

export function createHandler(
  config: HandlerConfig,
  fetcher: typeof fetch = fetch
) {

  return async function handler(
    request: Request
  ): Promise<Response> {

    try {

      if (request.method !== "POST") {

        throw new ApiError(
          "METHOD_NOT_ALLOWED",
          "Only POST requests are supported.",
          405
        );
      }

      await authenticate(
        request,
        config.monitorSecret
      );

      const body = await parseJsonBody(request);

      const validated = validateRequest(body);

      const result = await executeRpc(
        validated,
        {
          supabaseUrl: config.supabaseUrl,
          serviceRoleKey: config.serviceRoleKey
        },
        fetcher
      );

      return successResponse(
        validated.operation,
        result
      );

    } catch (error) {

      return errorResponse(error);
    }
  };
}

if (typeof Deno !== "undefined") {

  Deno.serve(
    createHandler({
      monitorSecret:
        Deno.env.get("MONITOR_SECRET"),
      supabaseUrl:
        Deno.env.get("SUPABASE_URL"),
      serviceRoleKey:
        Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")
    })
  );
}