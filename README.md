# 꼬리노트 (KkoriNote)

반려동물 건강과 일상 기록 iOS 앱. 처음이면 [개발자 가이드](docs/guide/DEVELOPER_GUIDE.md)부터. 제품 명세는 [`docs/product/PRD.md`](docs/product/PRD.md), 구현 계획은 [`docs/superpowers/plans/`](docs/superpowers/plans/), 화면 목업은 [`docs/design/WIREFRAMES.md`](docs/design/WIREFRAMES.md).

## 구조

| 경로 | 내용 |
|---|---|
| `KkoriKit/` | SPM 패키지. `KkoriDomain`(순수 로직), `KkoriPersistence`(Core Data + CloudKit) |
| `KkoriNote/` | iOS 앱 (SwiftUI) |
| `KkoriWidgets/` | 위젯 확장 |
| `Shared/` | 앱·위젯 공용 (투약 목록, App Intents) |
| `Config/` | Info.plist, 권한(entitlements), StoreKit 테스트 설정 |
| `server/ai-gateway/` | 선택 게이트웨이: 광고 원격 끄기, 익명 통계 (Cloudflare Workers + D1) |
| `docs/` | 제품·설계·아키텍처·테스트·출시 문서, ADR |

## 빌드·테스트

```bash
swift test --package-path KkoriKit          # 도메인·저장소 테스트 (macOS)
./build.sh                                   # 앱·위젯 컴파일 확인 (서명 없음)
cd server/ai-gateway && npm ci && npm test   # 게이트웨이 테스트
```

Xcode 27 / iOS 26.0+. 실기기 실행에는 팀 `47F23TM75F` 자동 서명이 필요하다.

## 처음 실행 전에 소유자가 할 일

[`docs/release/RELEASE_CHECKLIST.md`](docs/release/RELEASE_CHECKLIST.md)의 "소유자 작업" 참조. 요약:
1. Xcode에서 자동 서명으로 App ID·App Group(`group.ai.breadlab.kkorinote`)·iCloud 컨테이너(`iCloud.ai.breadlab.kkorinote`)·푸시·Time Sensitive 권한 생성 승인.
2. App Store Connect 앱 레코드. 광고 제거 상품과 유료 앱 계약은 1.0에서 하지 않는다(ADR-0008).
3. 광고 원격 끄기·통계를 쓰려면 게이트웨이 배포 후 `KKORI_AI_GATEWAY_URL` 빌드 설정 지정 (비어 있으면 둘 다 쓰지 않음).
4. AdMob 앱 확인(`app-ads.txt`)과 유럽 규정 메시지 게시. 앱 ID·광고 단위·광고 SDK는 이미 들어 있다.
