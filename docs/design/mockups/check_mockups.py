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
