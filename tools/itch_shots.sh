#!/usr/bin/env bash
# itch.io 페이지용 화면을 1920x1080으로 다시 찍는다(영어 화면). 결과: docs/itch/en/*.png
#   GODOT=/path/to/godot tools/itch_shots.sh
# --clean 은 할 일·새 소식 쪽지를, --quiet 는 알림 글을 지운다.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/docs/itch/en"
mkdir -p "$OUT"
shot() {
  local name=$1; shift
  xvfb-run -a "$GODOT" --path . --rendering-driver opengl3 --resolution 1920x1080 \
    res://tests/screenshot.tscn -- --lang=en --out="$OUT/$name.png" --quality=high --clean --quiet "$@" >/dev/null 2>&1
  echo "$OUT/$name.png"
}
shot 01_title --location=boot
shot 02_farm --life --spouse=yunseul --season=1 --day=10 --time=07:10 --at=-4.4,-2.9 --zoom=11
shot 03_wedding --location=town --wedding=yunseul --projects --season=1 --day=10 --time=11:00 --confetti=2 --confetti_wait=0.8
shot 04_night --location=town --day=25 --season=3 --time=21:00 --at=0,0 --zoom=20
shot 05_town --location=town --season=1 --day=10 --time=12:20 --projects --at=-9.2,11.2 --cam=-6.8,6.2,13.8:-11.6,0.8,7.2:42
shot 06_fishing --season=1 --day=9 --time=10:00 --fish=reel
shot 07_letter --intro --time=06:00
shot 08_cooking --ui=cooking --season=1 --day=10 --time=17:30
shot 09_journal --ui=journal
shot 10_winter --season=3 --day=10 --time=13:30 --greenhouse=built --snowman=3 --at=0.5,-3.2 --zoom=21
