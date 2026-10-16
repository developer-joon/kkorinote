# ADR-0001 최소 지원 iOS 26.0

- 상태: 제안 · 2026-10-14

## 맥락
- 2026-06-07 기준 전체 iPhone의 79%, 최근 4년 기기의 86%가 iOS 26 사용 ([Apple](https://developer.apple.com/support/app-store/), 2026-10-14 확인). iOS 27은 2026년 9월 출시되어 출시 시점에는 26+27 비율이 더 높을 것.
- 업로드 요건: Xcode 26+ / iOS 26 SDK+ 빌드(2026-04-28~). 로컬 환경은 Xcode 27.0 / iOS 27 SDK.
- 1인 개발 + 테스트 매트릭스 비용이 큼. 인터랙티브 위젯·App Intents·Swift Charts·StoreKit 2 최신 API를 분기 없이 사용하고 싶음.

## 결정
배포 대상 iOS/iPadOS 26.0. iOS 27 전용 API는 `if #available`로만 사용하고 핵심 기능에 쓰지 않는다.

## 대안
- iOS 18: 도달률 +약 15%p 추정이나 테스트·분기 비용 증가, 1.0 출시 지연.
- iOS 27: 출시 직후라 도달률 낮음.

## 결과
- 테스트 매트릭스: iOS 26.x 최소 버전 시뮬레이터 + iOS 27 최신.
- 출시 6개월 후 iOS 27 비율 확인해 상향 검토.
