import { config } from "./config";
import { currentSession } from "./auth";

export type Status = "SUBMITTED" | "PENDING_REVIEW" | "APPROVED" | "DENIED" | "EXPIRED";

export interface CaseSummary {
  caseId: string;
  status: Status;
  courseCode: string;
  employerName: string;
  jobTitle: string;
  startDate: string;
  endDate: string;
  hoursPerWeek: number;
  studentName: string;
  studentEmail: string;
  submittedAt: string;
  updatedAt: string;
  decidedAt?: string;
  reviewerName?: string;
  reviewNote?: string;
  sisSyncStatus?: "SYNCED";
  sisRecordId?: string;
  sisSyncedAt?: string;
}

export interface HistoryEvent {
  type: string;
  at: string;
  actorName?: string;
  note?: string;
}

export interface CaseDetail {
  case: CaseSummary;
  history: HistoryEvent[];
  approvalLetterUrl?: string;
}

export interface NewApplication {
  courseCode: string;
  employerName: string;
  jobTitle: string;
  startDate: string;
  endDate: string;
  hoursPerWeek: number;
}

export class ApiError extends Error {
  readonly status: number;

  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

async function call<T>(url: string, init: RequestInit = {}): Promise<T> {
  const session = currentSession();
  if (!session) throw new ApiError(401, "Your session has ended. Please sign in again.");

  const res = await fetch(url, {
    ...init,
    headers: {
      ...(init.body ? { "content-type": "application/json" } : {}),
      authorization: `Bearer ${session.accessToken}`,
    },
  });
  const body = (await res.json().catch(() => ({}))) as { error?: string };
  if (!res.ok) throw new ApiError(res.status, body.error ?? `Request failed (${res.status})`);
  return body as T;
}

export function listCases(status?: Status): Promise<{ cases: CaseSummary[] }> {
  const url = new URL(config().api.listCases);
  if (status) url.searchParams.set("status", status);
  return call(url.toString());
}

export function getCase(caseId: string): Promise<CaseDetail> {
  const url = new URL(config().api.listCases);
  url.searchParams.set("caseId", caseId);
  return call(url.toString());
}

export function submitCase(app: NewApplication): Promise<{ caseId: string }> {
  return call(config().api.submitCase, { method: "POST", body: JSON.stringify(app) });
}

export function decideCase(caseId: string, decision: "APPROVED" | "DENIED", note: string): Promise<unknown> {
  return call(config().api.decideCase, { method: "POST", body: JSON.stringify({ caseId, decision, note }) });
}
