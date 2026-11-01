# 동기화 (SYNC)

- 결정: [ADR-0002](../adr/0002-local-first-core-data-cloudkit.md)

## 구조
- `NSPersistentCloudKitContainer` 저장소 2개: `private.sqlite`(내 반려동물, 개인 DB) / `shared.sqlite`(공유받은 반려동물, 공유 DB).
- 오프라인 큐: Core Data 영구 이력 + CloudKit 미러링이 내보내기를 재시도한다. 앱에는 별도 큐가 없다.
- iCloud 미로그인: 같은 파일을 로컬 모드로 연다. 로그인 후 다음 실행부터 기존 데이터가 업로드된다.

## 충돌 규칙
| 상황 | 규칙 |
|---|---|
| 같은 레코드 동시 수정 | 속성 단위 병합(`NSMergeByPropertyObjectTrumpMergePolicy`) + CloudKit 레코드 마지막 쓰기 우선. 변경 이력에 수정자 기록 |
| 같은 투약 동시 완료 | 결정적 ID로 1건, 이른 완료 유지, 완료가 건너뜀보다 우선 |
| 같은 기록 재전송 | clientRequestID로 1건 |
| 수정 vs 삭제 | 삭제(soft) 우선, 휴지통 복구 가능 |
| 권한 회수 중 오프라인 작성 | CloudKit 내보내기 이벤트의 부분 실패에서 권한 오류 레코드를 골라(`RejectedRecords`) 공유 저장소 기록과 레코드 이름으로 대조 → 사본을 기기 로컬 보관함(`UnsavedRecordStore`)에 저장, 설정 > 데이터 > 저장되지 않은 기록에서 JSON 내보내기 (FR-SYN-03) [검증 필요: 실기기 두 계정으로 권한 회수 시나리오] |
| iCloud 계정 변경 | 실행 중 `CKAccountChanged` + 실행 시 계정 식별값(`ubiquityIdentityToken` 아카이브) 비교 → 알림, 전체 내보내기 바로가기 (FR-SYN-04) |

## 공유
- 반려동물 1마리 = CKShare 1개, 공개 접근 끔, 권한 `.readWrite`(편집) / `.readOnly`(보기만).
- 초대 7일 만료: 소유자 기기에서 대기 중 참여자를 처음 본 시각을 기억하고 7일 뒤 제거.
- 공유 중지(소유자): 공유 레코드 삭제 → 참여자 기기에서 사라짐. 나가기(참여자): 공유 영역 purge.

## 알림과의 연동
원격 변경 알림 → 중복 정리 → 알림 재계산(0.8초 모음) → 다른 돌봄자가 완료한 투약의 대기·도착 알림 제거.

## 검증 필요(실기기·두 iCloud 계정)
1. 공유 생성·수락·편집·권한 변경·나가기.
2. 오프라인 편집 후 재연결 병합, 동시 투약 완료.
3. 무음 푸시로 다른 기기 알림 제거되는 지연 시간.
4. iCloud 용량 초과·로그아웃·계정 변경 메시지.
