import { describe, expect, it } from "vitest";
import { costUSD, decide, periodKeys } from "../src/ledger";

describe("periodKeys", () => {
  it("uses Korea time for month boundaries", () => {
    // 2026-10-31 15:30 UTC = 2026-11-01 00:30 KST
    const keys = periodKeys(new Date("2026-10-31T15:30:00Z"));
    expect(keys.month).toBe("2026-11");
    expect(keys.day).toBe("2026-11-01");
    expect(keys.resetsAt).toBe("2026-11-30T15:00:00.000Z");
  });
});

describe("decide", () => {
  const base = { usedCredits: 0, monthlyCredits: 30, cost: 1, todayRequests: 0, dailyLimit: 10, todayGlobalCostUSD: 0, dailyBudgetUSD: 20 };

  it("allows within limits", () => {
    expect(decide(base)).toEqual({ ok: true });
  });

  it("blocks when credits would go over", () => {
    expect(decide({ ...base, usedCredits: 28, cost: 3 })).toEqual({ ok: false, reason: "insufficient_credits" });
    expect(decide({ ...base, usedCredits: 29, cost: 1 })).toEqual({ ok: true });
  });

  it("blocks after daily per-account limit", () => {
    expect(decide({ ...base, todayRequests: 10 })).toEqual({ ok: false, reason: "daily_limit" });
  });

  it("global budget wins over everything", () => {
    expect(decide({ ...base, todayGlobalCostUSD: 20, todayRequests: 99 })).toEqual({ ok: false, reason: "budget_exhausted" });
  });
});

describe("costUSD", () => {
  it("prices by model", () => {
    expect(costUSD("claude-opus-5-5", 6000, 800)).toBeCloseTo(0.04, 6);
    expect(costUSD("claude-haiku-5-5", 6000, 800)).toBeCloseTo(0.001, 6);
  });
});
