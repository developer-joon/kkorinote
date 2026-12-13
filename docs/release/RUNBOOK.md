# 운영 런북 (RUNBOOK)

- 대상: 출시·배포·운영 담당자
- 기준: 2026-11-01 코드. 체크 항목만 보려면 [RELEASE_CHECKLIST](RELEASE_CHECKLIST.md), 코드 구조는 [개발자 가이드](../guide/DEVELOPER_GUIDE.md).
- 검사: `python3 docs/tools/check_docs.py` 가 이 문서의 파일 경로·설정 이름을 코드와 대조한다.
- 표기: **완료 확인** = 다음 단계로 넘어가기 전에 눈으로 확인할 것. 명령은 레포 루트 기준.

## 0. 계정과 비밀값

| 계정 | 쓰는 곳 | 비고 |
|---|---|---|
| Apple Developer (팀 `47F23TM75F`) | 서명, App ID, iCloud 컨테이너, 푸시 | 계정 소유자만 계약 동의 가능 |
| App Store Connect | 앱 레코드, 광고 제거 상품, TestFlight | |
| Google AdMob | 배너 광고 | 1.0 필수 (ADR-0007) |
| Cloudflare (선택) | 게이트웨이(Workers), D1 데이터베이스 | 광고 원격 끄기·통계를 쓸 때만 |
| 도메인·웹 호스팅 | 개인정보처리방침·이용약관·지원 페이지 (`AppLinks`) | |

| 비밀값 | 어디에 넣나 | 어디에 보관하나 | 교체 방법 |
|---|---|---|---|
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

Core Data 모델(`KkoriKit/Sources/KkoriPersistence/Model/ManagedModel.swift`)은 Debug 빌드로 실행할 때 CloudKit **Development** 환경에 스키마를 만든다. 다만 값을 저장한 적 있는 필드만 생기므로, 배포 전에 모든 필드를 만드는 단계(2번)가 필요하다. 빠진 필드는 Production에서 저장 실패로 이어진다.

1. Debug 빌드로 실기기 2대(서로 다른 iCloud 계정)에서 [TEST_PLAN](../testing/TEST_PLAN.md) P0의 6번(공유)·8번(오프라인)을 돈다. 모든 엔터티가 한 번씩 저장되도록 반려동물·기록·약·투약·예약·병원·첨부·태그·자유 일정을 만든다.
2. Debug 빌드를 스킴 실행 인자 `-KkoriInitCloudKitSchema` 로 한 번 실행한다(`PersistenceController.initializeCloudKitSchema`). 콘솔에 `KkoriInitCloudKitSchema: done` 이 나오면 된다.
3. CloudKit Console > 컨테이너 `iCloud.ai.breadlab.kkorinote` > Development > Schema에서 레코드 타입 `CD_CDPet`, `CD_CDEntry` 등 11개와 각 필드가 있는지 본다.
4. **Deploy Schema Changes** 로 Production에 배포한다.

**완료 확인:** Production 스키마에 Development와 같은 레코드 타입이 있다. 이후 스키마는 추가만 가능하다(삭제·이름 변경 불가).

### 1.3 App Store Connect

1. 앱 레코드: 이름 꼬리노트 / KkoriNote, Bundle ID `ai.breadlab.kkorinote`, SKU.
2. (1.0은 건너뜀, ADR-0008) 유료 앱 계약·세금·은행 정보. 대한민국 세금 양식에 사업자등록번호가 필요하다. Small Business Program 신청.
3. (1.0은 건너뜀, ADR-0008) 비소모성 상품 1개를 만든다. ID는 코드와 같아야 한다(`KkoriNote/Services/PurchaseService.swift`, `Config/KkoriNote.storekit`):
   - `ai.breadlab.kkorinote.removeads` 광고 제거, ₩4,900 (소유자 결정 2026-11-01).
4. 가격 및 사용 가능 여부: 1.0은 EU 27개국을 빼고, 영국·스위스·노르웨이·아이슬란드·리히텐슈타인은 포함한다(ADR-0009). 나중에 EU에 배포하려면 앱 제출 때 디지털 서비스법(DSA) 판매자(trader) 여부를 신고한다. 판매자로 신고하면 주소·전화·이메일이 EU App Store 제품 페이지에 공개된다. 정확한 조건은 App Store Connect 도움말에서 확인한다.

