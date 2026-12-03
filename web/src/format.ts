import type { Status } from "./api";

export function shortDate(isoDate: string): string {
  // YYYY-MM-DD dates are calendar dates: format in UTC so they don't shift a day.
  return new Date(isoDate).toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric", timeZone: "UTC" });
}

export function dateTime(iso: string): string {
  return new Date(iso).toLocaleString("en-US", { dateStyle: "medium", timeStyle: "short" });
}

export const STATUS_LABEL: Record<Status, string> = {
  SUBMITTED: "Submitted",
  PENDING_REVIEW: "Awaiting review",
  APPROVED: "Approved",
  DENIED: "Denied",
  EXPIRED: "Expired",
};

export const EVENT_LABEL: Record<string, string> = {
  SUBMITTED: "Submitted",
  APPROVED: "Approved",
  DENIED: "Denied",
  EXPIRED: "Expired without a decision",
  SIS_SYNCED: "Recorded in student records",
};

export const COURSES: Record<string, string> = {
  INT501: "INT501 Internship (first attempt)",
  INT502: "INT502 Internship (second attempt)",
  INT503: "INT503 Internship (third attempt)",
};
