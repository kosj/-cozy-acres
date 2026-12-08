#!/usr/bin/env bash
# VARCO Sound에서 내려받은 배경음 mp3를 게임에 넣는다.
#   tools/audio/import_varco_music.sh <mp3가 든 폴더> [godot 실행 파일]
# 파일 이름(VARCO가 붙인 곡 이름)으로 id를 찾는다. 생성 한 번에 후보가 _1·_2 두 곡이라 기본은 _1을 쓰고,
# _1이 없으면 _2를 쓴다. 다듬기는 normalize.sh(음악: -16 LUFS, 끝 4초 줄임, MP3 96kbps),
# 그다음 Godot 가져오기에서 반복(loop)을 켜고 목록 status 를 in_game 으로 바꾼다.
set -euo pipefail

src="$1"
godot="${2:-godot}"
root="$(cd "$(dirname "$0")/../.." && pwd)"

declare -A NAMES=(
  [mus_title]="Harvest harmony"
  [mus_spring]="Springtime farm melodies"
  [mus_summer]="Sunny summer vibes"
  [mus_fall]="Autumn harvest melody"
  [mus_winter]="Winter hearth melody"
  [mus_town]="Village plaza melody"
  [mus_evening]="Golden sunset melody"
  [mus_night]="Starry night serenity"
)

for id in "${!NAMES[@]}"; do
  name="${NAMES[$id]}"
  pick=""
  for n in 1 2; do
    if [[ -f "$src/${name}_${n}.mp3" ]]; then
      pick="$src/${name}_${n}.mp3"
      break
    fi
  done
  if [[ -z "$pick" ]]; then
    echo "없음: ${name}_1.mp3 ($id)" >&2
    continue
  fi
  "$root/tools/audio/normalize.sh" "$pick" "$id"
done

# 새 파일의 .import 를 만들고, 음악은 반복을 켠 뒤 다시 가져온다.
"$godot" --headless --path "$root" --import >/dev/null 2>&1 || true
for f in "$root"/assets/audio/music/mus_*.mp3.import; do
  sed -i 's/^loop=false/loop=true/' "$f"
done
"$godot" --headless --path "$root" --import >/dev/null 2>&1 || true

for id in "${!NAMES[@]}"; do
  if [[ -f "$root/assets/audio/music/$id.mp3" ]]; then
    sed -i "/^$id,/s/,todo\$/,in_game/" "$root/data/audio_manifest.csv"
  fi
done
ls -la "$root"/assets/audio/music/
