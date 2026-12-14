# 디자인 시스템 (DESIGN_SYSTEM)

- 구현: `KkoriNote/DesignSystem/` (Tokens.swift, Components.swift, Toast.swift), `Assets.xcassets/AccentColor`

## 색
| 토큰 | 라이트 | 다크 | 용도·대비 |
|---|---|---|---|
| Accent | #B4482F | #F0A07A | 주 행동·선택 표시. 흰 배경 5.4:1, 크림 배경 5.0:1, #1C1C1E 배경 8.1:1 (WCAG AA) |
| screenBackground | 크림 #FBF7F1 | systemGroupedBackground | 화면 배경. 탭 첫 화면 목록은 `diaryListBackground()` |
| cardBackground | #FFFFFF | secondarySystemGroupedBackground | 카드 |
| 기록 종류 색 | 진한 색 + 파스텔 배경 | 파스텔 + 진한 색 35% | `EntryKindStyle.swift` (`tint`, `tintBackground`). 식사 살구, 산책 연두, 물 하늘, 배변 모래, 체중·측정 연보라, 증상 장미, 미용 분홍, 접종·병원·투약 청록, 메모 회갈색. 아이콘 대비 4:1 이상(비텍스트 기준 3:1) |
| 상태 | green / orange / red / secondary | 시스템 | 항상 아이콘 + 텍스트와 함께(색만으로 구분 금지) |

## 타이포그래피
시스템 텍스트 스타일만 사용(Dynamic Type 자동 대응), 탭 전체에 둥근 글꼴(`.fontDesign(.rounded)`): largeTitle(온보딩), title2/3(섹션 제목), headline, body, subheadline, caption. 숫자는 필요한 곳에 monospacedDigit.

## 간격·모양
Spacing xs 4 · s 8 · m 12 · l 16 · xl 24 · xxl 32. Radius card 16 · chip 12. 최소 터치 영역 44pt.

## 컴포넌트
| 이름 | 용도 |
|---|---|
| PetAvatar | 사진 또는 종류 아이콘 원형 |
| EmptyStateView | 빈 상태 한 줄 설명 + 주 행동 1개 |
| StatusLabel | 상태 칩(아이콘+텍스트+색) |
| MedicalDisclaimer | 건강 화면 하단 고지 |
| OfflineBanner / ReadOnlyBanner / DeletionPendingBanner | 전역 상태 |
| Toast | 빠른 기록 되돌리기·편집, VoiceOver 즉시 안내 |
| MultiChoice / FlowLayout | 증상·미용·태그 칩 |
| card() | 카드 모디파이어 |

## 원칙
- 포근하고 깔끔한 다이어리(1.1): 따뜻하지만 유아적이지 않게, 일러스트 대신 SF Symbols, 반려동물 사진 중심.
- 다크 모드: 모든 색이 시스템 의미 색 또는 다크 변형을 가진다.
- Reduce Motion: 기본 애니메이션만 사용(시스템이 줄임).
- 파괴적 동작: 빨간 버튼 + 영향 범위 숫자 + 확인.
