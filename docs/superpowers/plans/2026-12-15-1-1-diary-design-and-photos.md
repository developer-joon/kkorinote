# 1.1 다이어리 디자인 · 사진 · 다가오는 일정 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 1.1에서 앱을 "포근하고 깔끔한 다이어리" 느낌으로 바꾸고, 작성 중 사진 첨부·타임라인 썸네일·타임라인 다가오는 일정을 넣는다.

**Architecture:** 색·글꼴은 `DesignSystem`과 `AccentColor`에서 한 번에 바꾸고, 기록 종류별 색은 `EntryKind` 확장 하나로 모은다. 날짜 계산처럼 검증할 수 있는 로직은 `KkoriDomain`에 순수 함수로 두고 `swift test`로 고정한다. 첨부 저장은 기존 `env.attachments.add`를 그대로 쓰고 모델은 바꾸지 않는다.

**Tech Stack:** SwiftUI(iOS 18+), Core Data + CloudKit, Swift Testing/XCTest(KkoriKit 패키지).

**Spec:** `docs/superpowers/specs/2026-12-15-photos-and-upcoming-design.md` + 디자인 선택안(캔버스 https://claude.ai/artifact/5ZHV1Wx2R9f14GVPV24ADV 의 "선택안 · 크림 다이어리 + 큰 사진").

## Global Constraints

- 브랜치 `feature/1-1-diary`에서 작업한다. 1.0(빌드 4) 심사 중이므로 master에 머지하거나 심사에 제출하지 않는다.
- Core Data 모델 변경 없음.
- 새 화면 문구는 모두 `KkoriNote/Resources/Localizable.xcstrings`에 ko(기본)와 en을 넣는다.
- 로그·분석에 반려동물 이름, 약 이름, 메모 원문을 넣지 않는다.
- 색: 라이트 Accent `#B4482F`, 다크 Accent `#F0A07A`(유지), 라이트 화면 배경 `#FBF7F1`, 라이트 카드 `#FFFFFF`. 다크 배경·카드는 시스템 색 유지. 글자 대비 4.5:1 이상.
- 글꼴: 별도 글꼴 파일 없이 시스템 둥근 글꼴(`.fontDesign(.rounded)`).
- 다가오는 일정(타임라인): 지금부터 7일 안의 병원 예약(`scheduled`)과 완료 안 된 자유 일정만. 약은 넣지 않는다.
- 썸네일: 첨부 최대 3개 + 나머지 "+N".
- 건강 화면의 `MedicalDisclaimer`는 그대로 둔다.
- iOS 빌드 확인 명령(소유자가 이 작업에서 허락함): `xcodebuild -project KkoriNote.xcodeproj -scheme KkoriNote -configuration Debug -destination 'generic/platform=iOS' build -quiet` → 출력에 `error:` 없음.
- 도메인 테스트: `swift test --package-path KkoriKit` → 전부 통과.

## Review Focus

1. 작성 화면에서 사진을 고른 뒤 **취소**하면 아무것도 저장되지 않아야 한다(빈 기록·떠도는 첨부 없음). → Task 4에서 확인 단계.
2. 사진은 붙였지만 기록 저장이 **실패**하면(읽기 전용 공유 등) 사진도 붙지 않고 오류 문구가 나와야 한다. → Task 4.
3. 반려동물 사진이 **없는** 경우 큰 사진 헤더가 빈 회색 판이 아니라 종류 아이콘 + 크림 배경으로 보여야 한다. → Task 3.
4. 7일 경계: 정확히 7일 뒤 같은 시각은 포함, 7일 + 1분은 제외. 이미 지난 일정은 제외. → Task 2 테스트.
5. 입양일이 없거나 미래인 반려동물은 "함께한 지" 줄을 숨긴다. → Task 2 테스트.

---

### Task 1: 디자인 기본값 (색·배경·둥근 글꼴·기록 종류별 색)

**Files:**
- Modify: `KkoriNote/Resources/Assets.xcassets/AccentColor.colorset/Contents.json` (라이트 B4/58/2B → B4/48/2F)
- Modify: `KkoriNote/DesignSystem/Tokens.swift` (`Color.cardBackground`, `Color.screenBackground`)
- Create: `KkoriNote/DesignSystem/EntryKindStyle.swift`
- Modify: `KkoriNote/Features/Root/RootView.swift` (`MainTabView`에 `.fontDesign(.rounded)`)
- Modify: `KkoriNote/Features/Timeline/EntryRow.swift`, `KkoriNote/Features/Home/QuickLogBar.swift` (아이콘 배경을 종류 색으로)
- Modify: `docs/design/DESIGN_SYSTEM.md` (색 표·원칙)

**Interfaces:**
- Produces: `extension EntryKind { var tint: Color; var tintBackground: Color }` — Task 3·5가 쓴다.

- [ ] **Step 1: 브랜치 만들기** — `git switch -c feature/1-1-diary`
- [ ] **Step 2: 배경 색** — `screenBackground`는 라이트 `#FBF7F1`/다크 `systemGroupedBackground`, `cardBackground`는 라이트 `#FFFFFF`/다크 `secondarySystemGroupedBackground`. `UIColor { trait in … }` 동적 색으로. List 화면은 `.scrollContentBackground(.hidden)` + `.background(Color.screenBackground)`를 `MainTabView` 탭 루트에만 적용한다.
- [ ] **Step 3: 종류별 색** — `EntryKindStyle.swift`에 아래 값. `tintBackground`는 라이트 표의 배경색, 다크는 `tint.opacity(0.22)`.

| 종류 | tint(아이콘) | 라이트 배경 |
|---|---|---|
| meal | #B4482F | #FBE3D6 |
| walk | #4E7A45 | #E3EEDD |
| water | #3C6E91 | #DDEBF5 |
| potty | #8A6A38 | #F1E6D4 |
| weight, measurement | #6B4F8A | #ECE4F4 |
| symptom, heat | #A8434F | #F7DFE2 |
| grooming | #A0577F | #F4E0EC |
| vaccination, vetVisit, dose | #2F7A7A | #DCEFEE |
| note | #6B5E57 | #EFEAE6 |

- [ ] **Step 4: 적용** — `EntryRow`의 원형 아이콘 배경과 `QuickLogBar` 버튼 배경·아이콘 색을 `kind.tintBackground`/`kind.tint`로.
- [ ] **Step 5: 빌드 확인** — Global Constraints의 xcodebuild 명령, `error:` 없음.
- [ ] **Step 6: Commit** — `feat: cream diary palette, rounded type and per-kind colors`

### Task 2: 날짜 로직 (도메인, TDD)

**Files:**
- Create: `KkoriKit/Sources/KkoriDomain/HomeSummary.swift`
- Test: `KkoriKit/Tests/KkoriDomainTests/HomeSummaryTests.swift`

**Interfaces:**
- Produces:
  - `public enum UpcomingWindow { public static func contains(_ date: Date, now: Date, days: Int = 7) -> Bool }` — `now <= date && date <= now + days*86400`.
  - `public enum HomeSummary { public static func daysTogether(adoption: LocalDate?, today: LocalDate) -> Int?` — 입양일 당일 1일째, 없거나 미래면 nil. `public static func todayCounts(_ kinds: [EntryKind]) -> [(kind: EntryKind, count: Int)]` — meal, walk, water, potty 순서, 0개는 뺀다.

- [ ] **Step 1: 실패하는 테스트**
  - `contains`: now+7일 → true, now+7일+60초 → false, now−60초 → false, now → true.
  - `daysTogether`: adoption = today → 1, today−9일 → 10, nil → nil, today+1일 → nil.
  - `todayCounts([.walk, .meal, .meal, .note])` → `[(.meal,2), (.walk,1)]`, `todayCounts([])` → `[]`.
- [ ] **Step 2: 실패 확인** — `swift test --package-path KkoriKit --filter HomeSummaryTests` → 컴파일 실패(정의 없음).
- [ ] **Step 3: 구현** — 일수 차이는 `LocalDate`를 UTC 자정 `Date`로 바꿔 `Calendar(identifier: .gregorian)`의 `.day` 차이로.
- [ ] **Step 4: 통과 확인** — 같은 명령 PASS, 이어서 전체 `swift test --package-path KkoriKit` PASS.
- [ ] **Step 5: Commit** — `feat: domain helpers for upcoming window and home summary`

### Task 3: 홈 큰 사진 헤더

**Files:**
- Create: `KkoriNote/Features/Home/PetHeroHeader.swift`
- Modify: `KkoriNote/Features/Home/HomeView.swift:21-31`

**Interfaces:**
- Consumes: `HomeSummary.daysTogether`, `HomeSummary.todayCounts`, `PetAge`(기존 나이 문구), `EntryKind.tint`.
- Produces: `struct PetHeroHeader: View { let pet: CDPet; let todayKinds: [EntryKind] }`

- [ ] **Step 1: 헤더** — 높이 250pt 사진(`pet.photo`, `scaledToFill`, 아래 모서리 32pt 둥글게), 아래로 36pt 겹치는 흰 카드(모서리 22pt, 그림자 `black 12%`, 반경 20): 이름(title2, rounded), "종류 · 나이", 오늘 요약("식사 2 · 산책 1", 없으면 "오늘 기록이 아직 없어요"), `daysTogether`가 있으면 Accent 색 "함께한 지 N일째".
- [ ] **Step 2: 사진 없음** — 크림 배경 `#F3E4D8` + `PetAvatar`의 종류 아이콘(64pt, Accent).
- [ ] **Step 3: HomeView 배치** — 선택된 반려동물이 있거나 반려동물이 1마리면 ScrollView 맨 위에 헤더(`ignoresSafeArea(edges: .top)`), 이때 상단 `PetSwitcher` 인셋은 2마리 이상일 때만 헤더 아래로 옮긴다. "전체" 선택 시에는 지금 화면 그대로. 오늘 기록 종류는 `EntryRepository.timelineRequest(petIDs:)`에 오늘 0시 이후 조건을 더한 FetchRequest로.
- [ ] **Step 4: 문구 추가** — "오늘 기록이 아직 없어요", "함께한 지 %lld일째" ko/en을 xcstrings에.
- [ ] **Step 5: 빌드 확인** — xcodebuild, `error:` 없음.
- [ ] **Step 6: Commit** — `feat: home hero photo header`

### Task 4: 작성 중 사진 첨부

**Files:**
- Create: `KkoriNote/Features/Attachments/PendingPhotosSection.swift`
- Modify: `KkoriNote/Features/Attachments/AttachmentViews.swift` (`addImage` 축소 로직을 `static func prepareImage(_ data: Data, keepOriginal: Bool) async -> (stored: Data, thumbnail: Data?)?`로 빼서 두 곳이 같이 쓴다)
- Modify: `KkoriNote/Features/Entry/EntryEditorView.swift` (`formView`, `save`)

**Interfaces:**
- Produces: `struct PendingPhotosSection: View { @Binding var photos: [PendingPhoto] }`, `struct PendingPhoto: Identifiable { let id = UUID(); let stored: Data; let thumbnail: Data? }`

- [ ] **Step 1: 섹션** — 새 기록 작성 모드(`.create`)에서만 "사진" 섹션: 사진 보관함(최대 10장)·사진 촬영 버튼, 고른 사진 가로 썸네일 + 각 썸네일 삭제(x) 버튼. 저장공간 확인은 기존 `guarded`와 같은 기준(500MB). 수정 모드는 기존 `AttachmentSection(entry:)`를 그대로 보인다.
- [ ] **Step 2: 저장** — `save` 에서 기록 생성 성공 뒤 각 사진을 `env.attachments.add(to: saved, data:, thumbnail:, contentType: UTType.heic.identifier, documentType: .photo, title: nil)`. 첨부 실패는 기록을 지우지 않고 "사진 일부를 붙이지 못했어요" 알림 후 닫는다.
- [ ] **Step 3: 취소·실패** — 취소는 메모리의 사진을 버린다(저장 없음). 기록 저장이 실패하면 첨부 시도 없이 기존 오류 문구.
- [ ] **Step 4: 문구** — "사진", "사진 일부를 붙이지 못했어요" ko/en.
- [ ] **Step 5: 빌드 확인** — xcodebuild, `error:` 없음.
- [ ] **Step 6: Commit** — `feat: attach photos while writing an entry`

### Task 5: 타임라인 썸네일

**Files:**
- Modify: `KkoriNote/Features/Timeline/EntryRow.swift:36-46`

- [ ] **Step 1** — `liveAttachments`가 있으면 요약 아래 56pt 정사각 썸네일(모서리 12) 최대 3개, 4개 이상이면 세 번째 자리 다음에 "+N" 칸. 썸네일은 기존 `AttachmentThumbnail`의 이미지 로딩을 쓰되 크기 인자를 받게 `init(attachment:size:)`(기본 88)로 바꾼다. 📎 개수 라벨은 지운다. 접근성: "사진 N장" 한 줄로 합친다.
- [ ] **Step 2: 빌드 확인** — xcodebuild, `error:` 없음.
- [ ] **Step 3: Commit** — `feat: photo thumbnails in timeline rows`

### Task 6: 타임라인 다가오는 일정

**Files:**
- Create: `KkoriNote/Features/Timeline/TimelineUpcomingSection.swift`
- Modify: `KkoriNote/Features/Timeline/TimelineView.swift:115-117` (`TimelineList`의 List 맨 위)

**Interfaces:**
- Consumes: `UpcomingWindow.contains`, `AppointmentRepository.scheduledRequest(petIDs:)`, `ReminderRepository.openRequest(petIDs:)`.

- [ ] **Step 1** — `TimelineList`가 필터·검색 중이 아닐 때만(`!isFiltered`) List 첫 섹션 "다가오는 일정". 항목은 활성 반려동물의 예약(`scheduledAt`)·자유 일정(`fireAt`) 중 `UpcomingWindow.contains`인 것, 시각순. 행: 종류 아이콘, "날짜(요일) 시각", 제목, 반려동물이 여러 마리면 이름. 예약은 `NavigationLink(value: CDAppointment)` → 기존 `AppointmentDetailView`, 자유 일정은 탭 시 `ReminderEditorView`. 항목이 없으면 섹션을 만들지 않는다.
- [ ] **Step 2: 빌드 확인** — xcodebuild, `error:` 없음.
- [ ] **Step 3: Commit** — `feat: upcoming week at the top of the timeline`

### Task 7: 초대한 사람 이름이 비는 문제

**Files:**
- Modify: `KkoriNote/Services/ShareService.swift` (`participants(of:)`)

- [ ] **Step 1** — 이름 포맷 결과가 빈 문자열이면 다음 후보(이메일 → 전화 → "초대한 사람")로 넘어가게 `nilIfBlank`를 끼운다.
- [ ] **Step 2: 빌드 확인** — xcodebuild, `error:` 없음.
- [ ] **Step 3: Commit** — `fix: show a fallback name for invitees who have not accepted yet`

### Task 8: 문서·목업

**Files:**
- Modify: `docs/design/mockups/fragments/20-home.html`, `30-timeline.html` (헤더·썸네일·다가오는 일정 반영)
- Modify: `docs/testing/TRACEABILITY.md` (첨부 행에 "작성 중 첨부·타임라인 썸네일", 홈·위젯 행에 "큰 사진 헤더", 타임라인 다가오는 일정)
- Modify: `docs/design/DESIGN_SYSTEM.md` (Task 1에서 안 했으면)

- [ ] **Step 1: 고치기** — 위 파일.
- [ ] **Step 2: 확인** — `cd docs/design/mockups && ./build.sh && python3 check_mockups.py` 문제 0, `python3 docs/tools/check_docs.py` 문제 0.
- [ ] **Step 3: Commit** — `docs: mockups and traceability for the 1.1 diary design`

### Task 9: TestFlight (소유자 요청 시)

- [ ] **Step 1** — `CURRENT_PROJECT_VERSION` 6, `MARKETING_VERSION` 1.1. Release 아카이브 → `-exportArchive` 업로드(빌드 5와 같은 ExportOptions). 업로드 성공 문구 확인 후 커밋·브랜치 푸시(`git push origin feature/1-1-diary`).
