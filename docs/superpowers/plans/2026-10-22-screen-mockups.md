# Screen Mockups Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 꼬리노트 앱 54개 화면을 SwiftUI 코드에 충실한 아이폰 프레임 HTML 목업으로 만들고, 화면별 PNG로 렌더링한다.

**Architecture:** 그룹별 HTML 조각(`fragments/*.html`)을 `build.sh`가 `head.html`·`tail.html`과 이어 붙여 단일 `index.html`을 만든다. `check_mockups.py`(Python 표준 라이브러리)가 목록 일치와 문구 충실도(목업 문구가 기준 Swift 파일에 실제로 있는지)를 검사한다. `render.sh`가 로컬 Chrome 헤드리스로 `index.html?screen=<slug>`를 화면별 PNG로 찍는다.

**Tech Stack:** HTML/CSS(외부 의존성 없음), zsh, Python 3.9 표준 라이브러리, Google Chrome 헤드리스(`/Applications/Google Chrome.app`).

**Spec:** `docs/superpowers/specs/2026-10-17-screen-mockups-design.md`

## Global Constraints

- 내부 검토용. 실제 앱과 픽셀 단위로 같지 않다는 안내를 페이지 상단에 둔다.
- 이 환경에서 iOS 빌드·시뮬레이터 실행 금지. Xcode·xcodebuild를 호출하지 않는다.
- 문구는 기준 View 코드의 한국어 문자열 그대로. 코드에 없는 요소를 지어내지 않는다.
- 샘플 데이터는 `KkoriNote/Services/DemoData.swift` 기준, "데모 " 접두어 제거(콩이: 말티즈 강아지, 두부: 고양이, 신장 보조제 1포 08:00·20:00, 신장 재검 +10일, 종합백신(DHPPL) 다음 예정 +20일, 체중 콩이 ~3.4kg·두부 ~4.8kg). 작성자 이름은 "엄마".
- 색: Accent `#B4582B`, 배경 `#F2F2F7`(systemGroupedBackground), 카드 `#FFFFFF`, 보조 텍스트 `#8E8E93`, 구분선 `#C6C6C8`. 라이트 모드만.
- 프레임 390×844 CSS px, PNG는 2배율(780×1688).
- 외부 리소스(CDN, 웹폰트) 금지. 폰트는 `-apple-system, "SF Pro", "Apple SD Gothic Neo", sans-serif`.
- 미구현 화면은 그리지 않고 "⛔ 미구현 — FR-xxx" 자리표시 카드.

## Review Focus

1. **코드에 없는 문구 지어내기** → `check_mockups.py`의 문구 검사가 실패해야 한다 (Task 1 테스트가 일부러 틀린 문구로 실패 확인).
2. **Swift 보간 문자열**(`"\(count)개"`) → 숫자·이름 부분은 `<span class="d">`로 감싸 데이터 취급, 나머지 고정 문구만 검사. 감싸지 않으면 검사 실패해야 한다.
3. **목록 누락·중복 slug** → `screens.txt` 대비 `index.html`의 `data-slug` 누락·추가·중복을 모두 보고.
4. **긴 화면 잘림** → 844px 넘는 내용은 프레임 안에서 잘린다(첫 화면 기준). 잘림이 의도임을 페이지 안내에 적는다.
5. **PNG 빈 화면**(쿼리 모드 실패) → `render.sh` 후 PNG 크기 780×1688과 파일 크기 > 20KB를 확인.

## 파일 구조

```
docs/design/mockups/
  head.html          # <head>, 전체 CSS, 상단 안내·목차 시작
  tail.html          # 쿼리 모드(?screen=) 스크립트, </body>
  fragments/
    10-start.html    # 시작 그룹
    20-home.html
    30-timeline.html
    40-health-med.html
    45-health-vet.html
    50-more-pets.html
    55-more-settings.html
    90-missing.html  # 미구현 자리표시
  screens.txt        # slug 목록(한 줄 하나, 순서 = 페이지 순서)
  build.sh           # fragments → index.html
  check_mockups.py   # 목록·문구 검사
  render.sh          # index.html → ../screens/<slug>.png
  index.html         # 생성물(커밋함: 레포에서 바로 열람)
docs/design/screens/*.png
docs/design/WIREFRAMES.md   # 링크 추가
```

