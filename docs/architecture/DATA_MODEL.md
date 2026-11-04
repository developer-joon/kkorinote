# 데이터 모델 (DATA_MODEL)

- 정의: `KkoriKit/Sources/KkoriPersistence/Model/ManagedModel.swift` (코드로 정의), 클래스: `Entities.swift`
- 상태: 코드 대조 (2026-11-01). 속성 추가 절차는 [개발자 가이드 §5.3](../guide/DEVELOPER_GUIDE.md).
- CloudKit 규칙: 모든 속성 optional/기본값, unique constraint 없음, 모든 관계 optional + inverse, ordered 관계 없음, Deny 삭제 규칙 없음.

## 공통 필드
`id`(UUID), `createdAt`, `updatedAt`, `deletedAt`(soft delete). 날짜만 의미 있는 값은 `yyyy-MM-dd` 문자열(`LocalDate`).

## 엔터티

| 엔터티 | 주요 속성 | 관계 | 비고 |
|---|---|---|---|
| CDPet | name, speciesRaw, speciesOther, breed, sexRaw, neuterRaw, birthDate, birthDateEstimated, adoptionDate, homeTimeZoneID, statusRaw(active/memorial), memorialDate, photo(외부 저장), registrationNumber·microchipNumber·insuranceInfo, allergies/conditions/cautions(JSON 배열), heatTrackingEnabled, sortOrder, primaryProviderID(주치의, 같은 반려동물의 CDProvider.id) | entries, medications, appointments, providers, tags, reminders (cascade) | 공유 단위(CKShare 1개) |
| CDEntry (TimelineEntry) | kindRaw, payload(JSON `EntryPayload`), occurredAt, note, searchText(비정규화), authorName, updatedBy, revision, changeLog(JSON 최근 20건), clientRequestID | pet, attachments(cascade), tags(N:M) | 체중·접종·방문·투약 사본도 기록으로 저장(단일 원천) |
| CDMedication | name, typeRaw, doseAmount, doseUnit, routeRaw, startDate, endDate, note, photo(외부 저장, 현재 UI 없음), tracksStock, stockQuantity, refillAlertDays(기본 7) | pet, schedules, doseEvents | |
| CDDoseSchedule | rule(JSON `RecurrenceRule`), startDate, endDate, reminderOffsets | medication | 규칙 변경 = 기존 종료 + 새 일정 |
| CDDoseEvent | id(결정적), scheduleID, scheduledAt, statusRaw(done/skipped), completedAt, completedBy, skipReason, note | medication | 타임라인 사본 CDEntry(kind dose, clientRequestID = 이벤트 ID) |
| CDAppointment | typeRaw, title, scheduledAt, note, repeatMonths, reminderOffsets, statusRaw(기본 scheduled), visitEntryID | pet, provider | 완료 시 방문 기록 + 다음 반복 생성 |
| CDProvider | name, phone, address, veterinarian, note | pet, appointments | 공유 단위를 지키려 반려동물별로 둔다 |
| CDAttachment | data(외부 저장), thumbnail, contentType, documentTypeRaw, documentDate, title | entry | HEIC 재인코딩으로 위치정보 제거 |
| CDTag | name | pet, entries | |
| CDReminder | title, fireAt, repeatRaw, reminderOffsets, isDone, note | pet | 자유 일정 |
| CDAccountSettings | appAccountToken(1.0 미사용, 추가만 허용이라 유지), deletionRequestedAt | — | 개인 저장소에만, 여러 개면 가장 이른 것만 남김 |

## 인덱스·조회
조회는 `deletedAt == nil AND pet.deletedAt == nil` + 정렬. 타임라인은 `occurredAt` 내림차순, 날짜 섹션은 계산 속성 `dayIdentifier`. 기록 1만 건 이상에서 성능 측정 후 Core Data 인덱스(fetch index) 추가 여부 결정 [검증 필요: 실기기 계측].

## 중복 방지
- 기록: `clientRequestID` (저장 버튼 1회 = 1 ID).
- 투약: `DoseEventID.make(scheduleID, scheduledAt)` (SHA-256 기반 UUID).
- 동기화 후 `Deduplicator`가 같은 ID를 합친다(완료 > 건너뜀, 이른 완료 유지).

## 삭제 정책
| 대상 | 방식 | 보존 |
|---|---|---|
| 기록·반려동물·약·예약·병원·첨부 | soft delete → 휴지통 | 30일 후 `TrashRepository.purge` (앱 활성화 시) |
| 투약 완료 취소 | 즉시 삭제(이벤트 + 사본) | — |
| 전체 데이터 삭제 | 7일 유예 후 CloudKit 영역 purge + 로컬 삭제 + 서버 원장 삭제 | — |

## 마이그레이션
속성·엔터티 추가만 허용(경량 마이그레이션, CloudKit 스키마도 추가만 가능). 이름 변경·삭제는 새 모델 버전 + ADR. 운영 CloudKit 스키마 배포 전 Development 환경에서 전체 흐름 검증(소유자 작업).

## 서버(선택 게이트웨이, D1)
`event_counts`(익명 통계). AI용 표(`requests`, `result_cache`, `entitlements`)는 1.0에서 쓰지 않는다. 정의: `server/ai-gateway/schema.sql`.
