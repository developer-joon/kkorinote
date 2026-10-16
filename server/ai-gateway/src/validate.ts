import { type AIRequest, FEATURES, HttpError, LIMITS } from "./types";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const DATE = /^\d{4}-\d{2}-\d{2}$/;

/** 경계에서만 검증한다. 길이 상한은 토큰 상한(비용 상한)이기도 하다. */
export function parseRequest(body: unknown): AIRequest {
  const fail = (field: string): never => {
    throw new HttpError(400, "invalid_request", { field });
  };
  if (typeof body !== "object" || body === null) fail("body");
  const b = body as Record<string, unknown>;
  if (!FEATURES.includes(b.feature as never)) fail("feature");
  if (b.tier !== "standard" && b.tier !== "advanced") fail("tier");
  if (b.locale !== "ko" && b.locale !== "en") fail("locale");
  if (typeof b.requestId !== "string" || !UUID.test(b.requestId)) fail("requestId");
  if (typeof b.transactionId !== "string" || !/^\d{1,32}$/.test(b.transactionId)) fail("transactionId");
  const c = b.context as Record<string, unknown> | undefined;
  if (!c || typeof c !== "object") fail("context");
  if (typeof c!.species !== "string" || c!.species.length > 40) fail("context.species");
  if (typeof c!.periodStart !== "string" || !DATE.test(c!.periodStart)) fail("context.periodStart");
  if (typeof c!.periodEnd !== "string" || !DATE.test(c!.periodEnd)) fail("context.periodEnd");
  for (const key of ["ageText", "weightText"] as const) {
    if (c![key] !== undefined && (typeof c![key] !== "string" || (c![key] as string).length > 60)) fail(`context.${key}`);
  }
  const records = c!.records;
  if (!Array.isArray(records) || records.length > LIMITS.maxRecords) fail("context.records");
  let total = 0;
  for (const r of records as unknown[]) {
    if (typeof r !== "string" || r.length > LIMITS.maxRecordLength) fail("context.records");
    total += (r as string).length;
  }
  if (total > LIMITS.maxTotalChars) fail("context.records");
  const gaps = c!.gaps;
  if (gaps !== undefined && (!Array.isArray(gaps) || gaps.length > 50 || gaps.some((g) => typeof g !== "string" || g.length > 200))) {
    fail("context.gaps");
  }
  if (b.feature === "structure_note") {
    if (typeof b.note !== "string" || b.note.trim().length === 0 || b.note.length > LIMITS.maxNoteLength) fail("note");
  }
  return b as unknown as AIRequest;
}
