import type { Env } from "./types";
import { HttpError } from "./types";

/**
 * App Store Server API(구독 상태 조회)로 구독을 확인한다 (MONETIZATION §3).
 * 앱이 보낸 값은 믿지 않고, Apple에서 TLS로 직접 받은 상태만 근거로 삼는다.
 * 상태 1(활성)과 4(청구 유예 기간)를 Pro로 본다. TestFlight·심사 빌드는 샌드박스이므로 운영에서 404면 샌드박스를 조회한다.
 */
export interface VerifiedSubscription {
  originalTransactionId: string;
  productId: string;
  expiresAt: string | null;
  /** App Store 구독 상태: 1 활성, 2 만료, 3 청구 재시도, 4 유예 기간, 5 환불·취소. */
  status: number;
  appAccountToken: string | null;
  bundleId: string;
  environment: "Production" | "Sandbox";
}

const HOSTS = {
  Production: "https://api.storekit.itunes.apple.com",
  Sandbox: "https://api.storekit-sandbox.itunes.apple.com",
} as const;

interface StatusResponse {
  bundleId: string;
  data: { lastTransactions: { originalTransactionId: string; status: number; signedTransactionInfo: string }[] }[];
}

export async function fetchSubscription(env: Env, transactionId: string, fetcher: typeof fetch = fetch): Promise<VerifiedSubscription> {
  const token = await appStoreJWT(env);
  for (const environment of ["Production", "Sandbox"] as const) {
    const response = await fetcher(`${HOSTS[environment]}/inApps/v1/subscriptions/${encodeURIComponent(transactionId)}`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    if (response.status === 404) continue;
    if (!response.ok) throw new HttpError(502, "appstore_unavailable");
    const body = (await response.json()) as StatusResponse;
    const latest = body.data.flatMap((group) => group.lastTransactions)
      .map((item) => ({ item, payload: decodeJWSPayload(item.signedTransactionInfo) }))
      .sort((a, b) => Number(b.payload.expiresDate ?? 0) - Number(a.payload.expiresDate ?? 0))[0];
    if (!latest) break;
    const p = latest.payload;
    return {
      originalTransactionId: String(latest.item.originalTransactionId),
      productId: String(p.productId),
      expiresAt: typeof p.expiresDate === "number" ? new Date(p.expiresDate).toISOString() : null,
      status: latest.item.status,
      appAccountToken: typeof p.appAccountToken === "string" ? p.appAccountToken.toLowerCase() : null,
      bundleId: String(p.bundleId ?? body.bundleId),
      environment,
    };
  }
  throw new HttpError(403, "not_entitled");
}

/** 직접 받은 응답의 서명 페이로드만 읽는다(전송 구간이 Apple TLS라 출처가 보장됨). */
export function decodeJWSPayload(jws: string): Record<string, unknown> {
  const part = jws.split(".")[1];
  if (!part) throw new HttpError(502, "appstore_malformed");
  return JSON.parse(new TextDecoder().decode(base64UrlDecode(part)));
}

async function appStoreJWT(env: Env): Promise<string> {
  const header = { alg: "ES256", kid: env.APPSTORE_KEY_ID, typ: "JWT" };
  const now = Math.floor(Date.now() / 1000);
  const bundleId = env.ALLOWED_BUNDLE_IDS.split(",")[0]!.trim();
  const claims = { iss: env.APPSTORE_ISSUER_ID, iat: now, exp: now + 15 * 60, aud: "appstoreconnect-v1", bid: bundleId };
  const signingInput = `${base64UrlEncodeJSON(header)}.${base64UrlEncodeJSON(claims)}`;
  const key = await crypto.subtle.importKey("pkcs8", pemToDer(env.APPSTORE_PRIVATE_KEY), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const signature = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(signingInput));
  return `${signingInput}.${base64UrlEncode(new Uint8Array(signature))}`;
}

function pemToDer(pem: string): ArrayBuffer {
  const base64 = pem.replace(/-----(BEGIN|END) PRIVATE KEY-----/g, "").replace(/\s+/g, "");
  const bytes = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
  return bytes.buffer;
}

function base64UrlEncodeJSON(value: unknown): string {
  return base64UrlEncode(new TextEncoder().encode(JSON.stringify(value)));
}

export function base64UrlEncode(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

export function base64UrlDecode(value: string): Uint8Array {
  const base64 = value.replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(value.length / 4) * 4, "=");
  return Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
}

/** 이 거래가 지금 이 계정의 Pro 권한인가. */
export function isActivePro(sub: VerifiedSubscription, env: Env, accountToken: string): boolean {
  const products = env.PRO_PRODUCT_IDS.split(",").map((s) => s.trim());
  const bundles = env.ALLOWED_BUNDLE_IDS.split(",").map((s) => s.trim());
  return (
    products.includes(sub.productId) &&
    bundles.includes(sub.bundleId) &&
    sub.appAccountToken === accountToken.toLowerCase() &&
    (sub.status === 1 || sub.status === 4)
  );
}
