import { HttpError } from "./types";

/** 앱 Analytics.Event와 같은 목록. 모르는 이름은 버린다(임의 데이터 저장 방지). */
export const EVENT_NAMES = new Set([
  "onboarding_started", "onboarding_completed", "pet_created", "first_entry_created", "first_entry_within_2min",
  "entry_created", "quicklog_used", "dose_completed", "dose_completed_from_notification",
  "notification_permission_granted", "notification_permission_denied", "share_invite_started", "share_accepted",
  "report_pdf_generated", "csv_exported", "full_export", "deletion_requested", "paywall_shown", "purchase_completed",
  "purchase_pending", "purchase_restored", "ai_requested", "ai_failed", "sync_error", "ad_shown",
]);

export interface EventBatch {
  day: string;
  appVersion: string;
  counts: [string, number][];
}

export function parseEvents(body: unknown): EventBatch {
  const b = body as { day?: unknown; appVersion?: unknown; counts?: unknown } | null;
  if (!b || typeof b.day !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(b.day)) throw new HttpError(400, "invalid_request", { field: "day" });
  if (typeof b.appVersion !== "string" || !/^[0-9.]{1,16}$/.test(b.appVersion)) throw new HttpError(400, "invalid_request", { field: "appVersion" });
  if (typeof b.counts !== "object" || b.counts === null) throw new HttpError(400, "invalid_request", { field: "counts" });
  const counts = Object.entries(b.counts as Record<string, unknown>)
    .filter(([name, value]) => EVENT_NAMES.has(name) && Number.isInteger(value) && (value as number) > 0)
    .map(([name, value]) => [name, Math.min(value as number, 1000)] as [string, number]);
  return { day: b.day, appVersion: b.appVersion, counts };
}
