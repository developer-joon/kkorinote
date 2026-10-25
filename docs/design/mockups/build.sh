#!/bin/zsh
# fragments/*.html을 이어 붙여 index.html을 만든다.
set -euo pipefail
cd "${0:A:h}"
cat head.html fragments/*.html(N) tail.html > index.html
echo "index.html: $(grep -c 'class="screen"' index.html) screens"
