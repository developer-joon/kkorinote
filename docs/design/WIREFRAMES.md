# 와이어프레임 (WIREFRAMES)

소유자 결정(2026-10-14)으로 별도 시안 대신 실제 SwiftUI 화면을 먼저 구현했다. 화면 ID는 [IA](INFORMATION_ARCHITECTURE.md)와 같다. 고해상도 확인은 Xcode 미리보기(`AppEnvironment.preview()` 샘플 데이터) 또는 실기기에서 한다.

```
S-10 홈                                S-41 약 상세
┌──────────────────────────┐          ┌──────────────────────────┐
│ 꼬리노트                  │          │ < 신장 보조제       편집 │
│ (전체)(콩이)(두부)(+)      │          │ 반려동물  두부            │
│ 오늘 할 일          1/3   │          │ 1회 용량  1 포            │
│ ○ 08:00 두부 · 신장보조제 │          │ 일정      매일 08:00,20:00│
│ ✓ 08:00 콩이 · 심장약 완료│          │ 오늘                      │
│ 빠른 기록                 │          │ ✓ 08:00 엄마 08:02  완료  │
│ [식사][산책][배변][물][…] │          │ ○ 20:00                   │
│ 다가오는 일정             │          │ 최근 30일  완료율 93%     │
│ 💉 콩이 · DHPPL  D-5      │          │ 10/13  ⚠누락 1   1/2      │
│ 최근 기록                 │          │ 고지: 기록 도구이며…      │
└──────────────────────────┘          └──────────────────────────┘
```

주요 화면 구현 파일: 온보딩 `Features/Onboarding`, 홈 `Features/Home`, 타임라인 `Features/Timeline`, 기록 입력 `Features/Entry`, 약 `Features/Medication`, 병원·일정 `Features/Vet`, 체중 `Features/Weight`, 리포트 `Features/Reports`, 공유 `Features/Sharing`, Pro `Features/Paywall`, 설정 `Features/More`, AI `Features/AI`.
