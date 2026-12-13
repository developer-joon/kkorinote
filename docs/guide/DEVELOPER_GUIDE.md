# 개발자 가이드 (DEVELOPER_GUIDE)

- 대상: 이 코드베이스를 이어서 개발하는 사람(사람·AI 에이전트 모두)
- 기준: 2026-11-01 `bramble` 브랜치 코드. 코드와 문서가 다르면 코드가 맞다. 발견하면 이 문서를 고친다.
- 검사: `python3 docs/tools/check_docs.py` — 이 문서에 적힌 경로·코드 이름·링크가 실제로 있는지 대조한다.

## 1. 한눈에 보기

꼬리노트는 반려동물 건강·일상 기록 iOS 앱이다. 계정 없이 기기와 내 iCloud에만 저장하고(로컬 우선), 반려동물 단위로 가족과 공유한다. 모든 기능은 무료이고, 수익은 AdMob 배너다([ADR-0007](../adr/0007-remove-pro-ads-and-one-time-purchase.md)). 광고 제거 1회 구매(StoreKit 2) 코드는 있지만 1.0에서는 숨긴다([ADR-0008](../adr/0008-ship-1-0-without-remove-ads-purchase.md)).

| 경로 | 내용 | 검증 |
|---|---|---|
| `KkoriKit/` | SPM 패키지. `KkoriDomain`(순수 로직) + `KkoriPersistence`(Core Data·CloudKit·저장소) | `swift test --package-path KkoriKit` (macOS) |
| `KkoriNote/` | iOS 앱 (SwiftUI). `KkoriNote/App/` 진입·주입, `KkoriNote/Features/` 화면, `KkoriNote/Services/` 시스템 연동, `KkoriNote/DesignSystem/` 공용 UI | Xcode 빌드 |
| `KkoriWidgets/` | 위젯 확장 (오늘 투약, 체중 추세) | Xcode 빌드 |
| `Shared/` | 앱·위젯 공용: 투약 목록(`DoseAgenda`), App Intents, 공유 저장소 접근 | Xcode 빌드 |
| `Config/` | Info.plist, 권한(entitlements), StoreKit 테스트 설정 | — |
| `server/ai-gateway/` | 1.0 미배포 게이트웨이: 광고 원격 끄기, 익명 통계 (TypeScript, Workers + D1). AI 경로는 꺼져 있다 | `npm test` |
| `docs/` | 제품·설계·아키텍처·테스트·출시 문서, ADR, 화면 목업 | `python3 docs/tools/check_docs.py` |

## 2. 개발 환경

| 항목 | 값 |
|---|---|
| Xcode / iOS | Xcode 27, 배포 대상 iOS 26.0 (ADR-0001) |
| Swift | Swift 6 언어 모드, strict concurrency. 패키지 tools-version 6.2 |
| 서명 | 팀 `47F23TM75F` 자동 서명. Debug Bundle ID `ai.breadlab.kkorinote.dev`, Release `ai.breadlab.kkorinote` |
| 외부 의존성 | 앱: Google Mobile Ads 13.x (SPM, UMP SDK 포함). 게이트웨이는 `server/ai-gateway/package.json` |
| Node | 게이트웨이 테스트·배포용 (`npm ci`) |

```bash
swift test --package-path KkoriKit           # 도메인·저장소 테스트 (macOS에서 실행)
./build.sh                                    # 앱·위젯 컴파일만 확인 (서명·시뮬레이터 없음)
cd server/ai-gateway && npm ci && npm test    # 게이트웨이 테스트
python3 docs/tools/check_docs.py              # 문서 검사
```

iOS 빌드·시뮬레이터 실행은 소유자 환경에서 한다. 에이전트 작업 환경에서는 `swift test`와 게이트웨이 테스트까지만 돌리고, 앱 컴파일 확인은 소유자에게 요청한다.

Xcode 프로젝트는 폴더 동기화 그룹(File System Synchronized Group)을 쓴다. `KkoriNote/`, `KkoriWidgets/`, `Shared/`, `Config/` 아래에 파일을 만들면 프로젝트 파일을 고치지 않아도 타깃에 들어간다.

## 3. 구조와 의존 방향

```
KkoriNote(앱) ─┐
               ├─► Shared ─► KkoriPersistence ─► KkoriDomain
KkoriWidgets ──┘
KkoriNote ┄┄ 1.0 미사용 ┄┄► server/ai-gateway (/v1/config, /v1/events)
```

