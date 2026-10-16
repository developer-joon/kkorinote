import { describe, expect, it } from "vitest";
import { base64UrlEncode, fetchSubscription, isActivePro } from "../src/appstore";
import type { Env } from "../src/types";

async function testEnv(): Promise<Env> {
  const pair = (await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"])) as CryptoKeyPair;
  const pkcs8 = new Uint8Array((await crypto.subtle.exportKey("pkcs8", pair.privateKey)) as ArrayBuffer);
  const pem = `-----BEGIN PRIVATE KEY-----\n${btoa(String.fromCharCode(...pkcs8))}\n-----END PRIVATE KEY-----`;
  return {
    APPSTORE_PRIVATE_KEY: pem, APPSTORE_ISSUER_ID: "issuer", APPSTORE_KEY_ID: "KEY",
    ALLOWED_BUNDLE_IDS: "ai.breadlab.kkorinote", PRO_PRODUCT_IDS: "ai.breadlab.kkorinote.pro.monthly,ai.breadlab.kkorinote.pro.yearly",
  } as Env;
}

function signed(payload: object): string {
  const enc = (v: object) => base64UrlEncode(new TextEncoder().encode(JSON.stringify(v)));
  return `${enc({ alg: "ES256" })}.${enc(payload)}.sig`;
}

const token = "6F1C2B9E-1D2A-4C55-9E1F-2B3C4D5E6F70";

describe("fetchSubscription", () => {
  it("falls back to sandbox on 404 and picks the latest transaction", async () => {
    const env = await testEnv();
    const calls: string[] = [];
    const fetcher = (async (url: string, init?: RequestInit) => {
      calls.push(url);
      expect(String((init?.headers as Record<string, string>).Authorization)).toMatch(/^Bearer .+\..+\..+$/);
      if (url.startsWith("https://api.storekit.itunes")) return new Response("", { status: 404 });
      return Response.json({
        bundleId: "ai.breadlab.kkorinote",
        data: [{ lastTransactions: [
          { originalTransactionId: "100", status: 2, signedTransactionInfo: signed({ productId: "ai.breadlab.kkorinote.pro.monthly", expiresDate: 1, bundleId: "ai.breadlab.kkorinote", appAccountToken: token }) },
          { originalTransactionId: "100", status: 4, signedTransactionInfo: signed({ productId: "ai.breadlab.kkorinote.pro.yearly", expiresDate: 2, bundleId: "ai.breadlab.kkorinote", appAccountToken: token }) },
        ] }],
      });
    }) as typeof fetch;
    const sub = await fetchSubscription(env, "200", fetcher);
    expect(calls).toHaveLength(2);
    expect(sub.environment).toBe("Sandbox");
    expect(sub.status).toBe(4);
    expect(sub.productId).toBe("ai.breadlab.kkorinote.pro.yearly");
    expect(isActivePro(sub, env, token.toLowerCase())).toBe(true);
  });
});

describe("isActivePro", () => {
  const base = { originalTransactionId: "1", productId: "ai.breadlab.kkorinote.pro.monthly", expiresAt: null, status: 1,
    appAccountToken: token.toLowerCase(), bundleId: "ai.breadlab.kkorinote", environment: "Production" as const };

  it("requires matching account token, product, bundle, and active or grace status", async () => {
    const env = await testEnv();
    expect(isActivePro(base, env, token)).toBe(true);
    expect(isActivePro({ ...base, status: 2 }, env, token)).toBe(false);
    expect(isActivePro({ ...base, status: 5 }, env, token)).toBe(false);
    expect(isActivePro(base, env, "00000000-0000-0000-0000-000000000000")).toBe(false);
    expect(isActivePro({ ...base, productId: "other" }, env, token)).toBe(false);
    expect(isActivePro({ ...base, bundleId: "evil.app" }, env, token)).toBe(false);
  });
});
