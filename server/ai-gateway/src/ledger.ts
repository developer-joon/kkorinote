import type { Env } from "./types";

/** 한국 시간 기준 월·일 키. 크레딧은 매월 1일 00:00(KST)에 다시 채워진다. */
export function periodKeys(now = new Date()): { month: string; day: string; resetsAt: string } {
  const kst = new Date(now.getTime() + 9 * 3600_000);
  const y = kst.getUTCFullYear();
  const m = kst.getUTCMonth();
  const month = `${y}-${String(m + 1).padStart(2, "0")}`;
  const day = `${month}-${String(kst.getUTCDate()).padStart(2, "0")}`;
  const resetsAt = new Date(Date.UTC(y, m + 1, 1) - 9 * 3600_000).toISOString();
  return { month, day, resetsAt };
}

/** USD per 1M tokens (input, output). claude-api 스킬 가격표(2026-10-06 캐시) 기준. 모델을 바꾸면 함께 갱신한다. */
export const PRICES: Record<string, [number, number]> = {
  "claude-opus-5-5": [4, 20],
  "claude-sonnet-5-5": [2, 10],
  "claude-haiku-5-5": [0.1, 0.5],
};

export function costUSD(model: string, inputTokens: number, outputTokens: number): number {
  const [input, output] = PRICES[model] ?? [4, 20];
  return (inputTokens * input + outputTokens * output) / 1_000_000;
}

export type CreditDecision =
  | { ok: true }
  | { ok: false; reason: "insufficient_credits" | "daily_limit" | "budget_exhausted" };

export function decide(args: {
  usedCredits: number; monthlyCredits: number; cost: number;
  todayRequests: number; dailyLimit: number;
  todayGlobalCostUSD: number; dailyBudgetUSD: number;
}): CreditDecision {
  if (args.todayGlobalCostUSD >= args.dailyBudgetUSD) return { ok: false, reason: "budget_exhausted" };
  if (args.todayRequests >= args.dailyLimit) return { ok: false, reason: "daily_limit" };
  if (args.usedCredits + args.cost > args.monthlyCredits) return { ok: false, reason: "insufficient_credits" };
  return { ok: true };
}

export async function sha256Hex(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export class Ledger {
  constructor(private readonly db: D1Database) {}

  async usedCredits(account: string, month: string): Promise<number> {
    const row = await this.db.prepare(
      "SELECT COALESCE(SUM(credits), 0) AS used FROM requests WHERE account = ? AND month = ? AND outcome = 'ok' AND cached = 0",
    ).bind(account, month).first<{ used: number }>();
    return row?.used ?? 0;
  }

  async todayRequests(account: string, day: string): Promise<number> {
    const row = await this.db.prepare(
      "SELECT COUNT(*) AS n FROM requests WHERE account = ? AND day = ? AND outcome = 'ok' AND cached = 0",
    ).bind(account, day).first<{ n: number }>();
    return row?.n ?? 0;
  }

  async todayGlobalCost(day: string): Promise<number> {
    const row = await this.db.prepare("SELECT COALESCE(SUM(cost_usd), 0) AS cost FROM requests WHERE day = ?").bind(day).first<{ cost: number }>();
    return row?.cost ?? 0;
  }

  async previous(requestId: string, account: string): Promise<{ outcome: string; cache_key: string | null } | null> {
    return this.db.prepare("SELECT outcome, cache_key FROM requests WHERE request_id = ? AND account = ?")
      .bind(requestId, account).first();
  }

  async cached(cacheKey: string, account: string): Promise<string | null> {
    const cutoff = new Date(Date.now() - 24 * 3600_000).toISOString();
    const row = await this.db.prepare("SELECT body FROM result_cache WHERE cache_key = ? AND account = ? AND created_at > ?")
      .bind(cacheKey, account, cutoff).first<{ body: string }>();
    return row?.body ?? null;
  }

  async record(entry: {
    requestId: string; account: string; feature: string; tier: string; model: string; promptVersion: string;
    credits: number; inputTokens: number; outputTokens: number; costUSD: number; cached: boolean; outcome: string;
    cacheKey: string | null; body: string | null;
  }): Promise<void> {
    const now = new Date();
    const { month, day } = periodKeys(now);
    const statements = [
      this.db.prepare(
        `INSERT OR IGNORE INTO requests (request_id, account, feature, tier, model, prompt_version, credits, input_tokens, output_tokens,
         cost_usd, cached, outcome, cache_key, month, day, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      ).bind(entry.requestId, entry.account, entry.feature, entry.tier, entry.model, entry.promptVersion, entry.credits,
        entry.inputTokens, entry.outputTokens, entry.costUSD, entry.cached ? 1 : 0, entry.outcome, entry.cacheKey, month, day, now.toISOString()),
    ];
    if (entry.body && entry.cacheKey && !entry.cached) {
      statements.push(this.db.prepare("INSERT OR REPLACE INTO result_cache (cache_key, account, body, created_at) VALUES (?, ?, ?, ?)")
        .bind(entry.cacheKey, entry.account, entry.body, now.toISOString()));
    }
    await this.db.batch(statements);
  }

  /** 계정 삭제 (FR-SET-06): 사용 원장·캐시·구독 캐시를 모두 지운다. */
  async deleteAccount(account: string): Promise<void> {
    await this.db.batch([
      this.db.prepare("DELETE FROM requests WHERE account = ?").bind(account),
      this.db.prepare("DELETE FROM result_cache WHERE account = ?").bind(account),
      this.db.prepare("DELETE FROM entitlements WHERE account = ?").bind(account),
    ]);
  }

  /** 오래된 캐시 정리(크론). */
  async purgeCache(): Promise<void> {
    const cutoff = new Date(Date.now() - 24 * 3600_000).toISOString();
    await this.db.prepare("DELETE FROM result_cache WHERE created_at < ?").bind(cutoff).run();
  }
}

export function monthlyCredits(env: Env): number {
  return Number(env.MONTHLY_CREDITS) || 30;
}
