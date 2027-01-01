#!/usr/bin/env bash
# itch.io 페이지용 화면을 1920x1080으로 다시 찍는다(영어 화면). 결과: docs/itch/en/*.png, 표지 배경 docs/itch/cover_bg.jpg, 게임 창 배경 장면 docs/itch/embed_scene.jpg
#   GODOT=/path/to/godot tools/itch_shots.sh
# 번호가 페이지에 올리는 순서다. --clean 은 할 일·새 소식 쪽지를, --quiet 는 알림 글을, --nomail 은 우체통 위 봉투를 지운다.
# 둘씩 함께 찍는다(저장 폴더를 따로 준다). GPU 없는 컴퓨터에서 약 3분.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/docs/itch/en"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$OUT"
export OUT TMP GODOT
shot() {
  local name=$1 size=$2; shift 2
  mkdir -p "$TMP/$name"
  XDG_DATA_HOME="$TMP/$name" xvfb-run -a -s "-screen 0 2000x2000x24" "$GODOT" --path . --rendering-driver opengl3 --audio-driver Dummy \
    --resolution "$size" --fixed-fps 60 res://tests/screenshot.tscn -- --fast --lang=en --out="$OUT/$name.png" --quality=high --clean --quiet "$@" >/dev/null 2>&1
  echo "$OUT/$name.png"
}
export -f shot
xargs -P 2 -I{} bash -c 'shot {}' <<'LIST'
01_field 1920x1080 --nomail --demo --field=tomato,corn,eggplant,watermelon --season=1 --day=12 --time=09:00 --at=5.5,5.5 --face=8,6 --zoom=13
02_farm 1920x1080 --nomail --life --spouse=yunseul --season=1 --day=10 --time=16:00 --at=-2.2,-0.9 --face=-1,4 --npc=yunseul:-1.2,-1.3:-3,2 --pet=-3.6,-1.5:-1,4 --cam=-0.4,5.0,7.6:-2.0,0.9,-3.0:46
03_stars 1920x1080 --location=town --season=3 --day=25 --time=20:30 --projects --play=stars --after=9
04_festival 1920x1080 --location=town --season=0 --day=24 --time=12:00 --projects --play=flower --after=9
05_wedding 1920x1080 --location=town --wedding=yunseul --projects --season=1 --day=10 --time=11:00 --confetti=2 --confetti_wait=0.8
06_fishing 1920x1080 --nomail --season=1 --day=9 --time=10:00 --fish=reel
07_town 1920x1080 --location=town --season=1 --day=10 --time=12:20 --projects --at=-10.3,9.8 --face=-11.2,7 --cam=-7.0,6.0,14.0:-12.0,0.5,7.6:42
08_winter 1920x1080 --nomail --season=3 --day=10 --time=13:30 --greenhouse=built --snowman=3 --at=0.5,-3.2 --zoom=21
09_cooking 1920x1080 --nomail --ui=cooking --season=1 --day=10 --time=17:30
10_journal 1920x1080 --nomail --ui=journal
cover_bg 1260x1000 --nohud --nomail --life --spouse=yunseul --season=1 --day=10 --time=17:40 --at=-1.9,-0.7 --face=0.2,4 --npc=yunseul:-1.05,-0.9:-2.6,0.6 --pet=-2.75,-0.3:0,4 --cam=0.2,1.9,4.2:-1.85,0.42,-3:46
embed_scene 1920x1080 --nohud --nomail --life --spouse=yunseul --season=1 --day=10 --time=18:20 --demo --field=tomato,corn,eggplant,watermelon --at=1.5,0.6 --face=3,8 --npc=yunseul:2.3,0.4:1,3 --pet=0.8,0.9:2,6 --cam=6.5,2.6,10.5:4.2,1.2,0:50
LIST
python3 - "$OUT" "$PWD/docs/itch" <<'PY'
import os, sys
from PIL import Image
for name in ("cover_bg", "embed_scene"):
    src = f"{sys.argv[1]}/{name}.png"
    Image.open(src).convert("RGB").save(f"{sys.argv[2]}/{name}.jpg", quality=92, optimize=True)
    os.remove(src)
PY
