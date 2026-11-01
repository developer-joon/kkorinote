# 아키텍처 (ARCHITECTURE)

- 상태: 구현 반영 (2026-10-14), 코드 대조 (2026-11-01). 결정: [ADR 목록](../adr/README.md). 작업 방법은 [개발자 가이드](../guide/DEVELOPER_GUIDE.md).

## 모듈과 의존 방향

```mermaid
flowchart LR
  App[KkoriNote 앱 타깃\nSwiftUI Features·Services] --> Shared
  Widget[KkoriWidgets 확장] --> Shared[Shared\nDoseAgenda·App Intents·SharedStore]
  App --> P[KkoriPersistence\nCore Data 모델·저장소·내보내기]
  Widget --> P
  Shared --> P
  P --> D[KkoriDomain\n순수 Swift: 일정 계산·정책·가명화]
  App -. HTTPS .-> GW[AI 게이트웨이\nCloudflare Workers + D1]
  GW -. App Store Server API .-> Apple[(App Store)]
  GW -. Messages API .-> Claude[(Anthropic)]
  P -. NSPersistentCloudKitContainer .-> CK[(iCloud 개인·공유 DB)]
```

- `KkoriDomain`은 Foundation·CryptoKit만 쓴다(macOS에서 `swift test`).
- `KkoriPersistence`는 Core Data 객체·저장소·내보내기를 담당하고 UI를 모른다.
- 앱의 `AppEnvironment`가 저장소·설정·서비스(알림, 구매, 공유, AI, 동기화 모니터)를 묶어 SwiftUI 환경으로 주입한다. 미리보기·테스트는 `AppEnvironment.preview()`(메모리 저장소)를 쓴다.

## 상태 관리
- 영속 데이터: Core Data `viewContext` + `@FetchRequest`/`@SectionedFetchRequest`. 저장은 저장소(Repository)를 통해서만 한다.
- 기기 설정: `AppSettings`(App Group UserDefaults, `@Observable`). 위젯·Intent와 공유.
- 화면 상태: 각 View의 `@State`.

## 쓰기 경로와 권한
모든 쓰기는 Repository → `WritePermissionChecking` 검사 → 저장. 공유받은 읽기 전용 반려동물은 `CloudKitPermissions`(= `canUpdateRecord`)가 막고, 전체 삭제 유예 중에는 `ReadOnlyPermissions`가 모든 쓰기를 막는다. UI의 버튼 숨김은 보조 수단이다.

## 주입 가능한 경계
| 경계 | 구현 | 교체 방법 |
|---|---|---|
| 시간 | Repository `now: () -> Date` | 테스트에서 고정 시각 |
| 저장소 | `PersistenceController(mode:)` | `.inMemory` |
| 알림 | `NotificationService` (계획은 순수 함수 `NotificationPlanner`) | 계획 함수 단위 테스트 |
| 구매 | `PurchaseService` (StoreKit 2) | StoreKit 설정 파일 `Config/KkoriNote.storekit` |
| AI | `AIService` (URL은 Info.plist) | URL 비우면 기능 숨김 |
| 네트워크 상태 | `NetworkMonitor` | — |

## 오류 처리 원칙
- 저장 실패는 화면 알림("저장하지 못했어요")으로, 읽기 전용은 별도 문구로 구분한다.
- 동기화 오류는 `SyncMonitor`가 사용자 문장으로 바꿔 설정 > 동기화에 보여준다. 로컬 데이터는 항상 보존된다.
- AI 실패는 크레딧 미차감 + 기본 요약 대체.
- 로그·분석에 기록 내용을 넣지 않는다.

## 프로세스 간 데이터
위젯·App Intent는 같은 SQLite 파일을 CloudKit 없이 연다(`extensionReader`, transaction author `extension`). 앱은 원격 변경 알림·활성화 시 영구 이력에서 `extension` 트랜잭션을 병합하고, CloudKit 미러링이 이를 내보낸다.

## 환경
| 구성 | Bundle ID | 비고 |
|---|---|---|
| Debug | `ai.breadlab.kkorinote.dev` | 표시 이름 "꼬리노트 Dev", 같은 CloudKit 컨테이너의 Development 환경 |
| Release | `ai.breadlab.kkorinote` | Production |
| 위젯 | `<앱 ID>.widgets` | |
