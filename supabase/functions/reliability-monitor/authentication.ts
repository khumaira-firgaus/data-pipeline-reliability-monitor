import { ApiError } from "./types.ts";

const encoder = new TextEncoder();

async function digest(
  value: string
): Promise<Uint8Array> {

  const result = await crypto.subtle.digest(
    "SHA-256",
    encoder.encode(value)
  );

  return new Uint8Array(result);
}

export async function authenticate(
  request: Request,
  expectedSecret: string | undefined
): Promise<void> {

  if (
    !expectedSecret ||
    !/^[a-f0-9]{64}$/.test(expectedSecret)
  ) {

    throw new ApiError(
      "CONFIGURATION_ERROR",
      "Service configuration unavailable.",
      500
    );
  }

  const suppliedSecret =
    request.headers.get("x-monitor-secret");

  if (
    !suppliedSecret ||
    !/^[a-f0-9]{64}$/.test(suppliedSecret)
  ) {

    throw new ApiError(
      "UNAUTHORIZED",
      "Invalid or missing authentication.",
      401
    );
  }

  const [expected, supplied] =
    await Promise.all([
      digest(expectedSecret),
      digest(suppliedSecret)
    ]);

  let difference = 0;

  for (let i = 0; i < expected.length; i++) {

    difference |= expected[i] ^ supplied[i];
  }

  if (difference !== 0) {

    throw new ApiError(
      "UNAUTHORIZED",
      "Invalid or missing authentication.",
      401
    );
  }
}