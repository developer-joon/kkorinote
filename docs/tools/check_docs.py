#!/usr/bin/env python3
"""문서 검사: 상대 링크가 열리는지, 가이드에 적힌 파일 경로·코드 이름이 실제로 있는지.

사용: python3 docs/tools/check_docs.py   (레포 어디서든)
"""
import re, sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
# 경로·코드 이름까지 대조하는 문서. 나머지 문서는 링크만 본다.
STRICT = ["CLAUDE.md", "docs/guide/DEVELOPER_GUIDE.md", "docs/release/RUNBOOK.md"]
CODE_DIRS = ["KkoriKit/Sources", "KkoriKit/Tests", "KkoriNote", "KkoriWidgets", "Shared", "server/ai-gateway/src", "server/ai-gateway/test"]
FILE_EXT = re.compile(r"\.(swift|ts|md|sql|toml|json|sh|py|plist|xcstrings|storekit|entitlements|xcprivacy|html|txt|xcodeproj)$")
SYMBOL = re.compile(r"^([A-Z][A-Za-z0-9]+)(?:\.([a-z][A-Za-z0-9]*))?(?:\(\))?$")
FUNC = re.compile(r"^([a-z][A-Za-z0-9]+)\(\)$")
CONST = re.compile(r"^[A-Z][A-Z0-9_]{3,}$")  # 환경변수·빌드 설정 이름
CONFIG_FILES = ["server/ai-gateway/wrangler.toml", "KkoriNote.xcodeproj/project.pbxproj", "Config/KkoriNote-Info.plist", "Config/KkoriNote.entitlements"]
LINK = re.compile(r"\]\(([^)\s]+)\)")
TICK = re.compile(r"`([^`\n]+)`")


def code_corpus() -> str:
    parts = []
    for d in CODE_DIRS:
        for p in (REPO / d).rglob("*"):
            if p.suffix in (".swift", ".ts") and ".build" not in p.parts and "node_modules" not in p.parts:
                parts.append(p.read_text(errors="ignore"))
    for f in CONFIG_FILES:
        parts.append((REPO / f).read_text(errors="ignore"))
    return "\n".join(parts)


def main() -> int:
    problems = []
    for rel in STRICT:
        if not (REPO / rel).exists():
            problems.append(f"필수 문서 없음: {rel}")

    docs = [REPO / "CLAUDE.md", REPO / "README.md"] + sorted((REPO / "docs").rglob("*.md"))
    for doc in docs:
        if not doc.exists():
            continue
        text = re.sub(r"```.*?```", "", doc.read_text(), flags=re.S)
        for target in LINK.findall(text):
            if re.match(r"^[a-z]+:", target) or target.startswith("#"):
                continue
            path = (doc.parent / target.split("#")[0]).resolve()
            if not path.exists():
                problems.append(f"{doc.relative_to(REPO)}: 깨진 링크 {target}")

    corpus = code_corpus()
    for rel in STRICT:
        doc = REPO / rel
        if not doc.exists():
            continue
        for token in TICK.findall(doc.read_text()):
            token = token.strip()
            if " " in token or "*" in token or "<" in token:
                continue
            if "://" in token or "..." in token:
                continue
            route = re.match(r"^/?(v1/[a-z/]+)$", token)
            if route:  # 게이트웨이 API 경로는 라우트 코드와 대조
                if f'"/{route.group(1)}"' not in corpus:
                    problems.append(f"{rel}: 게이트웨이에 없는 경로 `{token}`")
                continue
            if "/" in token or FILE_EXT.search(token):
                name = token.rstrip("/")
                exists = (REPO / name).exists() if "/" in name else any(
                    ".build" not in p.parts and "node_modules" not in p.parts for p in REPO.rglob(name))
                if not exists:
                    problems.append(f"{rel}: 없는 경로 `{token}`")
                continue
            m = SYMBOL.match(token)
            if m:
                for name in filter(None, m.groups()):
                    if not re.search(rf"\b{re.escape(name)}\b", corpus):
                        problems.append(f"{rel}: 코드에 없는 이름 `{token}`")
                        break
                continue
            if CONST.match(token):
                if not re.search(rf"\b{re.escape(token)}\b", corpus):
                    problems.append(f"{rel}: 코드·설정에 없는 이름 `{token}`")
                continue
            f = FUNC.match(token)
            if f and not re.search(rf"\b{re.escape(f.group(1))}\b", corpus):
                problems.append(f"{rel}: 코드에 없는 함수 `{token}`")

    for p in problems:
        print("✗", p)
    print(f"문제 {len(problems)}개")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
