# 예상 화면 목업 (Screen Mockups) 설계

- 날짜: 2026-10-17
- 상태: 검토 대기
- 상위 작업: "출시 전 완성" 3단계 중 1단계 (화면 이미지 → 문서 → 개발)

## 목적

내부 검토용. 현재 SwiftUI 코드가 그리는 화면을 한눈에 보고, 빠진 기능·고칠 화면을 찾아 다음 단계(문서, 개발)의 입력으로 쓴다.

**성공 기준**
1. 아래 "화면 목록"의 모든 화면이 아이폰 프레임 목업으로 한 페이지에 있다.
2. 각 목업에 화면 ID, 구현 파일, 추적표 상태(✅🟢🟡⛔)가 붙어 있다.
3. 같은 목업이 화면별 PNG로 레포에 저장돼 있다.
4. 목업 내용(문구·섹션 순서·버튼)은 해당 SwiftUI 코드와 일치한다. 코드에 없는 요소를 지어내지 않는다.

## 제약

- 이 환경에서 iOS 빌드·시뮬레이터 금지 → 실제 스크린샷 불가. 코드를 읽고 HTML/CSS로 재현한다.
- 목업은 실제 앱과 픽셀 단위로 같지 않다. 페이지 상단에 이 사실을 명시한다.

## 방식

- **기준 코드:** `KkoriNote/Features/**`의 View 본문. 문구는 코드의 한국어 문자열(`Localizable.xcstrings` ko)을 그대로 쓴다.
- **샘플 데이터:** `DemoData`(데모 콩이·데모 두부, 신장 보조제, 신장 재검 예약, 체중 기록) 기준. 목업에서는 "데모 " 접두어를 뺀다.
- **스타일:** iOS 기본 모양(그룹 리스트, 카드, 하단 탭 4개, 내비게이션 바)을 CSS로 흉내 낸다. 색은 `DESIGN_SYSTEM.md` 토큰(Accent #B4582B, systemGroupedBackground 등). 아이콘은 SF Symbols 대신 유사한 인라인 SVG 또는 이모지. 라이트 모드만.
- **프레임:** 390×844pt(iPhone 기본 크기) 기준.
- **상태 변형:** 기본 상태 1장. 빈 상태는 홈·타임라인·약 목록만 추가.
- **미구현 화면:** 그리지 않고 회색 자리표시 카드에 "⛔ 미구현 — FR-xxx"만 표시.

## 산출물

| 경로 | 내용 |
|---|---|
| `docs/design/mockups/index.html` | 전체 목업 한 페이지(외부 의존성 없는 단일 HTML). 탭별 섹션 + 목차 |
| `docs/design/screens/<화면ID>-<이름>.png` | 화면별 PNG (2배율) |
| `docs/design/WIREFRAMES.md` | 기존 ASCII 와이어프레임 아래에 목업 링크·PNG 목록 추가 |

검토 편의를 위해 `index.html`을 비공개 Artifact로도 게시해 링크를 준다.

PNG 렌더링: 헤드리스 브라우저로 `index.html`의 각 프레임 요소를 스크린샷한다. 구체 도구는 구현 계획에서 정한다.

## 화면 목록 (목업 54개 + 미구현 자리표시 2개)

| 그룹 | 화면 ID · 이름 (코드) |
|---|---|
| 시작 | S-01 소개 (IntroStep) · S-02 개인정보 원칙 (PrivacyStep) · S-03a 반려동물 기본 (PetBasicsStep) · S-03b 상세 (PetDetailsStep) · S-03c 사진 (PetPhotoStep) · S-04 분석·광고 동의 (ConsentStep) · 앱 잠금 (LockScreen) |
| 홈 | S-10 홈 (HomeView) · S-10 빈 상태 · 빠른 기록 되돌리기 토스트 · 여러 반려동물 선택 (PetMultiPicker) |
| 타임라인 | S-20 타임라인 (TimelineScreen) · S-20 빈 상태 · S-23 필터 (TimelineFilterMenu) · S-21 유형 선택 (EntryKindPicker) · S-21 기록 입력 (EntryEditorView, 식사 예시) · S-22 기록 상세 (EntryDetailView) · S-25 첨부 뷰어 (AttachmentViewer) · 태그 관리 (TagManagerView) |
| 건강 | S-30 건강 허브 (HealthHubView) · 유형별 이력 (KindHistoryView) · S-40 약 목록 (MedicationListView) · S-40 빈 상태 · S-41 약 상세 (MedicationDetailView) · S-42 약·일정 편집 (MedicationEditorView + ScheduleBuilder) · 알림 권한 안내 (NotificationPrimer) · S-46 일정 캘린더 (ScheduleCalendarView) · S-43 일정 상세 (AppointmentDetailView) · 일정 편집 (AppointmentEditorView) · S-47 방문 완료 (VisitCompletionSheet) · 자유 알림 편집 (ReminderEditorView) · S-48 체중 그래프 (WeightChartView) · S-50 병원 목록 (ProviderListView) · 병원 편집 (ProviderEditorView) |
| 더보기 | S-60 더보기 (MoreView) · S-61 반려동물 목록 (PetListView) · S-62 프로필 (PetProfileView) · S-63 프로필 편집 (PetEditorView) · 추모 모드 (MemorialSheet) · 반려동물 삭제 (DeletePetSheet) · S-70 리포트 (ReportsView) · S-72 PDF 설정 (ReportBuilderView) · S-73 미리보기 (ReportPreview) · S-74 AI 기능 (AIFeatureView) · S-75 AI 동의 (AIConsentView) · 메모 구조화 (NoteStructuringView) · S-80 공유 관리 (PetSharingView) · S-90 Pro (PaywallView) · S-91 설정 (SettingsView) · 알림 설정 (NotificationSettingsView) · S-92 동기화 상태 (SyncStatusView) · 데이터 설정 (DataSettingsView) · S-93 휴지통 (TrashView) · S-95 전체 삭제 (DeleteAllDataSheet) |
| 미구현 자리표시 | FR-SYN-03 저장되지 않은 기록 보관함 · FR-SYN-04 iCloud 계정 변경 데이터 분리 |

IA의 S-44/45(예방접종 목록·상세), S-49(측정 목록)는 코드에서 KindHistoryView·EntryDetailView로 처리된다. 구현 단계에서 실제 진입 경로를 확인해 표기한다. 오픈소스 고지(OpenSourceNoticesView)는 단순 텍스트라 제외한다.

## 범위 밖

다크 모드, iPad 레이아웃, 위젯, 애니메이션·인터랙션, 영문 화면, App Store 스크린샷 규격.

## 검증

- 화면 목록 대비 목업·PNG 개수 일치 확인(스크립트로 개수 비교).
- 화면마다 기준 View 파일을 다시 읽고 섹션 제목·버튼 문구를 대조(샘플 10개 이상 무작위 재점검).
- 목업 페이지를 브라우저에서 열어 깨짐 없는지 확인.
