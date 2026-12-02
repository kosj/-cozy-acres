#!/usr/bin/env bash
# itch.io 페이지용 화면을 1920x1080으로 다시 찍는다(한국어·영어). 결과: docs/itch/*.png
#   GODOT=/path/to/godot tools/itch_shots.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/docs/itch"
mkdir -p "$OUT"
shot() {
  local name=$1; shift
  xvfb-run -a "$GODOT" --path . --rendering-driver opengl3 --resolution 1920x1080 \
    res://tests/screenshot.tscn -- --out="$OUT/$name.png" --quality=high --clean "$@" >/dev/null 2>&1
  echo "$OUT/$name.png"
}
for lang in ko en; do
  shot "${lang}_1_farm" --lang=$lang --time=8:30 --demo --at=1.5,0.5 --zoom=17
  shot "${lang}_2_town" --lang=$lang --time=13:10 --location=town --at=0,3 --zoom=17
  shot "${lang}_3_receipt" --lang=$lang --ui=summary
  shot "${lang}_4_shop" --lang=$lang --shop
  shot "${lang}_5_notebook" --lang=$lang --ui=social
done