- `KkoriDomain`: Foundation·CryptoKit만 쓴다. UI·Core Data를 모른다. 일정 계산(`ScheduleCalculator`), 알림 선택(`NotificationPlanner`) 등.
- `KkoriPersistence`: Core Data 모델을 코드로 정의(`KkoriKit/Sources/KkoriPersistence/Model/ManagedModel.swift`)하고, 모든 쓰기를 저장소(Repository)로 감싼다. UI를 모른다.
- 앱: `AppEnvironment`가 저장소·설정·서비스를 묶어 SwiftUI 환경으로 주입한다. 화면은 `@Environment(AppEnvironment.self)`로 받는다.

자세한 설계: [ARCHITECTURE](../architecture/ARCHITECTURE.md), [DATA_MODEL](../architecture/DATA_MODEL.md), [SYNC](../architecture/SYNC.md), [AI_POLICY](../architecture/AI_POLICY.md), [SECURITY_PRIVACY](../architecture/SECURITY_PRIVACY.md).

## 4. 꼭 지킬 규칙

어기면 데이터가 중복되거나, 공유가 깨지거나, 개인정보 약속을 어기게 된다.

1. **쓰기는 저장소로만.** 화면에서 `NSManagedObject` 속성을 바꾸고 직접 저장하지 않는다. 저장소(`EntryRepository`, `PetRepository` 등)를 쓰면 `WritePermissionChecking` 검사가 먼저 돈다. 보기만 공유받은 반려동물(`CloudKitPermissions`)과 전체 삭제 유예 중(`ReadOnlyPermissions`)에는 쓰기가 `PersistenceError.readOnly`로 막힌다. 버튼 숨김(`env.canWrite`)은 보조 수단이다.
2. **중복 방지 ID를 지킨다.**
   - 기록 저장: 저장 버튼 1회당 `clientRequestID` 하나(`EntryDraft`). 같은 ID로 다시 저장해도 1건만 남는다.
   - 투약 완료: `DoseEventID` 로 일정 ID와 예정 시각에서 항상 같은 ID를 만든다. 두 기기가 동시에 완료해도 1건, 이른 완료가 남는다.
   - 동기화 후 남은 중복은 `Deduplicator` 가 합친다. 새 엔터티에 결정적 ID를 쓰면 여기에도 규칙을 추가한다.
3. **Core Data 모델은 CloudKit 규칙을 따른다.** 모든 속성 optional 또는 기본값, unique constraint 금지, 모든 관계 optional + inverse, ordered 관계 금지, Deny 삭제 규칙 금지. 속성·엔터티 **추가만** 한다(이름 변경·삭제는 새 모델 버전 + ADR).
4. **공유 단위는 반려동물.** 반려동물 아래 객체(기록·약·병원·태그·일정)는 반드시 반려동물과 관계로 연결한다. 새 객체는 `insert(_:alongside:)`로 관련 객체와 같은 저장소(개인/공유)에 넣는다.
5. **날짜와 시간대.** 날짜만 의미 있는 값(생일, 약 시작일)은 `LocalDate` 의 `isoString`(yyyy-MM-dd)으로 저장한다. 투약 시각은 반려동물 거주 시간대(`homeTimeZoneID`) 기준으로 계산한다(ADR-0006).
6. **시간은 주입한다.** 저장소와 계산 함수는 `now`를 받는다. 테스트에서 고정 시각을 넣는다.
7. **문구는 문자열 카탈로그에.** 화면 문구는 `KkoriNote/Resources/Localizable.xcstrings` (ko 기본, en). 코드에서는 `String(localized:)` 또는 `LocalizedStringKey`. 보간(`"\(n)개"`)도 카탈로그 키가 된다.
8. **기록 내용은 밖으로 내보내지 않는다.** 로그·분석(`Analytics`)에 반려동물 이름, 약 이름, 메모, 기록 내용을 넣지 않는다. 분석은 이벤트별 하루 횟수만(`docs/analytics/EVENT_TAXONOMY.md`).
9. **비밀키는 커밋하지 않는다.** 앱에 API 키를 넣지 않는다. 게이트웨이 비밀은 `wrangler secret put`.
10. **의료 행위처럼 보이지 않게.** 건강 화면에는 `MedicalDisclaimer` 를 둔다. 용량을 제안하거나 진단처럼 표현하지 않는다(FR-MED-10, AI_POLICY).

## 5. 이렇게 추가한다

