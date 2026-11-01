# 운영 런북 (RUNBOOK)

- 대상: 출시·배포·운영 담당자
- 기준: 2026-11-01 코드. 체크 항목만 보려면 [RELEASE_CHECKLIST](RELEASE_CHECKLIST.md), 코드 구조는 [개발자 가이드](../guide/DEVELOPER_GUIDE.md).
- 검사: `python3 docs/tools/check_docs.py` 가 이 문서의 파일 경로·설정 이름을 코드와 대조한다.
- 표기: **완료 확인** = 다음 단계로 넘어가기 전에 눈으로 확인할 것. 명령은 레포 루트 기준.

## 0. 계정과 비밀값

| 계정 | 쓰는 곳 | 비고 |
|---|---|---|
| Apple Developer (팀 `47F23TM75F`) | 서명, App ID, iCloud 컨테이너, 푸시 | 계정 소유자만 계약 동의 가능 |
| App Store Connect | 앱 레코드, 구독 상품, TestFlight, App Store Server API 키 | |
| Cloudflare | AI 게이트웨이(Workers), D1 데이터베이스 | |
| Anthropic | AI 모델 호출 API 키 | 데이터 보관·학습 미사용 조건을 계약·설정에서 확인 |
| Google AdMob (선택) | 배너 광고 | 광고를 빼면 필요 없음 |
| 도메인·웹 호스팅 | 개인정보처리방침·이용약관·지원 페이지 (`AppLinks`) | |

| 비밀값 | 어디에 넣나 | 어디에 보관하나 | 교체 방법 |
|---|---|---|---|
| Anthropic API 키 | 게이트웨이 비밀 `ANTHROPIC_API_KEY` | 비밀번호 관리자 | §3.6 |
| App Store Server API 키(.p8) | 게이트웨이 비밀 `APPSTORE_PRIVATE_KEY` (파일 내용 전체) | 비밀번호 관리자. .p8은 한 번만 내려받을 수 있다 | §3.6 |
| App Store Server API 키 ID·발급자 ID | `server/ai-gateway/wrangler.toml` 의 `APPSTORE_KEY_ID`, `APPSTORE_ISSUER_ID` | 레포(비밀 아님) | 새 키와 함께 바꾸고 배포 |
| 관리자 토큰 | 게이트웨이 비밀 `ADMIN_TOKEN` | 비밀번호 관리자 | §3.6 |

비밀값은 레포·채팅·이슈에 붙여 넣지 않는다. 앱 바이너리에는 비밀값이 없다(게이트웨이 URL만 들어간다).

## 1. 최초 설정 (한 번)

순서가 중요하다. 앞 단계의 결과(ID, URL)를 뒤 단계에서 쓴다.

### 1.1 서명과 식별자 (Xcode)

1. Xcode에서 `KkoriNote.xcodeproj` 를 열고 Signing & Capabilities에서 팀 `47F23TM75F`, 자동 서명을 켠다.
2. 앱·위젯 타깃을 Debug·Release로 한 번씩 빌드하면 Xcode가 App ID를 만든다:
   - 앱: `ai.breadlab.kkorinote` (Release), `ai.breadlab.kkorinote.dev` (Debug)
   - 위젯: 각 ID 뒤에 `.widgets`
3. 기능(Capabilities) 승인: iCloud(CloudKit, 컨테이너 `iCloud.ai.breadlab.kkorinote`), App Group(`group.ai.breadlab.kkorinote`), Push Notifications, Time Sensitive Notifications, Background Modes(fetch, remote-notification).
   - 값은 빌드 설정 `KKORI_CLOUDKIT_CONTAINER`, `KKORI_APP_GROUP` 에서 온다(`Config/KkoriNote.entitlements`).

**완료 확인:** 실기기에서 앱이 실행되고, 설정 > 데이터 > 저장 위치가 "이 기기 + iCloud"로 보인다.

### 1.2 CloudKit 스키마

Core Data 모델(`KkoriKit/Sources/KkoriPersistence/Model/ManagedModel.swift`)은 Debug 빌드로 실행할 때 CloudKit **Development** 환경에 스키마를 만든다.

