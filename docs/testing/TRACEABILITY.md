# 요구사항 추적표 (TRACEABILITY)

- 기준: [FEATURE_SPEC](../product/FEATURE_SPEC.md), 2026-10-14 커밋 기준, 2026-11-01 출시 완성 작업 반영
- 상태: ✅ 구현 + 자동 테스트 · 🟢 구현(컴파일 확인, 수동 테스트 필요) · 🟡 부분 구현 · ⛔ 미구현 · 👤 소유자 작업
- 테스트: D = KkoriDomainTests, P = KkoriPersistenceTests, G = server/ai-gateway/test, M# = TEST_PLAN 수동 항목

| 영역 | ID | 상태 | 구현 위치 | 테스트 |
|---|---|---|---|---|
| 공통 | FR-COM-01 멱등 저장 | ✅ | EntryRepository.create, Deduplicator | P |
| | FR-COM-02 휴지통 30일 | ✅ | TrashRepository, TrashView | P, M7 |
| 온보딩 | FR-ONB-01~07 | 🟢 | Features/Onboarding | M1 |
| | FR-ONB-08 초대 링크 첫 실행 | 🟢 | SceneDelegate, AppEnvironment.acceptShare | M6 |
| 반려동물 | FR-PET-01~04, 06, 09 | 🟢 | Features/Pets, PetRepository | P(한도·추모), M1 |
| | FR-PET-05 주치의 병원 연결 | ✅/🟢 | `CDPet.primaryProviderID`, PetRepository.setPrimaryProvider, 프로필·편집·리포트 첫 장 | P(PrimaryProviderTests, 내보내기) |
| | FR-PET-07 추모 모드 | 🟢 | MemorialSheet, 알림·오늘 할 일 제외 | P, M13 |
| | FR-PET-08 삭제 영향·복구 | ✅ | DeletePetSheet, PetRepository.impact | P, M7 |
| 기록 | FR-ENT-01~06, 08 | ✅/🟢 | Features/Entry, Timeline, QuickLogBar | D, P, M2 |
| | FR-ENT-07 태그 | ✅ | TagRepository, TagViews | P |
| 약 | FR-MED-01~02, 04~06, 08~12 | ✅/🟢 | Features/Medication, DosePlanner, DoseRepository | D, P, M3 |
| | FR-MED-03 거주 시간대·두 시각 표시 | ✅ | ScheduleCalculator, DoseRow.homeTimeText | D, M4 |
| | FR-MED-07 다른 돌봄자 완료 시 알림 정리 | 🟢 | NotificationService.removeDeliveredForRecordedDoses | M6 (지연 측정) |
| 병원 | FR-VET-01~05 | ✅/🟢 | Features/Vet, AppointmentRepository | P, M12 |
| | FR-VET-06 비용 합계 | 🟢 | ReportData.vetCostTotals | — |
| 체중 | FR-WGT-01~06 | ✅/🟢 | WeightChartView, WeightTrend | D, M10 |
| | FR-WGT-07 기타 측정값 그래프 | ✅/🟢 | MeasurementSeries, MeasurementChartView (건강 > 기타 측정) | D(MeasurementSeriesTests) |
| 첨부 | FR-ATT-01~04, 06, 08, 09 | 🟢 | Features/Attachments, ImageProcessing | P(개수), M11 |
| | FR-ATT-05/07 업로드 재시도·iCloud 용량 | 🟢 | CloudKit 엔진 + SyncMonitor 문구 | M(성능) |
| | 1.1 작성 중 사진 첨부·타임라인 썸네일 | 🟢 | PendingPhotosSection, EntryEditorView.save, EntryRow | M11 |
| 리포트 | FR-RPT-01~09 | ✅/🟢 | Features/Reports, VetReportRenderer, ExportBuilder, CSV | P(CSV·내보내기), M9 |
| 알림 | FR-NTF-01~10 | ✅/🟢 | NotificationService, ScheduleNotifications, NotificationSettingsView | D(60개), M3, M4 |
| | 알림 탭 → 화면 이동 (예약) | 🟢 | DeepLinkView 예약 분기 → AppointmentDetailView (2026-11-01 수정) | M12 |
| 공유 | FR-SHR-01~03, 05~07 | 🟢 | ShareService, SharingViews | M6 |
| | FR-SHR-04 초대 7일 만료 | 🟡 | 소유자 기기가 대기 참여자를 처음 본 시각 기준(앱 수준) | M6 |
| | 공유 링크 생성(저장된 공유 전달)·수락 전 초대자 이름 대체 | 🟢 | ShareService.share, participants(of:) (2026-12-15 수정) | 실기기 M6 |
| 동기화 | FR-SYN-01, 02, 05 | ✅/🟢 | NSPersistentCloudKitContainer, Deduplicator, SyncMonitor | P(병합) |
| | FR-SYN-03 권한 회수 중 작성분 보관함 | ✅/🟢 | RejectedRecords(권한 오류 레코드 추출·대조), UnsavedRecordStore, UnsavedRecordsView | P(RejectedRecordTests, UnsavedRecordTests), 실기기 M6. 범위: 보기만으로 바뀐 뒤 작성분(공유 중지·제외는 제외) |
| | FR-SYN-04 iCloud 계정 변경 시 데이터 분리 선택 | ✅/🟢 | 실행 중·실행 사이 계정 변경 감지(AccountIdentity) → 알림에서 전체 데이터 내보내기 선택. 다른 계정 데이터는 CloudKit 컨테이너가 계정별로 분리 | P(AccountIdentityTests), 실기기 |
| 홈·위젯 | FR-HOM-01~06 | 🟢 | HomeView, KkoriWidgets, Shared/KkoriIntents, AppShortcuts | M14, M15 |
| | 1.1 큰 사진 헤더·다이어리 색 | 🟢 | PetHeroHeader, HomeSummary, EntryKindStyle | D(HomeSummaryTests), 실기기 |
| | 1.1 타임라인 다가오는 일정(7일) | 🟢 | TimelineUpcomingSection, UpcomingWindow | D(HomeSummaryTests) |
| 설정 | FR-SET-01~10 | 🟢 | SettingsView, DataSettingsView, AppLock, NotificationSettingsView | P(삭제 유예), M7, M16 |
| 결제 | 광고 제거 1회 구매 (ADR-0007, FR-IAP-01~05 대체) | 🟢 1.0 숨김(ADR-0008) | PurchaseService(`isOffered = false`), RemoveAdsView, Config/KkoriNote.storekit | M5 |
| | 광고 제거 안내 (ADR-0007) | ✅/🟢 1.0 숨김(ADR-0008) | RemoveAdsPrompt(30일 빈도), ReportsView.offerRemoveAds | D(RemoveAdsPromptTests), M21 |
| AI | FR-AI-01~10 | 제거 | 1.0 범위 밖 (ADR-0007) | — |
| 광고 | FR-ADS-01~04, 06 | 🟢 | AdBanner, AdSDK, KkoriAdUnits (Debug는 테스트 배너) | M21, 👤 app-ads.txt·앱 확인 |
| | 유럽·영국·스위스 광고 동의 (ADR-0007) | 🟢 | AdConsent(UMP SDK), 설정 > 광고 개인정보 설정 | M21 (실행 인자 -KkoriUMPDebugEEA) |
| | FR-ADS-05 원격 끄기 | ⛔ | 게이트웨이 미배포 (ADR-0007) | — |
| 비기능 | NFR-01 오프라인 | 🟢 | 로컬 우선 저장 | M8 |
| | NFR-02 성능 | 🟡 | 섹션 fetch·배치 크기 적용, 계측 전 | 성능 측정 |
| | NFR-06 접근성 | 🟡 | 44pt, 아이콘+텍스트 상태, VoiceOver 라벨·사용자 동작 일부 | M17 |
| | NFR-07 지역화 | ✅ | String Catalog ko/en, 복수형 | M18 |
| | NFR-08 개인정보 | ✅ | 분석 화이트리스트, 로그 없음 | G |
| | NFR-09 비밀키 없음 | ✅ | 앱에 키 없음 | — |
| 출시 | 앱 아이콘 | 🟢 | AppIcon.appiconset 라이트·다크·틴트 1024px (원본 `docs/design/icon/`). 👤 최종 디자인 확정 | — |
| Gate 2 | 와이어프레임·고해상도 시안 | 🟡 | 소유자가 코드 우선으로 결정, 구현 화면이 시안을 대신 | — |
