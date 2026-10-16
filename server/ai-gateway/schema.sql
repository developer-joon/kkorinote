-- 계정은 appAccountToken의 SHA-256만 저장한다(가명). 기록 원문은 저장하지 않는다.
CREATE TABLE IF NOT EXISTS requests (
  request_id TEXT PRIMARY KEY,
  account TEXT NOT NULL,
  feature TEXT NOT NULL,
  tier TEXT NOT NULL,
  model TEXT NOT NULL,
  prompt_version TEXT NOT NULL,
  credits INTEGER NOT NULL,
  input_tokens INTEGER NOT NULL DEFAULT 0,
  output_tokens INTEGER NOT NULL DEFAULT 0,
  cost_usd REAL NOT NULL DEFAULT 0,
  cached INTEGER NOT NULL DEFAULT 0,
  outcome TEXT NOT NULL,
  cache_key TEXT,
  month TEXT NOT NULL,
  day TEXT NOT NULL,
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_requests_account_month ON requests (account, month);
CREATE INDEX IF NOT EXISTS idx_requests_day ON requests (day);

-- 같은 입력의 결과를 24시간 보관(크레딧 미차감, FR-AI-10). 계정 삭제 시 함께 지운다.
CREATE TABLE IF NOT EXISTS result_cache (
  cache_key TEXT PRIMARY KEY,
  account TEXT NOT NULL,
  body TEXT NOT NULL,
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_cache_account ON result_cache (account);

-- App Store에서 확인한 구독 상태 캐시(1시간).
CREATE TABLE IF NOT EXISTS entitlements (
  account TEXT PRIMARY KEY,
  original_transaction_id TEXT NOT NULL,
  product_id TEXT NOT NULL,
  expires_at TEXT,
  status INTEGER NOT NULL,
  environment TEXT NOT NULL,
  checked_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_entitlements_original ON entitlements (original_transaction_id);

-- 익명 사용 통계: 날짜·앱 버전·이벤트별 횟수만. 사용자·기기 식별자 없음 (EVENT_TAXONOMY.md).
CREATE TABLE IF NOT EXISTS event_counts (
  day TEXT NOT NULL,
  app_version TEXT NOT NULL,
  event TEXT NOT NULL,
  count INTEGER NOT NULL,
  PRIMARY KEY (day, app_version, event)
);