1. Debug 빌드로 실기기 2대(서로 다른 iCloud 계정)에서 [TEST_PLAN](../testing/TEST_PLAN.md) P0의 6번(공유)·8번(오프라인)을 돈다. 모든 엔터티가 한 번씩 저장되도록 반려동물·기록·약·투약·예약·병원·첨부·태그·자유 일정을 만든다.
2. CloudKit Dashboard > 컨테이너 `iCloud.ai.breadlab.kkorinote` > Schema에서 레코드 타입 `CD_CDPet`, `CD_CDEntry` 등 11개가 있는지 본다.
3. **Deploy Schema Changes** 로 Production에 배포한다.

**완료 확인:** Production 스키마에 Development와 같은 레코드 타입이 있다. 이후 스키마는 추가만 가능하다(삭제·이름 변경 불가).

### 1.3 App Store Connect

1. 앱 레코드: 이름 꼬리노트 / KkoriNote, Bundle ID `ai.breadlab.kkorinote`, SKU.
2. 유료 앱 계약·세금·은행 정보. Small Business Program 신청.
3. 구독 그룹 "Pro"에 상품 2개. ID는 코드와 같아야 한다(`server/ai-gateway/wrangler.toml` 의 `PRO_PRODUCT_IDS`, `Config/KkoriNote.storekit`):
   - `ai.breadlab.kkorinote.pro.monthly` 월 ₩3,900
   - `ai.breadlab.kkorinote.pro.yearly` 연 ₩29,000, 첫 구독 7일 무료 체험
4. 청구 유예 기간 켜기, 가족 공유 끄기.
5. 사용자 및 액세스 > 통합 > App Store Connect API에서 **In-App Purchase** 키를 만든다. 키 ID, 발급자 ID, .p8 파일을 보관한다(§0).

**완료 확인:** 두 상품이 "제출 준비 완료" 상태, .p8 파일을 비밀번호 관리자에 보관함.

### 1.4 AI 게이트웨이 배포

```bash
cd server/ai-gateway
npm ci && npm install-scripts approve wrangler   # wrangler 바이너리 설치 허용
npx wrangler login
npx wrangler d1 create kkorinote-ai              # 출력된 database_id를 wrangler.toml [[d1_databases]]에
npm run db:migrate                               # = wrangler d1 execute kkorinote-ai --remote --file=schema.sql
npx wrangler secret put ANTHROPIC_API_KEY
npx wrangler secret put APPSTORE_PRIVATE_KEY     # .p8 파일 내용 전체(BEGIN/END 줄 포함)
npx wrangler secret put ADMIN_TOKEN              # 충분히 긴 무작위 문자열
```

`server/ai-gateway/wrangler.toml` 에서 바꿀 값:

| 이름 | 값 |
|---|---|
| `database_id` | `d1 create` 출력 |
| `APPSTORE_ISSUER_ID`, `APPSTORE_KEY_ID` | §1.3-5 |
| `MODEL_STANDARD`, `MODEL_ADVANCED` | 결정 필요(§5). 현재 둘 다 `claude-opus-5-5` |
| `ALLOWED_BUNDLE_IDS` | 기본 `ai.breadlab.kkorinote`. Debug 빌드로 구독을 시험하려면 §5 참고 |
| `MONTHLY_CREDITS`, `DAILY_REQUEST_LIMIT`, `DAILY_BUDGET_USD` | 기본 30회 / 10회 / $20 |

```bash
npm test && npm run typecheck
npm run deploy                                   # 출력된 https://kkorinote-ai-gateway.<계정>.workers.dev 를 기록
curl https://<게이트웨이 주소>/v1/config          # {"ads":true,"ai":true}
curl -H "Authorization: Bearer <ADMIN_TOKEN>" https://<게이트웨이 주소>/v1/admin/usage
```

**완료 확인:** `/v1/config` 가 JSON을 돌려주고, `/v1/admin/usage` 가 401이 아닌 집계(처음엔 빈 목록)를 돌려준다.

### 1.5 앱에 게이트웨이 연결

