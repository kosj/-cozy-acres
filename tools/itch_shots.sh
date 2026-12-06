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
  shot "${lang}_1_title" --lang=$lang --location=boot
  shot "${lang}_2_farm" --lang=$lang --time=18:20 --demo --sprinklers --at=1.5,0.5 --zoom=17
  shot "${lang}_3_festival" --lang=$lang --location=town --day=24 --season=0 --time=12:00 --interact=sol --at=0,3
  shot "${lang}_4_night" --lang=$lang --location=town --day=25 --season=3 --time=21:00 --at=0,0 --zoom=20
  shot "${lang}_5_talk" --lang=$lang --location=town --time=11:00 --talk=mira
  shot "${lang}_6_journal" --lang=$lang --ui=journal
  shot "${lang}_7_bag" --lang=$lang --ui=ship
  shot "${lang}_8_receipt" --lang=$lang --ui=summary
  shot "${lang}_9_winter" --lang=$lang --season=3 --day=10 --time=13:30 --greenhouse=built --snowman=3 --at=0.5,-3.2 --zoom=21
done
