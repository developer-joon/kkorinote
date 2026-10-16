#!/bin/zsh
# 컴파일 확인용 빌드(서명·시뮬레이터 실행 없음).
set -euo pipefail
cd "${0:A:h}"
xcodebuild -project KkoriNote.xcodeproj -scheme KkoriNote -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO build "$@" 2>&1 | grep -E "error:|warning:|BUILD (SUCCEEDED|FAILED)" | grep -v "appintentsmetadataprocessor" | sort -u