1. Xcode 빌드 설정(앱 타깃, Debug·Release) `KKORI_AI_GATEWAY_URL` 에 §1.4의 주소를 넣는다. 경로 없이 호스트까지만(`https://...workers.dev`). 앱이 뒤에 `v1/ai`, `v1/credits`, `v1/config`, `v1/events`, `v1/account` 를 붙인다.
2. 비어 있으면 앱은 AI 메뉴를 숨기고 원격 설정·통계 전송도 하지 않는다.

**완료 확인:** Pro(샌드박스) 계정으로 리포트 > AI 기간 요약이 결과를 돌려준다.

### 1.6 광고 (선택)

광고를 쓰지 않으면 이 절을 건너뛴다. 앱의 광고 자리(`AdBanner`)는 SDK가 없으면 접혀서 아무것도 보이지 않는다.

1. AdMob에서 앱과 배너 광고 단위 2개(설정 화면, 반려동물 목록)를 만든다.
2. Xcode에서 Google Mobile Ads SDK를 Swift Package로 추가한다.
3. `Config/KkoriNote-Info.plist` 에 GADApplicationIdentifier(앱 ID)와 `KkoriAdUnits` 딕셔너리(`settings`, `petList` 키에 광고 단위 ID)를 추가한다. 둘 다 지금은 없다.
4. SDK가 수집하는 데이터를 확인해 `KkoriNote/Resources/PrivacyInfo.xcprivacy` 와 App Store 개인정보 라벨을 고친다.

**완료 확인:** 무료 계정에서 설정·반려동물 목록 하단에 배너가 보이고, Pro에서는 보이지 않는다.

### 1.7 웹 페이지

개인정보처리방침·이용약관·고객지원 주소는 `KkoriNote/App/AppLinks.swift` 에 있다. 출시 전에 실제 페이지를 게시하고 주소가 맞는지 확인한다. 개인정보처리방침 내용의 근거는 [SECURITY_PRIVACY](../architecture/SECURITY_PRIVACY.md).

## 2. 버전 출시 (매번)

1. 버전: Xcode 빌드 설정 `MARKETING_VERSION`(사용자에게 보이는 버전), `CURRENT_PROJECT_VERSION`(빌드 번호, 업로드마다 +1).
2. 자동 테스트: `swift test --package-path KkoriKit`, `cd server/ai-gateway && npm test`.
3. 게이트웨이를 바꿨으면 앱보다 **먼저** 배포한다(§3.1). 옛 앱 버전도 계속 동작하는지 확인한다.
4. Xcode > Product > Archive (Release) → Validate → TestFlight 업로드.
5. TestFlight 내부 테스트: [TEST_PLAN](../testing/TEST_PLAN.md) P0·P1 전체. 차단 기준: 데이터 손실, 투약 알림 누락·중복, 결제·복원 실패, 크래시율 0.2% 초과.
6. 제출: 스크린샷·메타데이터([APP_STORE](../product/APP_STORE.md)), App Privacy 응답, 심사 메모(데모 데이터 = 설정 > 버전 5회 탭, 계정 삭제 = 설정 > 데이터 > 모든 데이터 삭제).
7. 승인 후 **단계적 출시(7일)** 로 배포한다.

**완료 확인:** 단계적 출시 1일차 크래시 없는 세션 ≥ 99.8% (§4.4).

## 3. 게이트웨이 운영

모든 명령은 `server/ai-gateway` 에서 실행한다.

### 3.1 배포와 롤백

```bash
npm test && npm run deploy          # 배포
npx wrangler deployments list       # 최근 배포 10개
npx wrangler rollback               # 직전 버전으로 되돌리기 (특정 버전: rollback <version-id>)
npx wrangler tail                   # 실시간 로그 (요청 본문은 로그에 남기지 않는다)
```

`wrangler.toml` 의 `[vars]` 값을 바꾼 것도 배포해야 반영된다.

### 3.2 원격 차단 스위치

