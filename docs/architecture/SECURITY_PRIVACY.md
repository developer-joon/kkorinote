# 보안·개인정보 (SECURITY_PRIVACY)

- 상태: 구현 반영 (2026-10-14). 개인정보처리방침은 이 문서와 실제 SDK 감사 결과로 작성한다(법률 검토는 소유자).

## 데이터 분류
| 등급 | 예 | 저장 위치 | 기기 밖 전송 |
|---|---|---|---|
| 공개 | 앱 버전 | — | 익명 통계(동의 시) |
| 일반 개인정보 | 작성자 표시 이름, iCloud 참여자 이름 | 기기, 사용자 iCloud | 공유 참여자에게만 |
| 민감(건강 관련) | 기록·투약·증상·병원·체중·첨부 | 기기(파일 보호), 사용자 iCloud | AI 사용 시 가명화된 텍스트만(동의 후) |
| 식별 | 동물등록번호·마이크로칩·보험 | 기기, 사용자 iCloud | 리포트에 기본 제외, AI로 보내지 않음 |
| 결제 상태 | 거래 ID, appAccountToken | 기기, 게이트웨이(토큰 해시) | App Store Server API 조회 |

## 위협 모델 (요약)
| 위협 | 대응 |
|---|---|
| 기기 분실·타인 열람 | iOS 데이터 보호(`completeUntilFirstUserAuthentication`), 앱 잠금(Face ID/암호), 앱 전환 화면 가리기, 잠금 화면 알림·위젯에서 약 이름 숨김(기본) |
| 공유 링크 유출 | CKShare 공개 접근 끔 → 초대된 계정만 수락, 7일 만료, 소유자 권한 회수 |
| 읽기 전용 참여자의 쓰기 | CloudKit 서버 권한 + 앱 저장소 경계 `CloudKitPermissions` |
| AI 게이트웨이 남용·비용 공격 | Apple에서 직접 조회한 구독 상태 + appAccountToken 일치, 계정 일 10회, 월 크레딧, 전역 일 예산, 원격 차단 |
| 위조된 구독 정보 | 앱이 보낸 영수증을 믿지 않고 서버가 Apple API를 TLS로 직접 조회 |
| 비밀키 유출 | 앱에 키 없음. Anthropic·App Store 키는 Workers 비밀(`wrangler secret`) |
| 로그·크래시·분석에 민감정보 | 게이트웨이는 요청 본문을 로그하지 않음, 분석은 이벤트 이름·횟수만, 크래시는 Apple(MetricKit/Organizer)만 |
| CSV 수식 주입 | `=,+,-,@` 시작 값 앞에 `'` |
| 내보낸 파일 잔존 | 임시 폴더, 공유 시트 종료 시 삭제, 24시간 지난 파일 정리, `completeFileProtection` |
| 사진 위치정보 | 저장 시 재인코딩으로 EXIF 제거 |

## Keychain
1.0은 Keychain에 저장할 비밀이 없다(자체 계정·토큰 없음). appAccountToken은 비밀이 아니라 무작위 연결 식별자이며 iCloud 개인 DB와 App Group 설정에 있다. 서버 인증 강화(App Attest) 시 키를 Keychain에 둔다.

## OWASP MASVS 점검 목록 (L1)
| 영역 | 항목 | 상태 |
|---|---|---|
| STORAGE | 민감 데이터는 앱 샌드박스·데이터 보호 | ✓ 코드 반영 |
| STORAGE | 로그에 민감 데이터 없음 | ✓ (print/log 미사용) |
| STORAGE | 키보드 캐시·스크린샷 | 앱 전환 화면 가리기 ✓ / 보안 입력 필드 대상 없음 |
| CRYPTO | 자체 암호 구현 없음 | ✓ (CryptoKit SHA-256만) |
| AUTH | 서버 인증·권한 서버 측 강제 | ✓ 게이트웨이 |
| NETWORK | TLS만, ATS 예외 없음 | ✓ |
| PLATFORM | 권한 요청은 사용 직전 | ✓ 알림·카메라·사진 |
| PLATFORM | URL 스킴·딥링크 입력 검증 | 공유 수락은 시스템 경로만 ✓ |
| CODE | 서드파티 SDK 최소화 | ✓ (광고 SDK는 계정 생성 후 감사) |
| RESILIENCE | (L1 범위 밖) | — |

## 개인정보 라벨 근거
`KkoriNote/Resources/PrivacyInfo.xcprivacy`: 추적 없음, 수집 = 구매 내역(앱 기능, 연결됨), 제품 상호작용(분석, 연결 안 됨). 광고 SDK 추가 시 해당 SDK의 매니페스트와 실제 트래픽으로 갱신. 필수 사유 API: UserDefaults(CA92.1, 1C8F.1), 파일 시각(C617.1), 디스크 공간(E174.1).