**완료 확인:** 앱 레코드가 있고 TestFlight에 빌드를 올릴 수 있다. 구매를 팔 때는 상품이 "제출 준비 완료" 상태.

### 1.4 게이트웨이 배포 (선택)

1.0은 배포하지 않는다(ADR-0007). 나중에 광고 원격 끄기와 익명 통계를 쓸 때 배포한다. AI 경로는 `AI_ENABLED = "false"` 로 꺼져 있어 Anthropic·App Store 키가 필요 없다.

```bash
cd server/ai-gateway
npm ci && npm install-scripts approve wrangler   # wrangler 바이너리 설치 허용
npx wrangler login
npx wrangler d1 create kkorinote-ai              # 출력된 database_id를 wrangler.toml [[d1_databases]]에
npm run db:migrate                               # = wrangler d1 execute kkorinote-ai --remote --file=schema.sql
npx wrangler secret put ADMIN_TOKEN              # 충분히 긴 무작위 문자열
npm test && npm run typecheck
npm run deploy                                   # 출력된 https://kkorinote-ai-gateway.<계정>.workers.dev 를 기록
curl https://<게이트웨이 주소>/v1/config          # {"ads":true,"ai":false}
curl -H "Authorization: Bearer <ADMIN_TOKEN>" https://<게이트웨이 주소>/v1/admin/usage
```

**완료 확인:** `/v1/config` 가 JSON을 돌려주고, `/v1/admin/usage` 가 401이 아닌 집계(처음엔 빈 목록)를 돌려준다.

### 1.5 앱에 게이트웨이 연결 (선택)

1. Xcode 빌드 설정(앱 타깃, Debug·Release) `KKORI_AI_GATEWAY_URL` 에 §1.4의 주소를 넣는다. 경로 없이 호스트까지만(`https://...workers.dev`). 앱이 뒤에 `v1/config`, `v1/events` 를 붙인다.
2. 비어 있으면 앱은 원격 설정과 통계 전송을 하지 않는다. 배포하면 1.0에서 뺀 사용 통계 설정과 온보딩 동의 문구를 되살린다.

**완료 확인:** 게이트웨이의 `ADS_ENABLED` 를 끄고 앱을 다시 활성화하면 배너가 사라진다.

### 1.6 광고

1.0에 포함한다(ADR-0007). 앱의 광고 자리(`AdBanner`)는 SDK가 없으면 접혀서 아무것도 보이지 않는다.

1. AdMob에서 앱과 배너 광고 단위 2개(설정 화면, 반려동물 목록)를 만든다.
2. Google Mobile Ads SDK(13.x, UMP 포함)는 프로젝트에 이미 Swift Package로 들어 있다.
3. `Config/KkoriNote-Info.plist` 에 앱 ID(GADApplicationIdentifier), SKAdNetworkItems, 광고 단위(`KkoriAdUnits` 의 `settings`, `petList`)가 들어 있다. Debug 빌드는 코드에서 Google 테스트 배너로 바꿔 쓰고, Release 빌드만 실제 광고 단위를 쓴다.
3-1. `https://breadlab.ai/app-ads.txt` 를 게시하고 AdMob에서 앱 확인을 요청한다.
3-3. AdMob > 개인정보 보호 및 메시지(Privacy & messaging)에서 유럽 규정(GDPR) 메시지를 만들어 게시한다. 개인정보처리방침 URL이 필요하다. 메시지가 없으면 유럽·영국 사용자에게 동의 화면이 뜨지 않고 광고도 제대로 나오지 않는다.
3-4. 시험: 실기기 스킴 실행 인자에 `-KkoriUMPDebugEEA` 를 넣으면 유럽 사용자처럼 동의 화면이 뜬다(Debug 빌드만). 설정 > 개인정보에 "광고 개인정보 설정"이 보이는지 확인한다.
4. SDK가 수집하는 데이터를 확인해 `KkoriNote/Resources/PrivacyInfo.xcprivacy` 와 App Store 개인정보 라벨을 고친다.

**완료 확인:** 설정·반려동물 목록 하단에 배너가 보이고, 광고 제거를 구매하면 사라진다.

### 1.7 웹 페이지

