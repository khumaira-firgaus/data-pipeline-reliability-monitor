/**
 * State API data contracts.
 * Independent synthetic portfolio implementation.
 */

export const SUPPORTED_RESOURCES = [
  "orders_feed",
  "inventory_feed",
  "supplier_api"
] as const;

export const SUPPORTED_OPERATIONS = [
  "CHECK",
  "CLAIM",
  "CONFIRM"
] as const;

export const MAX_BODY_BYTES = 16384;

export type ResourceId =
  typeof SUPPORTED_RESOURCES[number];

export type Operation =
  typeof SUPPORTED_OPERATIONS[number];

export type HealthStatus =
  "HEALTHY" | "ERROR";

export interface CheckRequest {
  operation: "CHECK";
  resource_id: ResourceId;
  status: HealthStatus;
  error_code: string | null;
  checked_at: string;
}

export interface ClaimRequest {
  operation: "CLAIM";
  reservation_id: string;
}

export interface ConfirmRequest {
  operation: "CONFIRM";
  reservation_id: string;
  claim_token: string;
}

export type StateRequest =
  | CheckRequest
  | ClaimRequest
  | ConfirmRequest;

export interface ApiSuccess {
  ok: true;
  operation: Operation;
  data: unknown;
}

export interface ApiFailure {
  ok: false;
  error: {
    code: string;
    message: string;
  };
}

export type ApiResponse =
  | ApiSuccess
  | ApiFailure;

export class ApiError extends Error {

  readonly code: string;
  readonly status: number;

  constructor(
    code: string,
    message: string,
    status = 400
  ) {
    super(message);

    this.name = "ApiError";
    this.code = code;
    this.status = status;
  }
}