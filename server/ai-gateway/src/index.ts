import { runModel } from "./ai";
import { fetchSubscription, isActivePro } from "./appstore";
import { costUSD, decide, Ledger, monthlyCredits, periodKeys, sha256Hex } from "./ledger";
import { PROMPT_VERSION } from "./prompts";
import { parseEvents } from "./events";
import { hasEmergencySigns, outputNeedsNotice } from "./safety";
import { type AIRequest, CREDITS, type Env, HttpError } from "./types";
import { parseRequest } from "./validate";

/**
 * 꼬리노트 AI 게이트웨이 (ADR-0005).
 * - POST /v1/ai          AI 기능 호출 (Pro, 크레딧 차감)
 * - GET  /v1/credits     남은 크레딧
 * - DELETE /v1/account   서버에 남은 사용 기록 삭제 (전체 데이터 삭제)
 * - GET  /v1/admin/usage 운영 대시보드용 집계 (ADMIN_TOKEN)
 * - POST /v1/events      익명 사용 통계(이벤트별 하루 횟수, 식별자 없음)
 * - GET  /v1/config      앱 원격 설정(광고·AI 켜기/끄기). 인증 없음, 개인정보 없음
 * 인증: Authorization: Bearer <appAccountToken>. 계정은 토큰의 SHA-256으로만 저장한다.
 */
export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    try {
      return await route(request, env);
    } catch (error) {
      if (error instanceof HttpError) return json({ error: error.code, ...error.extra }, error.status);
      // 요청 본문(건강 기록)은 로그에 남기지 않는다.
      console.error("unhandled", error instanceof Error ? error.name : "unknown");
      return json({ error: "internal" }, 500);
    }
  },

  async scheduled(_event: ScheduledController, env: Env): Promise<void> {
    await new Ledger(env.DB).purgeCache();
  },
} satisfies ExportedHandler<Env>;

async function route(request: Request, env: Env): Promise<Response> {
  const url = new URL(request.url);
  if (url.pathname === "/v1/admin/usage" && request.method === "GET") return adminUsage(request, env);
  if (url.pathname === "/v1/config" && request.method === "GET") {
    return json({ ads: env.ADS_ENABLED !== "false", ai: env.AI_ENABLED === "true" });
  }
  if (url.pathname === "/v1/events" && request.method === "POST") {
    const batch = parseEvents(await request.json().catch(() => null));
    if (batch.counts.length) {
      await env.DB.batch(batch.counts.map(([event, count]) => env.DB.prepare(
        "INSERT INTO event_counts (day, app_version, event, count) VALUES (?, ?, ?, ?) ON CONFLICT (day, app_version, event) DO UPDATE SET count = count + excluded.count",
      ).bind(batch.day, batch.appVersion, event, count)));
    }
    return new Response(null, { status: 204 });
  }
  const token = accountToken(request);
  const account = await sha256Hex(token.toLowerCase());
  const ledger = new Ledger(env.DB);
  if (url.pathname === "/v1/account" && request.method === "DELETE") {
    await ledger.deleteAccount(account);
    return new Response(null, { status: 204 });
  }
  if (url.pathname === "/v1/credits" && request.method === "GET") {
    const { month, resetsAt } = periodKeys();
    const used = await ledger.usedCredits(account, month);
    return json({ remaining: Math.max(monthlyCredits(env) - used, 0), monthly: monthlyCredits(env), resetsAt, enabled: env.AI_ENABLED === "true" });
  }
  if (url.pathname === "/v1/ai" && request.method === "POST") {
    const body = parseRequest(await request.json().catch(() => null));
    return handleAI(body, token, account, env, ledger);
  }
  throw new HttpError(404, "not_found");
}