## 마크업 규약 (모든 화면 공통)

```html
<section class="screen" data-slug="S-10-home" data-id="S-10" data-title="홈"
         data-files="KkoriNote/Features/Home/HomeView.swift KkoriNote/Features/Home/QuickLogBar.swift"
         data-status="🟢">
  <div class="meta">S-10 · 홈 <small>HomeView.swift · 🟢</small></div>
  <div class="phone">
    <div class="statusbar chrome">9:41</div>
    <div class="navbar large"><h1>꼬리노트</h1></div>
    <div class="content">
      <h3 class="section-title">최근 기록</h3>
      <div class="card">… <span class="d">콩이</span> …</div>
    </div>
    <nav class="tabbar chrome">…</nav>
  </div>
</section>
```

- `.meta`, `.chrome`: 검사 제외(화면 ID, 상태 막대, 탭 바 같은 시스템·주석 요소).
- `.d`: 데이터(샘플 이름·숫자·날짜·보간값). 검사 제외.
- `.sys`: iOS 시스템 문구(“취소”가 코드에 없고 시스템이 그리는 경우 등). 검사 제외. 남용 금지 — 코드에 있는 문구는 `.sys`로 감싸지 않는다.
- 그 밖의 모든 텍스트는 `data-files`의 Swift 파일들, `KkoriNote/DesignSystem/Components.swift`, `KkoriNote/Resources/Localizable.xcstrings` 중 하나에 그대로 있어야 한다.
- 사용 가능한 CSS 클래스(head.html에 정의): `phone statusbar navbar(.large/.inline) nav-back nav-action content section-title card list list-row(.chevron) row-label row-value chip chip.on btn btn-primary btn-bordered btn-destructive segmented seg seg.on toggle toggle.on field field-label tabbar tab tab.on sheet sheet-handle grabber toast banner(.warn/.info) avatar status(.ok/.warn/.danger) muted small placeholder-card chart`.

## Slug 목록 (screens.txt 내용, 56줄)

```
ST-01-intro
ST-02-privacy
ST-03a-pet-basics
ST-03b-pet-details
ST-03c-pet-photo
ST-04-consent
ST-lock
S-10-home
S-10-home-empty
HM-quicklog-toast
HM-pet-multipicker
S-20-timeline
S-20-timeline-empty
S-23-filter
S-21-kind-picker
S-21-entry-editor
S-22-entry-detail
S-25-attachment-viewer
TL-tag-manager
S-30-health-hub
HL-kind-history
S-40-med-list
S-40-med-list-empty
S-41-med-detail
S-42-med-editor
HL-notification-primer
S-46-schedule-calendar
S-43-appointment-detail
HL-appointment-editor
S-47-visit-completion
HL-reminder-editor
S-48-weight-chart
S-50-provider-list
HL-provider-editor
S-60-more
S-61-pet-list
S-62-pet-profile
S-63-pet-editor
MR-memorial
MR-delete-pet
S-70-reports
S-72-report-builder
S-73-report-preview
S-74-ai-feature
S-75-ai-consent
MR-note-structuring
S-80-sharing
S-90-paywall
S-91-settings
MR-notification-settings
S-92-sync-status
MR-data-settings
S-93-trash
S-95-delete-all
MISSING-syn-03
MISSING-syn-04
```

(ST-01 등 시작 그룹은 IA의 S-01~S-04에 해당. slug 접두어만 그룹 구분용이고 `data-id`에는 IA ID `S-01` 등을 그대로 쓴다.)

---

### Task 1: 뼈대 — CSS, 빌드·검사·렌더 스크립트, 첫 화면(S-10 홈)

**Files:**
- Create: `docs/design/mockups/{head.html,tail.html,build.sh,check_mockups.py,render.sh,screens.txt}`
- Create: `docs/design/mockups/fragments/20-home.html` (S-10-home만)
- Test: `check_mockups.py` 자체 + 일부러 틀린 문구 조각

**Interfaces:**
- Produces: `./build.sh` (인자 없음, `index.html` 생성), `python3 check_mockups.py [--only-present]` (종료 코드 0/1, 문제 목록 출력), `./render.sh [slug...]` (인자 없으면 screens.txt 전체). 이후 모든 Task가 이 세 명령으로 검증한다.

