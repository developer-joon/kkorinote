# 출시 완성 계획 (Release Completion)

- 목표: 소유자 작업(계정·배포·광고 SDK) 외에 코드로 할 수 있는 남은 기능·버그를 끝낸다.
- 기준: [개발자 가이드 §8](../../guide/DEVELOPER_GUIDE.md), [TRACEABILITY](../../testing/TRACEABILITY.md), [런북 §5](../../release/RUNBOOK.md).
- 제약: 이 환경에서 iOS 빌드 금지. 로직은 `KkoriKit` 에 두고 `swift test` 로 검증한다. 앱 화면 변경은 기존 패턴을 따르고 "컴파일 미확인"으로 보고한다.

## 작업

| # | 작업 | 검증 |
|---|---|---|
| 1 | 예약 알림 탭 → 예약 상세 (`DeepLinkView` 예약 분기) | 코드 리뷰, 소유자 빌드 |
| 2 | 결제 화면을 더보기에서 푸시로 열 때 "닫기" 숨김 | 코드 리뷰 |
| 3 | FR-PET-05 주치의: `CDPet.primaryProviderID` 추가, 프로필·편집·리포트 표시 | `swift test` (저장·삭제된 병원 처리) |
| 4 | FR-WGT-07 기타 측정값 그래프: 도메인 `MeasurementSeries` + 화면 + 건강 허브 메뉴 | `swift test` (이름별 묶기·정렬·제외) |
| 5 | 앱 아이콘 라이트·다크·틴트 1024px | PNG 크기·투명도 검사 |
| 6 | FR-SYN-04 계정 변경 시 안내 + 전체 내보내기 바로가기 | 코드 리뷰 |
| 7 | 문서·목업·추적표 갱신, 문자열 카탈로그 en 번역 | `check_docs.py`, `check_mockups.py`, xcstrings JSON 검사 |
| 8 | FR-SYN-03 보관함: 내보내기 이벤트의 권한 오류 레코드를 기록과 대조해 기기 로컬 파일로 사본 보관 | `swift test` (RejectedRecordTests, UnsavedRecordTests) |
| 9 | FR-SYN-04 보강: 실행 사이 계정 변경 감지, 알림에서 내보내기 | 코드 리뷰 |

처음에는 FR-SYN-03을 범위에서 뺐다가, CloudKit 부분 실패 오류에 레코드 ID가 들어 있어 실기기 없이도 대조 로직을 테스트할 수 있다는 것을 확인하고 추가했다(2026-11-01).
