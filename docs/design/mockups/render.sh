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
