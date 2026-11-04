# ADR-0003 자체 회원가입 없음

- 상태: 제안 · 2026-10-14

## 맥락
동기화·공유는 iCloud가 담당(ADR-0002). AI 게이트웨이와 구독 확인에만 서버 식별이 필요.

## 결정
- 앱 내 회원가입·로그인 없음. 사용자 식별은 iCloud(동기화)와 앱이 생성한 무작위 `appAccountToken`(UUID, 서버·StoreKit 연결용).
- AI 게이트웨이 요청 인증: App Attest(기기 무결성) + appAccountToken + 서버가 App Store Server API로 확인한 구독 상태.
- appAccountToken은 iCloud 개인 DB에 저장해 기기 간 동일 값 유지.

## 대안
Sign in with Apple + 자체 계정: 서버 기능 확장이 쉽지만 계정 삭제 의무(지침 5.1.1(v)), 개인정보 처리 범위, 구현량 증가.

## 결과
- "계정 삭제" 대신 "모든 데이터 삭제"(로컬 + iCloud + 서버 원장) 제공, 심사 메모에 명시.
- 1.0에서는 서버 식별을 쓰지 않는다(ADR-0007). 아래 토큰 관련 내용은 AI를 다시 넣을 때의 안이다.
- 서버는 이름·이메일을 모름. 지원 문의 시 사용자가 앱에서 지원 코드(appAccountToken 해시 앞 8자리)를 전달.