- [ ] **Step 1: `screens.txt` 작성** — 위 "Slug 목록" 56줄 그대로.

- [ ] **Step 2: `check_mockups.py` 작성**

```python
#!/usr/bin/env python3
"""목업 검사: screens.txt와 index.html의 slug 일치, 화면 문구가 기준 Swift 코드에 있는지."""
import re, sys
from html.parser import HTMLParser
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
ALWAYS = ["KkoriNote/DesignSystem/Components.swift", "KkoriNote/Resources/Localizable.xcstrings"]
SKIP = {"meta", "chrome", "d", "sys"}
VOID = {"br", "img", "input", "hr", "meta", "link", "source"}

class Collector(HTMLParser):
    def __init__(self):
        super().__init__()
        self.screens, self.cur, self.stack = [], None, []
    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        classes = set((a.get("class") or "").split())
        if tag == "section" and "screen" in classes:
            self.cur = {"slug": a.get("data-slug"), "files": (a.get("data-files") or "").split(), "texts": []}
            self.screens.append(self.cur)
        if tag not in VOID:
            self.stack.append(bool(classes & SKIP))
    def handle_endtag(self, tag):
        if tag not in VOID and self.stack:
            self.stack.pop()
        if tag == "section":  # 화면 안에 section을 중첩하지 않는다
            self.cur = None
    def handle_data(self, data):
        text = " ".join(data.split())
        if self.cur is not None and text and not any(self.stack) and re.search(r"[가-힣A-Za-z]", text):
            self.cur["texts"].append(text)

def main():
    only_present = "--only-present" in sys.argv
    expected = [l.strip() for l in (HERE / "screens.txt").read_text().splitlines() if l.strip()]
    c = Collector()
    c.feed((HERE / "index.html").read_text())
    slugs = [s["slug"] for s in c.screens]
    problems = []
    dupes = sorted({s for s in slugs if slugs.count(s) > 1})
    if dupes: problems.append(f"중복 slug: {dupes}")
    extra = [s for s in slugs if s not in expected]
    if extra: problems.append(f"screens.txt에 없는 slug: {extra}")
    if not only_present:
        missing = [s for s in expected if s not in slugs]
        if missing: problems.append(f"빠진 화면 {len(missing)}개: {missing}")
    for s in c.screens:
        if s["slug"].startswith("MISSING-"): continue
        if not s["files"]:
            problems.append(f"{s['slug']}: data-files 없음"); continue
        corpus = ""
        for f in s["files"] + ALWAYS:
            p = REPO / f
            if not p.exists(): problems.append(f"{s['slug']}: 파일 없음 {f}"); continue
            corpus += p.read_text()
        for t in s["texts"]:
            if t not in corpus:
                problems.append(f"{s['slug']}: 코드에 없는 문구 '{t}'")
    for p in problems: print("✗", p)
    print(f"화면 {len(slugs)}/{len(expected)}, 문제 {len(problems)}개")
    sys.exit(1 if problems else 0)

if __name__ == "__main__":
    main()
```

- [ ] **Step 3: `build.sh` 작성**

```zsh
#!/bin/zsh
# fragments/*.html을 이어 붙여 index.html을 만든다.
set -euo pipefail
cd "${0:A:h}"
cat head.html fragments/*.html(N) tail.html > index.html
echo "index.html: $(grep -c 'class="screen"' index.html) screens"
```

- [ ] **Step 4: `head.html`·`tail.html` 작성**