개인정보처리방침·이용약관·고객지원 주소는 `KkoriNote/App/AppLinks.swift` 에 있다. 출시 전에 실제 페이지를 게시하고 주소가 맞는지 확인한다. 개인정보처리방침 내용의 근거는 [SECURITY_PRIVACY](../architecture/SECURITY_PRIVACY.md), 고객지원 FAQ의 원본은 [USER_GUIDE](../guide/USER_GUIDE.md).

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
| 광고 | `ADS_ENABLED = "false"` 후 배포 | 앱이 다음 활성화 때 배너를 숨긴다 |

### 3.3 익명 통계

```bash
curl -H "Authorization: Bearer <ADMIN_TOKEN>" https://<게이트웨이 주소>/v1/admin/usage
```

익명 이벤트 횟수를 돌려준다. 월·일 경계는 한국 시간 기준이다(`periodKeys`).

### 3.5 D1 스키마 변경

`server/ai-gateway/schema.sql` 은 `CREATE ... IF NOT EXISTS` 라서 다시 실행해도 기존 테이블의 열은 바뀌지 않는다. 열 추가는 별도 SQL로 한다.

```bash
npx wrangler d1 export kkorinote-ai --remote --output=backup.sql      # 먼저 백업 (레포에 커밋하지 않는다)
npx wrangler d1 execute kkorinote-ai --remote --command="ALTER TABLE requests ADD COLUMN ..."
```

`schema.sql` 에도 같은 열을 반영해 새로 만드는 데이터베이스와 맞춘다. 되돌려야 하면 D1 Time Travel(`npx wrangler d1 time-travel`)로 시점 복원한다.

### 3.6 비밀값 교체

```bash
npx wrangler secret put ADMIN_TOKEN            # 새 값 입력 → 즉시 적용
npx wrangler secret list                       # 이름만 보인다
```

- `ADMIN_TOKEN`: 새 값으로 바꾸면 옛 값은 바로 무효.

### 3.7 정기 작업

`wrangler.toml` 의 cron(`17 * * * *`, 매시 17분)이 24시간 지난 결과 캐시를 지운다(`purgeCache`). 따로 할 일은 없다.

## 4. 장애 대응

각 상황은 증상 → 확인 → 조치 순서다. 조치 후에는 무엇을 왜 했는지 기록을 남긴다.

### 4.3 동기화 오류 증가

- 증상: 익명 이벤트 `sync_error` 가 `entry_created` 대비 0.5% 초과, "동기화 문제" 문의.
- 확인: [Apple 시스템 상태](https://developer.apple.com/system-status/)에서 CloudKit 장애. CloudKit Dashboard의 오류 로그. 최근에 스키마를 바꿨는지.
- 조치: Apple 장애면 기다린다(로컬 데이터는 보존되고, 연결되면 다시 보낸다). 스키마 문제면 Development에서 재현 후 수정 빌드.

### 4.4 크래시 증가

- 확인: Xcode Organizer > Crashes. 단계적 출시 중인 새 버전에서만 나는지.
- 조치: App Store Connect에서 단계적 출시를 **일시 정지**하고, 수정 빌드를 만들어 긴급 심사를 요청한다. 게이트웨이 변경과 같이 나갔다면 §3.1로 게이트웨이를 먼저 롤백해 본다.

### 4.5 비밀값 유출 의심

- 즉시: 해당 비밀값을 교체(§3.6)하고 옛 값을 폐기한다.
- 이어서: 유출 경로(레포, 채팅, 로그)를 찾아 지운다. 레포에 커밋됐다면 기록에서 지우는 것만으로는 부족하고, 교체가 유일한 조치다.

## 5. 출시 전에 결정·확인할 것 (2026-11-01 코드 대조)

| 항목 | 현재 상태 | 해야 할 일 |
|---|---|---|
| 푸시 환경 | `Config/KkoriNote.entitlements` 의 `aps-environment` 가 `development` | App Store 배포 서명 후 앱의 entitlement가 production으로 바뀌었는지 TestFlight 빌드에서 확인 |
| 앱 아이콘 | 초안 아이콘(라이트·다크·틴트) 있음. 원본 `docs/design/icon/icon-source.html` | 최종 디자인 확정, 바꾸면 `KkoriNote/Resources/Assets.xcassets/AppIcon.appiconset` 의 PNG 3개 교체 |
