# 이벤트 분류 (EVENT_TAXONOMY)

- 구현: 앱 `KkoriNote/Services/Analytics.swift`, 서버 `server/ai-gateway/src/events.ts` (두 목록은 반드시 같게 유지).
- 원칙: 사용자·기기 식별자 없음, 속성 없음. 하루·앱 버전·이벤트별 **횟수만** 보낸다. 동의(온보딩·설정)한 경우에만. 끄면 쌓인 집계를 즉시 삭제.
- 유지율(D1/D7/D30)과 설치 수는 App Store Connect 앱 분석(사용자가 OS에서 공유 동의한 기기)으로 본다. 코호트 식별자를 만들지 않기 위해서다.

| 이벤트 | 언제 | PRD 지표 |
|---|---|---|
| onboarding_started / onboarding_completed | 온보딩 시작·완료 | 온보딩 완료율 |
| pet_created | 반려동물 추가 | 첫 반려동물 등록률 |
| first_entry_created / first_entry_within_2min | 설치 후 첫 기록(2분 이내 여부) | 첫 기록 완료율·소요시간 |
| entry_created / quicklog_used | 기록 저장 / 빠른 기록 | 주간 기록 |
| dose_completed / dose_completed_from_notification | 투약 완료(앱/알림) | 알림 완료율 |
| notification_permission_granted / _denied | 권한 응답 | 알림 설정률 |
| share_invite_started / share_accepted | 공유 시작 / 수락 | 초대·수락률 |
| report_pdf_generated / csv_exported / full_export | 리포트·내보내기 | 리포트 생성률 |
| paywall_shown / purchase_completed / purchase_pending / purchase_restored | 결제 흐름 | paywall 전환·복원 |
| deletion_requested | 전체 삭제 요청 | 운영 |
| ai_requested / ai_failed | AI 응답 성공·실패 | AI 성공률 (원가는 게이트웨이 원장) |
| sync_error | 동기화 실패 이벤트 | 동기화 오류율 |
| ad_shown | 배너 표시 | 광고 노출 |

해지율·환불률은 App Store Connect 구독 리포트, 크래시 없는 세션 비율은 Xcode Organizer로 본다.

## 운영 대시보드
`GET /v1/admin/usage` (ADMIN_TOKEN): 월간 AI 일별 호출·실패·원가·계정 수, 기능·모델별 평균 원가, 계정당 원가, 이벤트 합계.
임계값(제안): AI 일 원가 > 예산 80%, AI 실패율 > 10%, sync_error/entry_created > 0.5%.