각 항목의 체크리스트를 위에서부터 따라가면 된다. 마지막 줄은 항상 테스트와 문서다.

### 5.1 새 기록 유형 (예: "약 반응")

1. `KkoriKit/Sources/KkoriDomain/EntryPayload.swift`: `EntryKind` 에 case 추가, `EntryPayload` 에 연관값 case와 구조체(Codable) 추가, `kind`·`searchText` switch 채우기.
2. `KkoriNote/Features/Entry/EntryPresentation.swift`: `title`, `symbolName`, `summary(weightUnit:)`, 필요하면 `defaultPayload` 와 `quickLoggable`.
3. `KkoriNote/Features/Entry/EntryForm.swift`: 입력 상태 필드 + `payload(for:)` 분기 + 수정용 `init(payload:defaultWeightUnit:)` 분기.
4. `KkoriNote/Features/Entry/EntryFields.swift`: 입력 UI.
5. 리포트에 넣을 거면 `KkoriNote/Features/Reports/ReportModel.swift` 와 `KkoriNote/Features/Reports/VetReportRenderer.swift`. CSV는 `summary` 를 쓰므로 자동으로 따라온다.
6. 문구를 `KkoriNote/Resources/Localizable.xcstrings` 에 ko/en으로.
7. 테스트: `KkoriKit/Tests/KkoriDomainTests/EntryPayloadTests.swift` 에 Codable 왕복. 문서: FEATURE_SPEC 해당 표, TRACEABILITY.

`EntryPayload` 는 JSON으로 저장되므로 기존 case의 이름·필드 이름을 바꾸면 이미 저장된 기록을 못 읽는다. 필드 추가는 optional로만.

### 5.2 새 화면과 메뉴 연결

1. `KkoriNote/Features/<영역>/<이름>View.swift` 생성(폴더 동기화라 프로젝트 파일 수정 불필요).
2. 진입점에 연결: 탭 루트는 `HealthHubView`(`HealthRoute`), `MoreView`(`MoreRoute`)의 `NavigationLink` + `navigationDestination`. 시트는 `.sheet`.
3. 데이터는 `@FetchRequest` + 저장소의 `...Request()` 정적 함수(예: `EntryRepository.timelineRequest`). 쓰기는 `env.<저장소>`.
4. 빈 상태는 `EmptyStateView`, 상태 표시는 `StatusLabel`(아이콘+텍스트+색), 카드는 `.card()`. 최소 터치 영역 44pt(`minimumTapTarget`).
5. 미리보기: `AppEnvironment.preview()` (메모리 저장소 + `PreviewData`).
6. 문서: 화면 ID를 정하고 [IA](../design/INFORMATION_ARCHITECTURE.md)에 추가, 목업을 갱신(§7).

### 5.3 Core Data 속성 추가

1. `KkoriKit/Sources/KkoriPersistence/Model/ManagedModel.swift` 의 해당 `entity(...)` 목록에 추가 (optional이거나 기본값).
2. `KkoriKit/Sources/KkoriPersistence/Model/Entities.swift` 에 `@NSManaged` 속성 추가. 이름·타입이 1과 같아야 한다.
3. 저장소에서 읽고 쓰는 코드, 필요하면 `ExportDocument` (전체 내보내기 JSON)에도 반영.
4. 테스트: `KkoriKit/Tests/KkoriPersistenceTests/` 에 메모리 저장소로.
5. 문서: [DATA_MODEL](../architecture/DATA_MODEL.md). 출시 후라면 CloudKit Development 환경에서 스키마를 확인하고 Production으로 배포(소유자 작업, [RELEASE_CHECKLIST](../release/RELEASE_CHECKLIST.md)).

## 6. 자주 하는 실수

| 증상 | 원인 | 해결 |
|---|---|---|
| 공유받은 반려동물에 기록이 안 보임 | 새 객체를 개인 저장소에 넣음 | `insert(_:alongside:)` 로 반려동물과 같은 저장소에 |
| 같은 기록이 두 번 | 재시도 때 `clientRequestID` 를 새로 만듦 | 화면이 열릴 때 한 번 만들고 재사용(`EntryEditorView` 참고) |
| 위젯이 앱 변경을 못 봄 / 앱이 위젯 변경을 못 봄 | 다른 프로세스 변경 병합 누락 | 앱은 `mergeExtensionChanges()`, 위젯은 `.extensionReader` 모드 |
| 투약 알림 시각이 하루 어긋남 | 기기 시간대로 계산 | 반려동물 `homeTimeZone` 으로 `ScheduleCalculator` 호출 |
| 알림이 일부만 옴 | iOS 알림 64개 한도 | `NotificationPlanner` 가 가까운 60개만 등록한다. 범위를 늘리지 말 것 |

