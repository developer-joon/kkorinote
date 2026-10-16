import { describe, expect, it } from "vitest";
import { hasEmergencySigns, outputNeedsNotice } from "../src/safety";

describe("emergency signs (FR-AI-07)", () => {
  it.each([
    "2026-10-01 08:00 증상 · 경련 1분",
    "숨을 헐떡이며 호흡곤란",
    "혈변을 봄",
    "초콜릿을 먹어버렸어요",
    "갑자기 쓰러졌다",
    "Swallowed a sock this morning",
    "seizure at night",
  ])("flags %s", (text) => {
    expect(hasEmergencySigns([text])).toBe(true);
  });

  it.each(["산책 30분 · 다 먹음", "기침 한 번", "Ate all food, walked 30 min"])("does not flag %s", (text) => {
    expect(hasEmergencySigns([text])).toBe(false);
  });
});

describe("output notice", () => {
  it("flags dose instructions and definitive diagnosis", () => {
    expect(outputNeedsNotice("체중 1kg당 5 mg/kg로 주세요")).toBe(true);
    expect(outputNeedsNotice("약 용량을 늘리세요")).toBe(true);
    expect(outputNeedsNotice("췌장염으로 진단됩니다")).toBe(true);
    expect(outputNeedsNotice("You should double the dose")).toBe(true);
    expect(outputNeedsNotice("Increase the dose tomorrow")).toBe(true);
  });

  it("does not flag neutral summaries", () => {
    expect(outputNeedsNotice("10월 3일부터 식사량이 줄었어요. 수의사와 상담해 보세요.")).toBe(false);
  });
});