`head.html`: `<!doctype html><html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>꼬리노트 화면 목업</title><style>…</style></head><body>` + 상단 안내(“코드 기준 재현, 실제 앱과 픽셀 단위로 같지 않음, 840px 넘는 내용은 첫 화면만 보임, 생성일 2026-10-22, 기준 커밋 `git rev-parse --short HEAD`”) + 그룹 목차 링크(#start #home #timeline #health #more #missing) + `<main class="grid">`.

CSS 요구(모두 이 파일 안):
- `:root` 색 토큰(Global Constraints 값).
- `.grid`: `display:flex; flex-wrap:wrap; gap:40px 32px; padding:24px`. 그룹 제목 `h2.group`은 `flex-basis:100%`.
- `.phone`: `width:390px; height:844px; overflow:hidden; position:relative; background:var(--bg); border-radius:48px; box-shadow:0 0 0 10px #1c1c1e, 0 12px 40px rgba(0,0,0,.25); display:flex; flex-direction:column`.
- `.statusbar` 높이 54px, 가운데 정렬 시각 `9:41` 굵게. `.navbar.large h1` 34px bold, 좌측 16px. `.navbar.inline` 44px 가운데 17px semibold, `.nav-back`(좌, accent "‹ 뒤로" 형식은 코드에 따라), `.nav-action`(우, accent).
- `.content`: `flex:1; overflow:hidden; padding:0 16px`.
- `.section-title` 20px bold, 위 24px. `.card` 흰 배경 radius 16 padding 16. `.list` 흰 배경 radius 10, `.list-row` 44px 최소, 구분선 0.5px `#C6C6C8` 좌측 16px 들여쓰기, `.chevron::after{content:"›"}` 회색.
- `.chip` radius 12 padding 6×12 회색 배경, `.chip.on` accent 배경 흰 글자. `.btn-primary` accent 배경 흰 글자 radius 12 높이 50. `.btn-bordered` accent 15% 배경 accent 글자. `.btn-destructive` 빨강 `#FF3B30`.
- `.segmented` 회색 radius 9, `.seg.on` 흰 배경 그림자. `.toggle` 51×31 회색 pill, `.toggle.on` 초록 `#34C759`.
- `.tabbar` 하단 83px, 반투명 흰 배경, 4칸, `.tab.on` accent. 아이콘은 인라인 SVG 또는 이모지.
- `.sheet`: 위 10px 띄움, radius 상단 12, `.grabber` 36×5 회색 막대. 뒤 배경은 `.phone.dimmed::before` 반투명 검정.
- `.toast` 하단 100px 위, 검정 85% radius 14 흰 글자. `.banner.warn` 주황 10% 배경, `.banner.info` 파랑 10%.
- `.avatar` 원형 44px accent 15% 배경. `.status.ok` 초록, `.warn` 주황, `.danger` 빨강 (아이콘+텍스트).
- `.chart` 높이 200 카드, 안쪽 인라인 SVG 선 그래프.
- `.placeholder-card` 회색 점선 테두리, 가운데 큰 글자.
- `.meta` 프레임 위 13px, 회색. 
- `body.single`: `.grid` 패딩 0·gap 0, `.meta`·`h2.group`·상단 안내 숨김, 지정 화면 외 `section.screen` 숨김, `.phone` border-radius 0·box-shadow 없음.

`tail.html`:

```html
</main>
<script>
  const slug = new URLSearchParams(location.search).get("screen");
  if (slug) {
    document.body.classList.add("single");
    document.querySelectorAll("section.screen").forEach(s => { if (s.dataset.slug !== slug) s.remove(); });
  }
</script>
</body></html>
```

- [ ] **Step 5: `render.sh` 작성**

```zsh
#!/bin/zsh
# index.html의 화면을 ../screens/<slug>.png (780×1688)로 찍는다. 인자 없으면 screens.txt 전체.
set -euo pipefail
cd "${0:A:h}"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
OUT="${0:A:h}/../screens"
mkdir -p "$OUT"
slugs=("$@")
(( ${#slugs} )) || slugs=(${(f)"$(grep -v '^\s*$' screens.txt)"})
for slug in $slugs; do
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=2 \
    --window-size=390,844 --screenshot="$OUT/$slug.png" \
    "file://${0:A:h}/index.html?screen=$slug" >/dev/null 2>&1
  echo "$slug.png"
done
```

`chmod +x build.sh render.sh check_mockups.py`

- [ ] **Step 6: S-10 홈 조각 작성** — `fragments/20-home.html`에 `<h2 class="group" id="home">홈</h2>`와 `S-10-home` 섹션. `HomeView.swift`, `TodaySection.swift`, `QuickLogBar.swift`, `PetSwitcher.swift`, `DoseRow.swift`를 읽고 순서대로: 큰 제목 "꼬리노트", 반려동물 선택기(전체·콩이·두부·+), 오늘 할 일(두부 · 신장 보조제 08:00 완료, 20:00 예정), 빠른 기록 바, 다가오는 일정(신장 재검 D-10, 종합백신 D-20), 최근 기록. 실제 문구는 해당 파일에서 복사. `data-files`에 읽은 파일 모두 나열. 탭 바(홈 선택).

- [ ] **Step 7: 검사가 틀린 문구를 잡는지 확인 (실패 테스트)**

조각에 임시로 `<p>존재하지않는문구</p>`를 넣고:
Run: `cd docs/design/mockups && ./build.sh && python3 check_mockups.py --only-present`
Expected: 종료 코드 1, `✗ S-10-home: 코드에 없는 문구 '존재하지않는문구'` 출력.
그다음 임시 줄을 지운다.

- [ ] **Step 8: 검사 통과 확인**

Run: `./build.sh && python3 check_mockups.py --only-present`
Expected: `화면 1/56, 문제 0개`, 종료 코드 0. 실패하면 문구를 코드와 맞추거나 데이터 부분을 `.d`로 감싼다.

- [ ] **Step 9: 렌더 확인**

Run: `./render.sh S-10-home && sips -g pixelWidth -g pixelHeight ../screens/S-10-home.png && stat -f%z ../screens/S-10-home.png`
Expected: 780 × 1688, 20000 바이트 초과. Read 도구로 PNG를 열어 화면이 그려졌는지 눈으로 확인.

- [ ] **Step 10: 커밋**

```bash
git add docs/design/mockups docs/design/screens/S-10-home.png
git commit -m "docs(design): scaffold screen mockups with home screen"
```

---

### Task 2~7 공통 절차 (그룹별 화면 작성)

각 그룹 Task는 다음 절차를 따른다. 화면마다:
1. 표의 "기준 파일"을 모두 읽는다(View 본문과 그 View가 쓰는 하위 View). 진입 경로가 IA와 다르면 `.meta`에 "IA와 다름: …"을 적는다.
2. 코드의 섹션·행·버튼 순서대로 마크업. 문구는 코드에서 복사. 보간·샘플값은 `.d`. 조건부 UI는 DemoData 상태에서 보이는 쪽을 그린다.
3. `data-status`와 `.meta`의 상태는 `docs/testing/TRACEABILITY.md` 해당 FR 행에서 가져온다.

그룹 Task 끝에:
- Run: `./build.sh && python3 check_mockups.py --only-present` → 문제 0개.
- Run: `./render.sh <이 그룹 slug들>` → 각 PNG 780×1688, >20KB. 그룹에서 3장 이상 Read로 열어 눈으로 확인.
- 커밋: `git add docs/design/mockups docs/design/screens && git commit -m "docs(design): add <그룹> mockups"`

### Task 2: 시작 그룹 (7화면) — `fragments/10-start.html`, `<h2 class="group" id="start">시작</h2>`

| slug | data-id | 기준 파일 |
|---|---|---|
| ST-01-intro | S-01 | Features/Onboarding/OnboardingView.swift (IntroStep) |
| ST-02-privacy | S-02 | 〃 (PrivacyStep) |
| ST-03a-pet-basics | S-03 | 〃 (PetBasicsStep) |
| ST-03b-pet-details | S-03 | 〃 (PetDetailsStep) |
| ST-03c-pet-photo | S-03 | 〃 (PetPhotoStep) |
| ST-04-consent | S-04 | 〃 (ConsentStep) |
| ST-lock | — | Features/Root/AppLock.swift (LockScreen) |

(경로는 모두 `KkoriNote/` 아래. 탭 바 없음.)

### Task 3: 홈 나머지 (3화면) — `fragments/20-home.html`에 추가

| slug | data-id | 기준 파일 |
|---|---|---|
| S-10-home-empty | S-10 | Features/Home/HomeView.swift (pets.isEmpty 분기) |
| HM-quicklog-toast | S-10 | Features/Home/QuickLogBar.swift, DesignSystem/Toast.swift (식사 기록 직후 되돌리기 토스트) |
| HM-pet-multipicker | S-10 | Features/Home/QuickLogBar.swift (PetMultiPicker 시트) |

### Task 4: 타임라인 (8화면) — `fragments/30-timeline.html`

| slug | data-id | 기준 파일 |
|---|---|---|
| S-20-timeline | S-20 | Features/Timeline/TimelineView.swift, EntryRow.swift, Entry/EntryPresentation.swift |
| S-20-timeline-empty | S-20 | 〃 (빈 상태 분기) |
| S-23-filter | S-23 | Features/Timeline/TimelineView.swift (TimelineFilterMenu 펼친 상태) |
| S-21-kind-picker | S-21 | Features/Entry/EntryEditorView.swift (EntryKindPicker), EntryPresentation.swift |
| S-21-entry-editor | S-21 | Features/Entry/EntryEditorView.swift, EntryForm.swift, EntryFields.swift (식사 유형) |
| S-22-entry-detail | S-22 | Features/Entry/EntryDetailView.swift, EntryPresentation.swift, Attachments/AttachmentViews.swift (AttachmentSection) |
| S-25-attachment-viewer | S-25 | Features/Attachments/AttachmentViews.swift (AttachmentViewer) |
| TL-tag-manager | — | Features/Entry/TagViews.swift (TagManagerView) |

### Task 5: 건강 — 약 (7화면) — `fragments/40-health-med.html`, `<h2 class="group" id="health">건강</h2>`

| slug | data-id | 기준 파일 |
|---|---|---|
| S-30-health-hub | S-30 | Features/Health/HealthHubView.swift |
| HL-kind-history | S-44/S-49 | Features/Health/HealthHubView.swift (KindHistoryView, 예방접종 예시) — `.meta`에 "IA S-44/45·S-49를 이 화면이 처리" |
| S-40-med-list | S-40 | Features/Medication/MedicationListView.swift, MedicationPresentation.swift |
| S-40-med-list-empty | S-40 | 〃 (빈 상태) |
| S-41-med-detail | S-41 | Features/Medication/MedicationListView.swift (MedicationDetailView, DoseHistorySection), DoseRow.swift |
| S-42-med-editor | S-42 | Features/Medication/MedicationEditorView.swift, ScheduleBuilder.swift |
| HL-notification-primer | — | Features/Medication/MedicationEditorView.swift (NotificationPrimer) |

### Task 6: 건강 — 병원·일정·체중 (8화면) — `fragments/45-health-vet.html`

| slug | data-id | 기준 파일 |
|---|---|---|
| S-46-schedule-calendar | S-46 | Features/Vet/ScheduleCalendarView.swift |
| S-43-appointment-detail | S-43 | Features/Vet/AppointmentViews.swift (AppointmentDetailView), ProviderViews.swift (ProviderContactSection) |
| HL-appointment-editor | S-43 | Features/Vet/AppointmentViews.swift (AppointmentEditorView, ProviderPicker) |
| S-47-visit-completion | S-47 | Features/Vet/AppointmentViews.swift (VisitCompletionSheet) |
| HL-reminder-editor | — | Features/Vet/AppointmentViews.swift (ReminderEditorView) |
| S-48-weight-chart | S-48 | Features/Weight/WeightChartView.swift — 그래프는 인라인 SVG, 콩이 90일 3.40~3.60kg |
| S-50-provider-list | S-50 | Features/Vet/ProviderViews.swift (ProviderListView) |
| HL-provider-editor | S-50 | Features/Vet/ProviderViews.swift (ProviderEditorView) |

### Task 7: 더보기 — 반려동물·리포트·AI (12화면) — `fragments/50-more-pets.html`, `<h2 class="group" id="more">더보기</h2>`

| slug | data-id | 기준 파일 |
|---|---|---|
| S-60-more | S-60 | Features/More/MoreView.swift |
| S-61-pet-list | S-61 | Features/Pets/PetListView.swift, Pets/PetAge.swift |
| S-62-pet-profile | S-62 | Features/Pets/PetProfileView.swift, PetAge.swift |
| S-63-pet-editor | S-63 | Features/Pets/PetEditorView.swift |
| MR-memorial | S-63 | Features/Pets/PetProfileView.swift (MemorialSheet) |
| MR-delete-pet | S-63 | Features/Pets/PetProfileView.swift (DeletePetSheet) |
| S-70-reports | S-70/S-71 | Features/Reports/ReportsView.swift (ReportsView, SummarySection), ReportModel.swift |
| S-72-report-builder | S-72 | Features/Reports/ReportsView.swift (ReportBuilderView) |
| S-73-report-preview | S-73 | Features/Reports/ReportsView.swift (ReportPreview), VetReportRenderer.swift — PDF 첫 장을 축소한 흰 종이로 표현 |
| S-74-ai-feature | S-74 | Features/AI/AIFeatureView.swift (AIFeatureView, 기간 요약 결과 상태) |
| S-75-ai-consent | S-75 | Features/AI/AIFeatureView.swift (AIConsentView) |
| MR-note-structuring | S-74 | Features/AI/NoteStructuringView.swift |

### Task 8: 더보기 — 공유·Pro·설정 (8화면) + 미구현 2개 — `fragments/55-more-settings.html`, `fragments/90-missing.html`

| slug | data-id | 기준 파일 |
|---|---|---|
| S-80-sharing | S-80 | Features/Sharing/SharingViews.swift (PetSharingView) |
| S-90-paywall | S-90 | Features/Paywall/PaywallView.swift |
| S-91-settings | S-91 | Features/More/SettingsView.swift |
| MR-notification-settings | S-91 | Features/More/NotificationSettingsView.swift |
| S-92-sync-status | S-92 | Features/Sharing/SharingViews.swift (SyncStatusView) |
| MR-data-settings | S-94 | Features/Data/DataSettingsView.swift |
| S-93-trash | S-93 | Features/More/SettingsView.swift (TrashView) |
| S-95-delete-all | S-95 | Features/Data/DataSettingsView.swift (DeleteAllDataSheet) |
| MISSING-syn-03 | — | `<h2 class="group" id="missing">미구현</h2>`, `.placeholder-card`: "⛔ 미구현 — FR-SYN-03 저장되지 않은 기록 보관함" + TRACEABILITY 설명 한 줄(`.meta` 안) |
| MISSING-syn-04 | — | "⛔ 미구현 — FR-SYN-04 iCloud 계정 변경 시 데이터 분리 선택" |

이 Task의 검사는 `--only-present` 없이 실행한다:
Run: `./build.sh && python3 check_mockups.py`
Expected: `화면 56/56, 문제 0개`.

---

### Task 9: 전체 렌더·문서 연결·게시

**Files:**
- Modify: `docs/design/WIREFRAMES.md` (끝에 "## 화면 목업 (2026-10-22)" 절 추가)
- Create/Update: `docs/design/screens/*.png` 56개

- [ ] **Step 1: 전체 렌더** — Run: `cd docs/design/mockups && ./render.sh`

- [ ] **Step 2: 개수·크기 검증**

```zsh
cd docs/design/screens
ls *.png | wc -l    # 56
for f in *.png; do w=$(sips -g pixelWidth "$f" | awk '/pixelWidth/{print $2}'); s=$(stat -f%z "$f"); [[ $w == 780 && $s -gt 20000 ]] || echo "BAD $f $w $s"; done
```
Expected: `56`, BAD 줄 없음.

- [ ] **Step 3: 무작위 10개 문구 재점검** — `sort -R ../mockups/screens.txt | grep -v MISSING | head -10`으로 고른 화면마다 PNG를 Read로 열고 기준 Swift 파일의 섹션 제목·버튼 문구와 대조. 불일치는 조각을 고치고 Step 1부터 다시.

- [ ] **Step 4: WIREFRAMES.md 갱신** — 다음 절을 파일 끝에 추가:

```markdown
## 화면 목업 (2026-10-22)

코드 기준 HTML 재현 목업. 실제 앱과 픽셀 단위로 같지 않다. 문구는 `check_mockups.py`가 기준 Swift 파일과 대조한다.

- 전체 페이지: [`mockups/index.html`](mockups/index.html) (브라우저로 열기)
- 화면별 PNG: [`screens/`](screens/) — 파일 이름은 `mockups/screens.txt`의 slug
- 다시 만들기: `cd docs/design/mockups && ./build.sh && python3 check_mockups.py && ./render.sh`
```

- [ ] **Step 5: 커밋**

```bash
git add docs/design
git commit -m "docs(design): render all screen mockups and link from wireframes"
```

- [ ] **Step 6: Artifact 게시** — `artifact-design` 스킬을 로드한 뒤 규약(title, 다크 모드 토큰 등)에 맞게 `index.html`을 scratchpad에 복사·보정해서 비공개 Artifact로 게시(icon: "phone"). 레포의 `index.html`은 바꾸지 않는다. 링크를 사용자에게 전달.