## 7. 문서와 목업 갱신

| 바꾼 것 | 함께 고칠 문서 |
|---|---|
| 기능 동작 | `docs/testing/TRACEABILITY.md` 상태, 필요하면 `docs/product/FEATURE_SPEC.md` |
| 화면 구성·문구 | `docs/design/mockups/fragments/` 해당 조각 → `cd docs/design/mockups && ./build.sh && python3 check_mockups.py && ./render.sh <slug>` |
| 화면 추가·이동 | `docs/design/INFORMATION_ARCHITECTURE.md`, 목업 `docs/design/mockups/screens.txt` |
| 데이터 모델 | `docs/architecture/DATA_MODEL.md` |
| 큰 결정(기술 선택, 정책) | `docs/adr/` 에 새 ADR + `docs/adr/README.md` 목록 |
| 이 가이드에 나온 경로·이름 | 이 문서. `python3 docs/tools/check_docs.py` 로 확인 |

## 8. 명세와 코드가 다른 점 (2026-11-01, 출시 완성 작업 후)

PRD·FEATURE_SPEC은 제품 의도라서 고치지 않았다. 아래는 코드가 다르게 동작하거나 아직 없는 부분이다. 해결하면 이 표에서 지운다.

| 항목 | 명세 | 현재 코드 |
|---|---|---|
| FR-SYN-04 iCloud 계정 변경 | 데이터 유지 여부 선택 | 알림에서 "전체 데이터 내보내기" 또는 "확인". 이전 계정 데이터 삭제 버튼은 두지 않음(CloudKit이 계정별로 분리) |
| FR-SHR-04 초대 7일 만료 | 서버 기준 만료 | 소유자 기기가 대기 참여자를 처음 본 시각 기준 |
| Pro·무료 한도 (FR-IAP, FR-PET-06, FR-ATT-09, FR-WGT-06, FR-RPT-04, FR-SHR-06, FR-HOM-06) | 구독과 무료 한도 | 없음. 모두 무료, 상품은 광고 제거 1회 구매뿐 (ADR-0007). 1.0은 그 상품도 팔지 않음 (ADR-0008) |
| FR-AI-01~10 | AI 기능 | 앱에서 제거. 서버 코드만 남고 `AI_ENABLED = "false"` (ADR-0007) |
| FR-ADS-05 광고 원격 끄기, FR-ONB-06·FR-SET-07 사용 통계 | 원격 끄기, 분석 동의 토글 | 1.0은 게이트웨이 미배포. 원격 끄기 없음, 사용 통계 설정 없음. `Analytics`·`RemoteConfig` 는 URL이 비어 있어 동작하지 않음 |
| FR-ADS | 배너 광고 | `AdBanner` 자리만. SDK 추가 전에는 접힘 |
| 앱 아이콘 | — | 초안 아이콘 있음. 최종 디자인은 소유자 확정 |

전체 상태는 [TRACEABILITY](../testing/TRACEABILITY.md), 화면별 모습은 [화면 목업](../design/WIREFRAMES.md).

## 9. 문서 지도

| 알고 싶은 것 | 문서 |
|---|---|
| 무엇을 왜 만드나 | [PRD](../product/PRD.md), [FEATURE_SPEC](../product/FEATURE_SPEC.md), [MONETIZATION](../product/MONETIZATION.md) |
| 앱 사용법·FAQ | [USER_GUIDE](USER_GUIDE.md) |
| 화면 구조·흐름 | [IA](../design/INFORMATION_ARCHITECTURE.md), [USER_FLOWS](../design/USER_FLOWS.md), [DESIGN_SYSTEM](../design/DESIGN_SYSTEM.md), [WIREFRAMES·목업](../design/WIREFRAMES.md) |
| 설계 결정 | [ADR 목록](../adr/README.md) |
| 테스트 | [TEST_PLAN](../testing/TEST_PLAN.md), [TRACEABILITY](../testing/TRACEABILITY.md) |
| 출시 | [RELEASE_CHECKLIST](../release/RELEASE_CHECKLIST.md), [APP_STORE](../product/APP_STORE.md) |
| 분석 이벤트 | [EVENT_TAXONOMY](../analytics/EVENT_TAXONOMY.md) |