| 끄려는 것 | 방법 | 앱 쪽 동작 |
|---|---|---|
| AI 전체 | `AI_ENABLED = "false"` 후 배포 | AI 요청은 503 `disabled`. 앱은 다음 활성화 때 `/v1/config` 를 읽어 AI 메뉴를 숨긴다. 크레딧 차감 없음, 기본 요약으로 대체 |
| 광고 | `ADS_ENABLED = "false"` 후 배포 | 앱이 다음 활성화 때 배너를 숨긴다 |

### 3.3 사용량과 원가

```bash
curl -H "Authorization: Bearer <ADMIN_TOKEN>" https://<게이트웨이 주소>/v1/admin/usage
```

이번 달 일별 호출·실패·원가·계정 수, 기능·모델별 평균 원가, 계정당 평균·최대 원가, 익명 이벤트 횟수를 돌려준다. 월·일 경계는 한국 시간 기준이다(`periodKeys`).

경보 기준(수동 확인): 일 원가가 `DAILY_BUDGET_USD` 의 80% 초과, 실패율 10% 초과. 예산을 다 쓰면 그날 남은 AI 요청은 503 `budget_exhausted` 로 거절된다.

### 3.4 모델·한도 변경

1. `MODEL_STANDARD` / `MODEL_ADVANCED`, `MONTHLY_CREDITS`, `DAILY_REQUEST_LIMIT`, `DAILY_BUDGET_USD` 를 고친다.
2. 새 모델이면 `server/ai-gateway/src/ledger.ts` 의 단가표(`PRICES`)에 추가한다. 없으면 입력 $4 / 출력 $20 (100만 토큰당)으로 계산되어 원가 집계와 일 예산 판단이 틀어진다.
3. 프롬프트를 바꿨으면 `PROMPT_VERSION` 을 올린다(이전 결과 캐시를 쓰지 않게).
4. `npm test` 후 배포. 앱 수정은 필요 없다.

### 3.5 D1 스키마 변경

`server/ai-gateway/schema.sql` 은 `CREATE ... IF NOT EXISTS` 라서 다시 실행해도 기존 테이블의 열은 바뀌지 않는다. 열 추가는 별도 SQL로 한다.

```bash
npx wrangler d1 export kkorinote-ai --remote --output=backup.sql      # 먼저 백업 (레포에 커밋하지 않는다)
npx wrangler d1 execute kkorinote-ai --remote --command="ALTER TABLE requests ADD COLUMN ..."
```

`schema.sql` 에도 같은 열을 반영해 새로 만드는 데이터베이스와 맞춘다. 되돌려야 하면 D1 Time Travel(`npx wrangler d1 time-travel`)로 시점 복원한다.

### 3.6 비밀값 교체

```bash
npx wrangler secret put ANTHROPIC_API_KEY      # 새 값 입력 → 즉시 적용
npx wrangler secret list                       # 이름만 보인다
```

- Anthropic 키: 새 키를 만들고 넣은 뒤 AI 요청이 되는지 확인하고, 콘솔에서 옛 키를 폐기한다.
- App Store 키: 새 .p8을 만들어 `APPSTORE_PRIVATE_KEY` 를 넣고, `APPSTORE_KEY_ID` 를 고쳐 배포한 뒤 옛 키를 폐기한다.
- `ADMIN_TOKEN`: 새 값으로 바꾸면 옛 값은 바로 무효.

### 3.7 정기 작업

`wrangler.toml` 의 cron(`17 * * * *`, 매시 17분)이 24시간 지난 결과 캐시를 지운다(`purgeCache`). 따로 할 일은 없다. 사용자가 앱에서 "모든 데이터 삭제"를 하면 앱이 `DELETE /v1/account` 를 보내 그 계정의 원장·캐시를 지운다.

## 4. 장애 대응

각 상황은 증상 → 확인 → 조치 순서다. 조치 후에는 무엇을 왜 했는지 기록을 남긴다.

### 4.1 AI가 동작하지 않음

