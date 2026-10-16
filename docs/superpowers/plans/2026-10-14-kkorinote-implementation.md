# KkoriNote Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (owner chose speed: native execution). Steps use checkbox (`- [ ]`) syntax.

**Goal:** 꼬리노트 iOS 앱 소스를 Gate 1 명세(FR-xxx)대로 구현한다.

**Architecture:** 로컬 SPM 패키지 `KkoriKit`(플랫폼 독립 Domain + Core Data/CloudKit Persistence, macOS에서 `swift test`)와 iOS 앱 타깃(SwiftUI Features, 위젯 확장). 의존성 방향: App/Widget → KkoriPersistence → KkoriDomain. 시간·알림·저장소·구매·AI 클라이언트는 프로토콜로 주입.

**Tech Stack:** Swift 6.4, SwiftUI, Core Data + NSPersistentCloudKitContainer, StoreKit 2, WidgetKit, App Intents, Swift Charts, VisionKit, PDFKit. 외부 의존성 0(광고 SDK는 M9에서 별도 결정).

**Spec:** `docs/product/PRD.md`, `docs/product/FEATURE_SPEC.md`, `docs/adr/*`

## Global Constraints

- 배포 대상 iOS 26.0 (ADR-0001). Swift 6 strict concurrency.
- 시뮬레이터 런타임 설치·UI 실행 금지(소유자 지시 2026-10-14). 검증 = `swift test`(KkoriKit) + `xcodebuild build -destination 'generic/platform=iOS Simulator'`.
- Core Data 모델은 CloudKit 호환: 모든 속성 optional 또는 기본값, unique constraint 금지, 모든 관계 optional + inverse, ordered 관계 금지, Deny 삭제 규칙 금지.
- 공유 단위 = Pet. Pet 하위 객체(기록·약·병원·태그 포함)는 반드시 Pet에 관계로 연결(한 객체는 한 zone에만).
- 모든 UI 문자열은 `Localizable.xcstrings`(ko 기본, en).
- 분석·로그에 반려동물 이름·약 이름·메모 원문 금지.
- 비밀키 커밋 금지.

## Review Focus

1. DST 전환일의 투약 시각(존재하지 않는 02:30, 중복 01:30) → 다음 유효 시각/첫 발생 (Task 2 테스트).
2. 두 기기가 같은 투약을 완료 → DoseEvent 1건(결정적 ID + 병합 시 이른 완료 유지) (Task 2, Task 4 테스트).
3. 저장 버튼 연타·재시도 → clientRequestID로 1건 (Task 4 테스트).
4. 알림 64개 한도 → 가까운 60개만 등록 (Task 3 테스트).
5. 무료 한도 계산에서 추모 반려동물 제외, 기존 데이터는 잠그지 않음 (Task 3 테스트).

## File Structure

```
KkoriKit/                         # SPM package (iOS 26, macOS 26)
  Package.swift
  Sources/KkoriDomain/            # 순수 Swift: 값 타입, 일정 계산, 정책
    Species.swift, LocalDate.swift, LocalTime.swift
    RecurrenceRule.swift, ScheduleCalculator.swift, DoseEventID.swift
    EntryKind.swift, EntryPayload.swift, WeightUnit.swift
    FreeTierPolicy.swift, QuickLogGuard.swift, NotificationPlanner.swift
    ChangeLog.swift
  Sources/KkoriPersistence/       # Core Data 모델(코드), 컨테이너, 저장소
    Model/ManagedModel.swift      # NSManagedObjectModel 프로그래매틱 정의
    Model/CD*.swift               # NSManagedObject 서브클래스
    PersistenceController.swift   # private+shared 스토어, CloudKit 옵션
    Repositories/*.swift
    Dedup/Deduplicator.swift
  Tests/KkoriDomainTests/, Tests/KkoriPersistenceTests/
KkoriNote.xcodeproj               # 파일시스템 동기화 그룹 사용
KkoriNote/                        # 앱 타깃
  App/ (KkoriNoteApp, AppEnvironment, RootView)
  Features/{Onboarding,Home,Timeline,Pets,Health,Medication,Vet,Weight,Reports,Sharing,Paywall,Settings,AI}/
  DesignSystem/
  Services/{Notifications,Store,AI,Ads,Export}/
  Resources/ (Localizable.xcstrings, Assets.xcassets, KkoriNote.storekit)
KkoriWidgets/                     # 위젯 확장 + App Intents 공유
server/ai-gateway/                # M8: 서버리스 AI 게이트웨이
```

## Milestones

| M | 내용 | FR |
|---|---|---|
| M1 | Task 1~5: 패키지·도메인·영속성·앱 뼈대·온보딩·반려동물·홈·타임라인·빠른 기록 | ONB, PET, ENT, COM, HOM-01 |
| M2 | 약·일정·투약·알림 스케줄러 | MED, NTF |
| M3 | 접종·병원·체중 그래프·첨부 | VET, WGT, ATT |
| M4 | 검색·리포트 PDF·CSV·전체 내보내기·삭제·휴지통 | RPT, SET-05/06/09 |
| M5 | iCloud 공유 UI·권한·동기화 상태 | SHR, SYN |
| M6 | StoreKit 2·paywall·한도 적용 | IAP |
| M7 | 위젯·App Intents | HOM-02~06 |
| M8 | AI 클라이언트·동의·게이트웨이 서버 | AI |
| M9 | 광고(SDK 결정 후)·설정 마무리·지역화 점검 | ADS, SET |

