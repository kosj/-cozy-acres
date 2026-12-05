#!/usr/bin/env bash
# ElevenLabs·VARCO Sound에서 받은 소리를 게임용으로 다듬는다.
#   - 앞뒤 무음 자르기(반복 소리는 자르지 않음)
#   - 음악·환경음: 통합 음량 -16 LUFS, OGG
#   - 효과음·UI·음성: 피크 -1 dB, 모노 WAV 44.1 kHz
# 사용: tools/audio/normalize.sh <입력 파일> <id>
#   id 접두사(mus_, amb_, sfx_, ui_, vo_)로 처리 방식을 고른다. 결과는 data/audio_manifest.csv 의 file 경로에 쓴다.
set -euo pipefail

in="$1"
id="$2"
root="$(cd "$(dirname "$0")/../.." && pwd)"
rel="$(awk -F, -v id="$id" 'NR>1 && $1==id {print $3}' "$root/data/audio_manifest.csv")"
loop="$(awk -F, -v id="$id" 'NR>1 && $1==id {print $5}' "$root/data/audio_manifest.csv")"
if [[ -z "$rel" ]]; then
  echo "audio_manifest.csv 에 없는 id: $id" >&2
  exit 1
fi
out="$root/assets/audio/$rel"
mkdir -p "$(dirname "$out")"

trim=""
if [[ "$loop" != "1" ]]; then
  trim="silenceremove=start_periods=1:start_threshold=-50dB,areverse,silenceremove=start_periods=1:start_threshold=-50dB,areverse,"
fi

case "$id" in
  mus_*)
    # 음악: 웹에서 받는 양을 줄이려고 Vorbis q2(약 96kbps). 다시 처음으로 돌아갈 때 끊기지 않게
    # 앞 0.5초는 살짝 키우고 끝 4초는 줄인다(곡 끝맺음이 있어도 부드럽게 이어진다).
    dur="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$in")"
    fade_at="$(awk -v d="$dur" 'BEGIN {printf "%.2f", d - 4.0}')"
    ffmpeg -y -loglevel error -i "$in" -af "loudnorm=I=-16:TP=-1.5:LRA=11,afade=t=in:d=0.5,afade=t=out:st=${fade_at}:d=4" -ar 44100 -c:a libvorbis -q:a 2 "$out"
    ;;
  amb_*)
    ffmpeg -y -loglevel error -i "$in" -af "${trim}loudnorm=I=-16:TP=-1.5:LRA=11" -ar 44100 -c:a libvorbis -q:a 5 "$out"
    ;;
  *)
    peak="$(ffmpeg -i "$in" -af volumedetect -f null - 2>&1 | awk '/max_volume/ {print $5}')"
    gain="$(awk -v p="$peak" 'BEGIN {printf "%.2f", -1.0 - p}')"
    ffmpeg -y -loglevel error -i "$in" -af "${trim}volume=${gain}dB" -ac 1 -ar 44100 -c:a pcm_s16le "$out"
    ;;
esac
echo "$out"
