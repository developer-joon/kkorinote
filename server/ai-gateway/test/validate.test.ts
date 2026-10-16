import { describe, expect, it } from "vitest";
import { parseRequest } from "../src/validate";
import { HttpError } from "../src/types";

const valid = {
  feature: "period_summary", tier: "standard", locale: "ko",
  requestId: "6f1c2b9e-1d2a-4c55-9e1f-2b3c4d5e6f70", transactionId: "2000000123456789",
  context: { species: "강아지", periodStart: "2026-09-01", periodEnd: "2026-09-30", records: ["2026-09-01 08:00 식사 · 사료"] },
};

function code(fn: () => unknown): string | undefined {
  try { fn(); } catch (e) { return e instanceof HttpError ? (e.extra.field as string) : "other"; }
  return undefined;
}

describe("parseRequest", () => {
  it("accepts a valid request", () => {
    expect(parseRequest(valid).feature).toBe("period_summary");
  });

  it("rejects unknown feature and bad ids", () => {
    expect(code(() => parseRequest({ ...valid, feature: "diagnose" }))).toBe("feature");
    expect(code(() => parseRequest({ ...valid, requestId: "x" }))).toBe("requestId");
    expect(code(() => parseRequest({ ...valid, transactionId: "abc" }))).toBe("transactionId");
  });

  it("caps record count, length, and total size", () => {
    const many = Array.from({ length: 401 }, () => "a");
    expect(code(() => parseRequest({ ...valid, context: { ...valid.context, records: many } }))).toBe("context.records");
    expect(code(() => parseRequest({ ...valid, context: { ...valid.context, records: ["a".repeat(301)] } }))).toBe("context.records");
    const big = Array.from({ length: 200 }, () => "a".repeat(250));
    expect(code(() => parseRequest({ ...valid, context: { ...valid.context, records: big } }))).toBe("context.records");
  });

  it("requires a note for structure_note", () => {
    expect(code(() => parseRequest({ ...valid, feature: "structure_note" }))).toBe("note");
    expect(parseRequest({ ...valid, feature: "structure_note", note: "아침에 사료 다 먹음" }).note).toBeDefined();
  });
});
