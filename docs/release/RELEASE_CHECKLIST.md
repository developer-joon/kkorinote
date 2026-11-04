# 출시 체크리스트 (RELEASE_CHECKLIST)

체크 항목만 둔다. 단계별 방법·완료 확인·장애 대응은 [운영 런북](RUNBOOK.md).

## 소유자 작업 (Claude가 대신할 수 없음)
- [ ] Xcode 자동 서명으로 iOS 개발·배포 인증서, App ID(`ai.breadlab.kkorinote`, `.dev`, `.widgets`), App Group, iCloud 컨테이너, Push, Time Sensitive Notifications 생성 승인 → [런북 §1.1](RUNBOOK.md)
- [ ] CloudKit Dashboard: Development에서 전체 흐름 확인 후 스키마를 Production으로 배포 → [런북 §1.2](RUNBOOK.md)
- [ ] App Store Connect: 앱 레코드(이름 꼬리노트/KkoriNote 확보 확인), SKU, 비소모성 상품 `ai.breadlab.kkorinote.removeads`(광고 제거, ₩4,900), 출시 지역에 유럽(EEA)·영국·스위스 포함, EU 판매자(DSA) 신고 → [런북 §1.3](RUNBOOK.md)
- [ ] 유료 앱 계약·세금·은행, Small Business Program 신청
- [ ] 상표 조회(KIPRIS), 도메인 결정(`kkorinote.com` 미등록 확인 2026-10-14)
- [ ] 개인정보처리방침·이용약관·지원 페이지 게시(`breadlab.ai/kkorinote/*`), 법률 검토(유럽·영국 이용자 GDPR 내용 포함) → [런북 §1.7](RUNBOOK.md)
- [ ] 앱 아이콘 최종 확정 (초안 라이트·다크·틴트 1024px 들어 있음, 원본 `docs/design/icon/`) → `KkoriNote/Resources/Assets.xcassets/AppIcon.appiconset`
- [ ] 광고: AdMob 계정·앱·광고 단위 2개 → `KkoriAdUnits` Info.plist(앱 ID·SDK는 들어 있음), `app-ads.txt` 게시·앱 확인, AdMob 유럽 규정(GDPR) 메시지 게시, SDK 데이터 수집 감사 후 개인정보 라벨 갱신 (1.0에 광고 포함, 2026-11-01 소유자 결정) → [런북 §1.6](RUNBOOK.md)

## 출시 전 확인
- [ ] [런북 §5](RUNBOOK.md) "출시 전에 결정·확인할 것" 모두 처리

## 빌드·제출
- [ ] `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` 올리기
- [ ] Release Archive (Xcode > Product > Archive) → 검증 → TestFlight 업로드
- [ ] TestFlight 내부 테스트: TEST_PLAN P0·P1 전체
- [ ] 외부 테스트(베타 심사) 20~50명, 피드백: TestFlight 스크린샷 피드백 + 지원 메일. 차단 기준: 데이터 손실, 투약 알림 누락·중복, 결제·복원 실패, 크래시율 0.2% 초과
- [ ] 스크린샷(6.9", 13" iPad), 메타데이터 ko/en (`docs/product/APP_STORE.md`)
- [ ] App Privacy 응답, 연령 등급 설문, 수출 규정(비면제 암호화 없음)
- [ ] 심사 메모: 데모 데이터(설정 > 버전 5회 탭), 공유·광고 제거 구매 접근 방법, 계정 삭제 = "모든 데이터 삭제"
- [ ] 단계적 출시(7일) 켜기

## 출시 후 모니터링
| 항목 | 도구 | 임계값 |
|---|---|---|
| 크래시 | Xcode Organizer | 크래시 없는 세션 < 99.8% |
| 결제 | App Store Connect 판매 리포트 | 환불률 급증 |
| 동기화 | 고객 문의 | "동기화 문제" 문의 증가 |

## 롤백·차단
- 광고: 게이트웨이가 없어 원격으로 끌 수 없다. 수정 빌드로 대응한다.
- 앱: 단계적 출시 일시 정지 → 수정 빌드 긴급 심사 요청. → [런북 §4](RUNBOOK.md)
