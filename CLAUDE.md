# 꼬리노트 (KkoriNote) — 에이전트 작업 규칙

반려동물 건강·일상 기록 iOS 앱. 처음이면 `docs/guide/DEVELOPER_GUIDE.md` 를 먼저 읽는다.

## 검증 명령

```bash
swift test --package-path KkoriKit             # 도메인·저장소 (macOS)
cd server/ai-gateway && npm ci && npm test      # AI 게이트웨이
python3 docs/tools/check_docs.py                # 문서의 경로·코드 이름·링크
cd docs/design/mockups && ./build.sh && python3 check_mockups.py   # 화면 목업 문구
```

- **이 작업 환경에서는 iOS 빌드(`build.sh`, xcodebuild)와 시뮬레이터를 실행하지 않는다.** 소유자가 다른 환경에서 직접 한다. 앱·위젯 코드를 바꿨으면 "컴파일 미확인"이라고 보고하고 소유자에게 빌드를 요청한다.

## 코드 규칙 (자세한 이유는 개발자 가이드 §4)

- 쓰기는 저장소(Repository)로만. 권한 검사(`WritePermissionChecking`)를 건너뛰지 않는다.
- 기록은 `clientRequestID`, 투약은 `DoseEventID` 로 중복을 막는다.
- Core Data는 CloudKit 규칙: optional/기본값, unique 금지, 관계 optional + inverse, 추가만 허용. 모델은 `KkoriKit/Sources/KkoriPersistence/Model/ManagedModel.swift` 와 `KkoriKit/Sources/KkoriPersistence/Model/Entities.swift` 를 함께 고친다.
- 반려동물 아래 객체는 반려동물과 같은 저장소(개인/공유)에 넣는다.
- 화면 문구는 `KkoriNote/Resources/Localizable.xcstrings` (ko 기본, en).
- 로그·분석·AI 요청에 반려동물 이름, 약 이름, 메모 원문을 넣지 않는다. 비밀키를 커밋하지 않는다.
- 건강 화면은 진단·용량 제안처럼 보이지 않게, `MedicalDisclaimer` 유지.

## 문서

- 기능 상태를 바꾸면 `docs/testing/TRACEABILITY.md` 를 고친다.
- 화면을 바꾸면 `docs/design/mockups/` 조각을 고치고 목업을 다시 만든다.
- PRD·FEATURE_SPEC은 제품 의도다. 코드와 다르면 고치지 말고 개발자 가이드 §8에 적는다.
- 큰 결정은 `docs/adr/` 에 ADR로 남긴다.