async function handleAI(req: AIRequest, token: string, account: string, env: Env, ledger: Ledger): Promise<Response> {
  // 원격 차단 (FR-AI-09): 앱은 기본 요약으로 대체한다.
  if (env.AI_ENABLED !== "true") throw new HttpError(503, "disabled");
  await requirePro(env, token, account, req.transactionId);

  const model = req.tier === "advanced" ? env.MODEL_ADVANCED : env.MODEL_STANDARD;
  const credits = CREDITS[req.tier];
  const { month, day, resetsAt } = periodKeys();
  const monthly = monthlyCredits(env);
  const cacheKey = await sha256Hex(JSON.stringify([req.feature, req.tier, req.locale, model, PROMPT_VERSION, req.context, req.note ?? ""]));
  const safetyNotice = hasEmergencySigns([...req.context.records, req.note ?? ""]);

  // 같은 요청 재시도(네트워크 재전송) → 같은 결과, 추가 차감 없음.
  const previous = await ledger.previous(req.requestId, account);
  const reuse = previous?.cache_key ? await ledger.cached(previous.cache_key, account) : null;
  const cachedBody = reuse ?? (await ledger.cached(cacheKey, account));
  const used = await ledger.usedCredits(account, month);
  if (cachedBody) {
    if (!previous) {
      await ledger.record({ requestId: req.requestId, account, feature: req.feature, tier: req.tier, model, promptVersion: PROMPT_VERSION,
        credits: 0, inputTokens: 0, outputTokens: 0, costUSD: 0, cached: true, outcome: "ok", cacheKey, body: null });
    }
    return json({ ...JSON.parse(cachedBody), cached: true, creditsRemaining: Math.max(monthly - used, 0), creditsResetAt: resetsAt });
  }

  const decision = decide({
    usedCredits: used, monthlyCredits: monthly, cost: credits,
    todayRequests: await ledger.todayRequests(account, day), dailyLimit: Number(env.DAILY_REQUEST_LIMIT) || 10,
    todayGlobalCostUSD: await ledger.todayGlobalCost(day), dailyBudgetUSD: Number(env.DAILY_BUDGET_USD) || 20,
  });
  if (!decision.ok) throw new HttpError(decision.reason === "budget_exhausted" ? 503 : 429, decision.reason, { resetsAt });

  let result;
  try {
    result = await runModel(env, req, model);
  } catch (error) {
    await ledger.record({ requestId: req.requestId, account, feature: req.feature, tier: req.tier, model, promptVersion: PROMPT_VERSION,
      credits: 0, inputTokens: 0, outputTokens: 0, costUSD: 0, cached: false,
      outcome: error instanceof HttpError ? error.code : "error", cacheKey: null, body: null });
    throw error;
  }
  const responseBody = {
    text: result.text,
    candidates: result.candidates,
    model: result.model,
    promptVersion: PROMPT_VERSION,
    safetyNotice: safetyNotice || outputNeedsNotice(result.text),
  };
  const serialized = JSON.stringify(responseBody);
  await ledger.record({ requestId: req.requestId, account, feature: req.feature, tier: req.tier, model: result.model, promptVersion: PROMPT_VERSION,
    credits, inputTokens: result.inputTokens, outputTokens: result.outputTokens,
    costUSD: costUSD(result.model, result.inputTokens, result.outputTokens), cached: false, outcome: "ok", cacheKey, body: serialized });
  return json({ ...responseBody, cached: false, creditsRemaining: Math.max(monthly - used - credits, 0), creditsResetAt: resetsAt });
}

/** 1시간 캐시한 구독 상태, 없거나 만료면 App Store에 다시 묻는다. */
async function requirePro(env: Env, token: string, account: string, transactionId: string): Promise<void> {
  const row = await env.DB.prepare("SELECT product_id, status, checked_at FROM entitlements WHERE account = ?").bind(account)
    .first<{ product_id: string; status: number; checked_at: string }>();
  if (row && Date.now() - Date.parse(row.checked_at) < 3600_000 && (row.status === 1 || row.status === 4)) return;
  const sub = await fetchSubscription(env, transactionId);
  await env.DB.prepare(
    "INSERT OR REPLACE INTO entitlements (account, original_transaction_id, product_id, expires_at, status, environment, checked_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
  ).bind(account, sub.originalTransactionId, sub.productId, sub.expiresAt, sub.status, sub.environment, new Date().toISOString()).run();
  if (!isActivePro(sub, env, token)) throw new HttpError(403, "not_entitled");
}

/** 운영 대시보드 (사용자별 원가·사용량, AI_POLICY.md 운영 지표). 개인 식별 정보는 없다. */
async function adminUsage(request: Request, env: Env): Promise<Response> {
  if (!env.ADMIN_TOKEN || bearer(request) !== env.ADMIN_TOKEN) throw new HttpError(401, "unauthorized");
  const { month } = periodKeys();
  const daily = await env.DB.prepare(
    `SELECT day, COUNT(*) AS calls, SUM(cached) AS cached_calls, SUM(CASE WHEN outcome = 'ok' THEN 0 ELSE 1 END) AS failures,
     ROUND(SUM(cost_usd), 4) AS cost_usd, COUNT(DISTINCT account) AS accounts FROM requests WHERE month = ? GROUP BY day ORDER BY day`,
  ).bind(month).all();
  const byFeature = await env.DB.prepare(
    `SELECT feature, model, COUNT(*) AS calls, ROUND(AVG(cost_usd), 5) AS avg_cost_usd, ROUND(SUM(cost_usd), 4) AS cost_usd
     FROM requests WHERE month = ? AND cached = 0 AND outcome = 'ok' GROUP BY feature, model`,
  ).bind(month).all();
  const perAccount = await env.DB.prepare(
    `SELECT ROUND(AVG(c), 5) AS avg_cost_per_account_usd, ROUND(MAX(c), 5) AS max_cost_per_account_usd,
     ROUND(AVG(credits), 2) AS avg_credits_used FROM (SELECT account, SUM(cost_usd) AS c, SUM(credits) AS credits FROM requests WHERE month = ? GROUP BY account)`,
  ).bind(month).first();
  const events = await env.DB.prepare(
    "SELECT event, SUM(count) AS count FROM event_counts WHERE day LIKE ? GROUP BY event ORDER BY event",
  ).bind(`${month}%`).all();
  return json({ month, daily: daily.results, byFeature: byFeature.results, perAccount, events: events.results });
}

function bearer(request: Request): string {
  const value = request.headers.get("Authorization") ?? "";
  const token = value.startsWith("Bearer ") ? value.slice(7).trim() : "";
  if (!token) throw new HttpError(401, "unauthorized");
  return token;
}

/** 앱 계정 토큰은 UUID다. */
function accountToken(request: Request): string {
  const token = bearer(request);
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(token)) throw new HttpError(401, "unauthorized");
  return token;
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" } });
}