각 마일스톤 끝: `swift test` 통과 + iOS 빌드 성공 + 커밋. 실기기·UI 검증은 소유자.

---

### Task 1: KkoriKit 패키지 + 도메인 기본 타입

**Files:** `KkoriKit/Package.swift`, `Sources/KkoriDomain/{Species,LocalDate,LocalTime,EntryKind,EntryPayload,WeightUnit,ChangeLog}.swift`, `Tests/KkoriDomainTests/WeightUnitTests.swift`

**Produces:**
- `enum Species: String, Codable, CaseIterable, Sendable`
- `struct LocalDate: Hashable, Codable, Comparable, Sendable { year, month, day; func date(in: TimeZone) -> Date }`
- `struct LocalTime: Hashable, Codable, Comparable, Sendable { hour, minute }`
- `enum EntryKind: String, Codable, CaseIterable, Sendable` (meal, water, walk, potty, measurement, symptom, grooming, heat, note, medication, vaccination, vetVisit)
- `enum EntryPayload: Codable, Sendable, Equatable` (kind별 연관값)
- `enum WeightUnit: String { kg, g, lb; func convert(_:to:) ; func format(_:) }` — 표시 소수: kg 2, lb 1, g 0

Tests: kg→lb 왕복 오차 < 0.001, 포맷 자리수.

### Task 2: 일정 계산 + 결정적 투약 ID

**Files:** `RecurrenceRule.swift`, `ScheduleCalculator.swift`, `DoseEventID.swift`, tests.

**Produces:**
- `enum RecurrenceRule: Codable, Hashable, Sendable { daily(times), weekly(weekdays: Set<Int>, times), everyNDays(interval, times), everyNHours(interval, start: LocalTime), asNeeded }`
- `struct DoseScheduleSpec: Sendable { id: UUID; rule; startDate: LocalDate; endDate: LocalDate?; timeZone: TimeZone }`
- `enum ScheduleCalculator { static func occurrences(_ spec: DoseScheduleSpec, in interval: DateInterval) -> [Date] }`
- `enum DoseEventID { static func make(scheduleID: UUID, scheduledAt: Date) -> UUID }` (SHA-256 기반 UUIDv5 형식)

Tests: 매일 08:00·20:00 3일 = 6건; 요일; 2일 간격; 8시간 간격; 종료일 포함; America/New_York 2026-03-08 02:30 → 03:00 EDT; 2026-11-01 01:30 → 첫 발생(EDT); Asia/Seoul 기준 일정을 다른 기기 시간대에서 계산해도 동일 절대 시각; DoseEventID 결정성·상이성.

### Task 3: 정책 — 무료 한도, 빠른 기록 중복 경고, 알림 계획

**Produces:**
- `enum Entitlement { free, pro }`, `struct FreeTierPolicy { static let activePetLimit = 1, attachmentLimit = 30, chartWindowDays = 90, freeReportDays = 30; static func canAddPet(activePets: Int, entitlement:) -> Bool; canAddAttachment(count:entitlement:) }`
- `enum QuickLogGuard { static func needsConfirmation(lastLoggedAt: Date?, now: Date, window: TimeInterval = 60) -> Bool }`
- `struct PlannedNotification: Hashable, Sendable { id: String; fireDate: Date; ... }`, `enum NotificationPlanner { static func select(_ all: [PlannedNotification], now: Date, limit: Int = 60) -> [PlannedNotification] }`

Tests: 추모 제외 카운트는 호출자 책임 → `activePets` 의미 문서화 + 테스트; 61개 → 가까운 60개, 과거 제외.

### Task 4: Persistence — 프로그래매틱 Core Data 모델 + 저장소

**Produces:** `PersistenceController(inMemory:)`, `CDPet`, `CDEntry`, `CDMedication`, `CDDoseSchedule`, `CDDoseEvent`, `CDWeight`, `CDVaccination`, `CDAppointment`, `CDProvider`, `CDAttachment`, `CDTag`; `PetRepository`, `EntryRepository.save(draft:) -> CDEntry`(clientRequestID 멱등), `DoseRepository.complete(scheduleID:scheduledAt:by:at:)`(결정적 ID, 기존 있으면 이른 완료 유지), `Deduplicator.run(context:)`.

Tests(in-memory): 같은 clientRequestID 2회 저장 → 1건; 같은 투약 두 번 완료 → 1건, 이른 시각 유지; 중복 DoseEvent 2건 삽입 후 dedupe → 1건; soft delete 후 조회 제외.

### Task 5: Xcode 프로젝트 + 앱 뼈대 + M1 화면

**Files:** `KkoriNote.xcodeproj/project.pbxproj`(동기화 그룹), `KkoriNote/**`, entitlements(iCloud CloudKit, push, app group), `Localizable.xcstrings`.

화면: Root 탭 4개(홈·타임라인·건강·더보기), 온보딩(S-01~04, 재개), 반려동물 목록·편집·추모·삭제(S-61~63), 홈(S-10: 선택기, 오늘 할 일 자리, 빠른 기록 바+되돌리기), 타임라인(S-20~22), 기록 입력 시트(유형별 폼).

검증: `xcodebuild -project KkoriNote.xcodeproj -scheme KkoriNote -destination 'generic/platform=iOS Simulator' build` 성공.
