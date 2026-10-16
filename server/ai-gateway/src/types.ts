export type Feature = "period_summary" | "vet_questions" | "missing_info" | "structure_note";
export type Tier = "standard" | "advanced";
export type Locale = "ko" | "en";

export const FEATURES: readonly Feature[] = ["period_summary", "vet_questions", "missing_info", "structure_note"];
export const CREDITS: Record<Tier, number> = { standard: 1, advanced: 3 };

/** 앱이 보내는 요청. 기록은 앱에서 가명화된 한 줄 텍스트다(이름·작성자·식별번호 없음). */
export interface AIRequest {
  feature: Feature;
  tier: Tier;
  locale: Locale;
  requestId: string;
  transactionId: string;
  context: {
    species: string;
    ageText?: string;
    weightText?: string;
    periodStart: string;
    periodEnd: string;
    records: string[];
    gaps?: string[];
  };
  note?: string;
}

export interface Env {
  DB: D1Database;
  ANTHROPIC_API_KEY: string;
  APPSTORE_PRIVATE_KEY: string;
  ADMIN_TOKEN: string;
  AI_ENABLED: string;
  ADS_ENABLED: string;
  MODEL_STANDARD: string;
  MODEL_ADVANCED: string;
  MONTHLY_CREDITS: string;
  DAILY_REQUEST_LIMIT: string;
  DAILY_BUDGET_USD: string;
  ALLOWED_BUNDLE_IDS: string;
  PRO_PRODUCT_IDS: string;
  APPSTORE_ISSUER_ID: string;
  APPSTORE_KEY_ID: string;
}

export const LIMITS = {
  maxRecords: 400,
  maxRecordLength: 300,
  maxTotalChars: 40_000,
  maxNoteLength: 5_000,
  maxOutputTokens: 2_000,
} as const;

export class HttpError extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
    readonly extra: Record<string, unknown> = {},
  ) {
    super(code);
  }
}
