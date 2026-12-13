# 꼬리노트 App Store 제출 자료 (APP_STORE)

- 상태: Gate 1 초안 (2026-10-14). 최종본은 Gate 6에서 실제 화면·SDK 감사 결과로 갱신한다.
- 근거: [App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/), [Upcoming Requirements](https://developer.apple.com/news/upcoming-requirements/) (2026-10-14 확인)

## 1. 식별 정보

| 항목 | 값 | 상태 |
|---|---|---|
| 앱 이름(ko) | 꼬리노트 | ASC 생성 시 확보 확인 [검증 필요] |
| 앱 이름(en) | KkoriNote | 동일 |
| Bundle ID | `ai.breadlab.kkorinote` | 개발 `…kkorinote.dev`, 스테이징 `…kkorinote.staging` |
| SKU | `KKORINOTE-IOS-001` (제안) | 소유자 결정 |
| CloudKit 컨테이너 | `iCloud.ai.breadlab.kkorinote` | Gate 3 |
| 카테고리 | 주: 라이프스타일 / 부: 건강 및 피트니스 [가정: 반려동물 기록이 "사람의 건강"이 아니므로 주 카테고리는 라이프스타일] | |
| 웹 도메인 | `breadlab.ai/kkorinote` (GitHub Pages) — 개인정보처리방침·약관·지원 | `kkorinote.com` 미등록 확인(2026-10-14), 구입 여부는 소유자 결정 |

웹 검색(2026-10-14)에서 "꼬리노트"·"KkoriNote" 동명 iOS 앱은 발견되지 않았다. 상표(KIPRIS)와 ASC 실제 생성 결과로 최종 확인한다.

## 2. 메타데이터 초안

### 한국어

| 필드(한도) | 초안 |
|---|---|
| 이름(30) | 꼬리노트 — 대안: `꼬리노트: 반려동물 건강수첩`(15자, 검색 키워드 포함) |
| 부제(30) | 반려동물 건강과 일상 기록 (14자) |
| 키워드(100) | `강아지,고양이,펫,건강수첩,투약,약알림,예방접종,동물병원,체중,산책,다이어리,돌봄,가족공유,멍냥` (이름·부제 단어 반복 제외) |
| 프로모션 문구(170) | 약 먹일 시간, 접종 예정일, 체중 변화까지. 가족과 함께 기록하고 병원에 갈 때 깔끔한 리포트로 보여주세요. |

설명(4,000 이내) 초안:

> 꼬리노트는 우리 아이의 건강과 일상을 빠짐없이 기록하는 반려동물 돌봄 노트예요.
>
> ■ 1탭 기록 — 식사, 산책, 배변, 물, 미용을 홈에서 바로 기록해요.
> ■ 투약 알림 — 매일·요일·간격 일정, 알림에서 바로 "투약 완료".
> ■ 예방접종·병원 — 다음 예정일 알림, 검사 결과와 영수증 보관.
> ■ 체중 그래프 — 변화를 한눈에, 잘못 입력한 값은 제외.
> ■ 가족과 함께 — 가족·펫시터를 초대해 누가 언제 기록했는지 확인.
> ■ 병원 리포트 — 기간과 항목을 골라 PDF로 공유.
> ■ 오프라인에서도 — 기록은 기기와 내 iCloud에 저장돼요.
>
> 개인정보 원칙: 건강 기록을 광고에 사용하지 않으며, 언제든 전체 내보내기·삭제할 수 있어요.
>
> 꼬리노트는 기록·알림 도구이며 수의사의 진단이나 치료를 대신하지 않습니다.
>
> 모든 기능은 무료이며 설정·반려동물 목록 화면에 광고가 표시돼요. 이용약관(EULA): [URL] · 개인정보처리방침: [URL]

### English

| Field | Draft |
|---|---|
| Name | KkoriNote — alt: `KkoriNote: Pet Health Journal` (29) |
| Subtitle(30) | **Pet Health & Daily Care Log** (27) — 원래 후보 "Pet Health & Daily Care Journal"은 31자로 한도 초과 |
| Keywords(100) | `dog,cat,medication,reminder,vaccine,vet,weight,walk,diary,tracker,puppy,kitten,record,family,meds` |
| Promotional text | Meds on time, vaccines on schedule, weight at a glance. Log together with family and share a clean report at the vet. |

설명은 한국어판과 같은 구조로 Gate 6에 번역·현지화(직역 금지).

## 3. 스크린샷 계획

필수 규격은 Gate 6 시점 ASC 요구 규격으로 재확인 [검증 필요]. 현재 기준 iPhone 6.9"(필수). 1.0은 iPhone 전용이라 iPad 스크린샷은 없다(ADR-0009).

| # | 화면 | 캡션(ko) |
|---|---|---|
| 1 | 홈(오늘 할 일 + 빠른 기록) | 오늘 챙길 것, 한눈에 |
| 2 | 투약 알림 → 완료 | 알림에서 바로 투약 완료 |
| 3 | 타임라인 | 식사·산책·배변까지 1탭 기록 |
| 4 | 체중 그래프 | 체중 변화를 그래프로 |
| 5 | 접종·병원 일정 | 접종 예정일, 놓치지 않게 |
| 6 | 가족 공유 | 가족과 함께 돌봐요 |
| 7 | 병원 리포트 PDF | 병원에 보여줄 리포트 |

스크린샷의 반려동물 사진은 소유자 보유 사진 또는 상업 라이선스 확인된 사진만 사용. 데모 데이터는 실제 앱 데모 모드로 캡처(합성 금지).

## 4. App Privacy (개인정보 라벨) 초안

Apple 정의상 "수집" = 기기 밖으로 전송되어 개발자·제3자가 실시간 처리 이후에도 접근 가능한 데이터. CloudKit 개인·공유 DB는 사용자 iCloud에 저장되며 개발자가 내용에 접근할 수 없다 [검증 필요: 공유 DB에 대한 Apple 라벨 가이드 재확인].

1.0 제출본(2026-12-13 게시). 모두 Google Mobile Ads SDK가 수집하며 앱 자체 코드는 기기 밖으로 보내는 데이터가 없다(분석 게이트웨이 `KKORI_AI_GATEWAY_URL` 비어 있음).

| 데이터 유형 | 목적 | 사용자 연결 | 추적 |
|---|---|---|---|
| 대략적인 위치, 기기 ID, 제품 상호 작용, 광고 데이터 | 타사 광고, 분석 | 아니요 | 아니요(ATT 미요청, `npa=1` 비개인화) |
| 충돌 데이터, 실적(성능) 데이터 | 분석 | 아니요 | 아니요 |

앱의 `PrivacyInfo.xcprivacy`는 수집 데이터 유형을 비워 두고 필수 사유 API만 선언한다(광고 데이터는 SDK 자체 매니페스트가 선언). 분석 게이트웨이를 켜거나 구매를 판매하면 이 표와 매니페스트를 함께 고친다.

## 5. 연령 등급

2026-01-31부터 새 연령 등급 설문 적용. 예상: 의료·치료 중심 콘텐츠 "드물게/약하게"(건강 기록 앱), 광고 포함, 사용자 생성 콘텐츠 공유는 초대된 사람 간 비공개 → 결과 등급은 ASC 설문 응답 후 확정 [검증 필요]. 어린이 카테고리 등록 안 함(Kids Category 아님).

## 6. 수출 규정(암호화)

HTTPS·Apple 시스템 암호화만 사용 → `ITSAppUsesNonExemptEncryption = NO` [검증 필요: 최종 의존성 목록 확인 후].

## 7. 인앱 구매 메타데이터

1.0에는 인앱 구매가 없다(ADR-0008). 판매를 시작할 때 아래 상품을 만든다.

| 상품 ID | 표시 이름(ko/en) | 설명(ko) | 리뷰 스크린샷 |
|---|---|---|---|
| `ai.breadlab.kkorinote.removeads` | 광고 제거 / Remove Ads | 광고를 영구히 제거해요 | 광고 제거 화면 |

## 8. 심사 메모 초안

```
꼬리노트는 반려동물의 건강·일상 기록과 알림을 위한 도구이며 진단·처방 기능이 없습니다.

로그인: 별도 계정이 없습니다. 기기 iCloud 계정으로 동기화합니다.
데모 데이터: 더보기 > 설정 > 버전을 5회 탭하면 "데모 데이터 불러오기"가 표시됩니다
  (반려동물 2마리, 최근 90일 기록, 약 일정, 접종, 병원 예약).
공유: 더보기 > 반려동물 > (반려동물) > 함께 돌보기 > 사람 초대하기 (iCloud 공유. 다른 iCloud 계정 필요)
알림: 약 추가 후 1분 뒤 시각으로 일정을 만들면 알림 확인 가능
계정/데이터 삭제: 더보기 > 설정 > 내보내기·삭제·휴지통 > 모든 데이터 삭제 (자체 계정이 없어 iCloud 데이터를 삭제)
광고: 설정·반려동물 목록 화면에만 비개인화 배너. 인앱 구매는 없습니다. 건강 기록은 광고에 사용하지 않습니다.
```

## 9. URL

| 용도 | URL (제안) |
|---|---|
| 개인정보처리방침 | https://breadlab.ai/kkorinote/privacy |
| 이용약관 | Apple 표준 EULA + https://breadlab.ai/kkorinote/terms |
| 고객지원 | https://breadlab.ai/kkorinote/support (+ 지원 이메일, 소유자 결정) |
| 마케팅 | https://breadlab.ai/kkorinote |

개인정보처리방침은 SECURITY_PRIVACY.md와 실제 SDK 감사 결과로 작성하며 일반 템플릿을 복사하지 않는다. 법률 검토는 소유자 작업.
