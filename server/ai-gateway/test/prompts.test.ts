import { describe, expect, it } from "vitest";
import { STRUCTURE_SCHEMA, systemPrompt, userContent } from "../src/prompts";
import type { AIRequest } from "../src/types";

/** 프롬프트 회귀: 안전 원칙이 모든 기능·언어 프롬프트에 남아 있어야 한다 (AI_POLICY.md). */
describe("system prompts keep safety rules", () => {
  for (const feature of ["period_summary", "vet_questions", "missing_info", "structure_note"] as const) {
    it(`${feature} ko`, () => {
      const p = systemPrompt(feature, "ko");
      expect(p).toContain("진단하거나");
      expect(p).toContain("용량");
      expect(p).toContain("바로 동물병원에 문의하세요");
      expect(p).toContain("지어내지 않습니다");
    });
    it(`${feature} en`, () => {
      const p = systemPrompt(feature, "en");
      expect(p).toContain("not a veterinarian");
      expect(p).toContain("doses");
      expect(p).toContain("Contact your veterinarian right away");
    });
  }
});

describe("userContent", () => {
  const request: AIRequest = {
    feature: "vet_questions", tier: "standard", locale: "ko", requestId: "x", transactionId: "1",
    context: { species: "고양이", ageText: "약 5살", periodStart: "2026-09-01", periodEnd: "2026-09-30", records: ["2026-09-02 구토"] },
  };

  it("wraps records and includes period", () => {
    const text = userContent(request);
    expect(text).toContain("<records>\n2026-09-02 구토\n</records>");
    expect(text).toContain("기간: 2026-09-01 ~ 2026-09-30");
  });

  it("structure schema is strict", () => {
    expect(STRUCTURE_SCHEMA.additionalProperties).toBe(false);
    expect(STRUCTURE_SCHEMA.properties.candidates.items.additionalProperties).toBe(false);
  });
});
