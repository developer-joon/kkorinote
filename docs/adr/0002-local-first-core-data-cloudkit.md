# ADR-0002 로컬 우선 Core Data + CloudKit 동기화·공유

- 상태: 승인(방향) · 2026-10-14 · 세부 검증은 Gate 3 스파이크

## 맥락
- 요구: 오프라인 우선, 다기기 동기화, 반려동물 단위 공동 돌봄(소유자/편집/보기만), 건강 관련 기록의 최소 수집.
- 소유자 결정: Android 출시 계획 없음 → Apple 생태계 전용 기술 선택에 제약 없음.

## 결정
- `NSPersistentCloudKitContainer`로 private DB(내 반려동물)와 shared DB(공유받은 반려동물) 두 스토어 구성.
- 공유 단위 = 반려동물 1마리 = CKShare 1개(해당 반려동물과 하위 객체 전부).
- CKShare `publicPermission = .none`, 참여자 권한 `.readWrite` = 편집, `.readOnly` = 보기만.
- 앱 데이터 계층(Repository)에서도 권한을 검사해 UI 우회 쓰기를 막는다(서버 측은 CloudKit이 강제).
- 고유 제약 미지원 → 결정적 ID(DoseEvent) + clientRequestID 기반 병합 후 중복 제거.

## 대안
| 대안 | 장점 | 단점 |
|---|---|---|
| SwiftData + CloudKit | 최신 API, 코드 간결 | 공유 DB(CKShare) 지원 여부가 불확실 [Gate 3 스파이크에서 iOS 26/27 문서·샘플로 확인]. 지원되면 재검토 |
| CKSyncEngine + 자체 로컬 저장소 | 충돌·병합 완전 제어 | 직접 구현 범위 큼(레코드 매핑, 에셋, 공유) |
| 자체 백엔드 | Android·웹 가능, 서버 권한 제어 | 건강 기록 보관 책임, 동기화 엔진 개발, 운영비 — Android 미출시로 이점 소멸 |

## 결과
- 서버 운영비 0(데이터), 사용자 iCloud 용량 사용 → iCloud 용량 부족 UX 필요.
- 충돌은 레코드 단위 마지막 쓰기 우선 → 추가형 이벤트 모델로 충돌 면 최소화.
- 다른 돌봄자 완료 시 알림 제거는 CloudKit 원격 알림(무음) 의존 → 도달 보장 없음, 실기기 검증 필요.
- 초대 만료는 CloudKit 기본 기능이 아님 → 앱 수준 구현(FR-SHR-04) 검증 필요.
- Gate 3 스파이크 성공 기준: 두 iCloud 계정·두 기기(또는 시뮬레이터)에서 공유 생성·수락·편집·권한 변경·오프라인 병합 시연.