- 증상: 사용자 문의 "AI 요약이 안 돼요", `/v1/admin/usage` 실패 수 증가.
- 확인: `npx wrangler tail` 로 오류 코드. `not_entitled`/403(구독 확인 실패, §4.2), `budget_exhausted`/503(전체 일 예산 소진), `daily_limit`/429(계정 하루 횟수), `insufficient_credits`/429(이번 달 크레딧 소진), `disabled`/503(원격 차단 중), 500(모델 호출 실패 또는 코드 오류).
- 조치: 모델 장애면 기다리거나 `MODEL_*` 를 바꿔 배포. 원인 모를 오류가 계속되면 `AI_ENABLED = "false"` 로 끄고(§3.2) 원인을 찾는다. 앱은 기본 요약으로 동작하고 크레딧은 차감되지 않는다.

### 4.2 Pro인데 AI가 "Pro가 필요해요"

- 확인: 사용자 앱이 Release(`ai.breadlab.kkorinote`)인지. `ALLOWED_BUNDLE_IDS`, `PRO_PRODUCT_IDS` 가 App Store Connect 상품 ID와 같은지. App Store 키가 유효한지(§3.6).
- 조치: 설정값을 고쳐 배포. 구독 상태는 1시간 캐시되므로 고친 뒤 최대 1시간 걸릴 수 있다.

### 4.3 동기화 오류 증가

- 증상: 익명 이벤트 `sync_error` 가 `entry_created` 대비 0.5% 초과, "동기화 문제" 문의.
- 확인: [Apple 시스템 상태](https://developer.apple.com/system-status/)에서 CloudKit 장애. CloudKit Dashboard의 오류 로그. 최근에 스키마를 바꿨는지.
- 조치: Apple 장애면 기다린다(로컬 데이터는 보존되고, 연결되면 다시 보낸다). 스키마 문제면 Development에서 재현 후 수정 빌드.

### 4.4 크래시 증가

- 확인: Xcode Organizer > Crashes. 단계적 출시 중인 새 버전에서만 나는지.
- 조치: App Store Connect에서 단계적 출시를 **일시 정지**하고, 수정 빌드를 만들어 긴급 심사를 요청한다. 게이트웨이 변경과 같이 나갔다면 §3.1로 게이트웨이를 먼저 롤백해 본다.

### 4.5 비밀값 유출 의심

- 즉시: 해당 비밀값을 교체(§3.6)하고 옛 값을 폐기한다. Anthropic 키는 콘솔에서 사용량 급증을 확인한다.
- 이어서: `AI_ENABLED = "false"` 로 잠시 끄는 것을 검토한다. 유출 경로(레포, 채팅, 로그)를 찾아 지운다. 레포에 커밋됐다면 기록에서 지우는 것만으로는 부족하고, 교체가 유일한 조치다.

## 5. 출시 전에 결정·확인할 것 (2026-11-01 코드 대조)

| 항목 | 현재 상태 | 해야 할 일 |
|---|---|---|
| AI 모델과 원가 | `MODEL_STANDARD`·`MODEL_ADVANCED` 둘 다 `claude-opus-5-5`. ADR-0005의 목표 원가(크레딧당 ₩9)보다 비쌀 수 있음 | 모델 결정 후 §3.4 |
| Debug 빌드 구독 시험 | `ALLOWED_BUNDLE_IDS` 에 `ai.breadlab.kkorinote` 만 있어 Debug(`.dev`) 빌드의 샌드박스 구독은 게이트웨이에서 거절될 가능성이 높음 | 시험 기간에만 `.dev` 추가 검토. App Store API 토큰은 첫 번째 Bundle ID로 만들어지므로(`appStoreJWT`) 순서도 확인 |
| 푸시 환경 | `Config/KkoriNote.entitlements` 의 `aps-environment` 가 `development` | App Store 배포 서명 후 앱의 entitlement가 production으로 바뀌었는지 TestFlight 빌드에서 확인 |
| 광고 설정 키 | GADApplicationIdentifier, `KkoriAdUnits` 가 Info.plist에 없음 | 광고를 쓸 때만 §1.6 |
| 예약 알림 이동 | 예약 알림을 탭하면 "항목을 찾을 수 없어요" 화면 | 개발 단계에서 수정([개발자 가이드 §8](../guide/DEVELOPER_GUIDE.md)) |
| 앱 아이콘 | 없음 | 디자인 후 `KkoriNote/Resources/Assets.xcassets/AppIcon.appiconset` |
