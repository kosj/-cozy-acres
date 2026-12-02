# 사운드 공정: ElevenLabs → Godot

목록은 `data/audio_manifest.csv` 한 곳에서 관리한다. 게임(`AudioDirector`)도 같은 파일에서 id → 파일 경로를 읽는다.
파일이 아직 없으면 게임은 소리 없이 넘어가므로, 생성 전에도 코드를 먼저 붙여 둘 수 있다.

## 목록 열

| 열 | 뜻 |
| --- | --- |
| `id` | 코드에서 부르는 이름. `sfx_`, `ui_`, `vo_`, `amb_`, `mus_` 접두사 |
| `category` | tool, footstep, ui, crop, nature, voice, amb, music |
| `file` | `assets/audio/` 아래 경로 |
| `generator` | `sfx` = Sound Effects, `music` = Eleven Music |
| `loop` | 1이면 이음매 없는 반복 소리로 생성 |
| `duration_s` | 목표 길이(초) |
| `prompt` | 영어 프롬프트 |
| `status` | todo → generated → picked → normalized → in_game |

현재 72개: 효과음 60, 환경음 6, 음악 6.

## 순서

1. 크레딧이 초기화되면(12월 15일) 효과음·환경음·음악을 하나씩 시험 생성해 실제 크레딧 소모량을 잰다.
2. 남는 크레딧으로 효과음 → 환경음 → 음악 순서로 만든다. 음악이 가장 비싸므로 마지막에 판단한다.
3. 항목마다 후보 2~3개 중 하나를 고르고 `status`를 `picked`로 바꾼다.
4. `tools/audio/normalize.sh`로 무음 구간을 자르고 음량을 맞춘다(음악·환경음 -16 LUFS, 효과음 피크 -1 dB).
5. `assets/audio/`에 넣으면 끝. 반복 소리는 Godot 가져오기 설정에서 Loop를 켠다.

## 웹에서 지킬 점

- 브라우저는 사용자가 화면을 누르기 전에 소리를 내지 않는다. 첫 화면(boot)이 탭을 받고 `AudioDirector.unlock()`을 부른다.
- 웹 빌드는 Web Audio 샘플 재생이라 일부 버스 효과가 제한된다. 리버브 같은 효과는 파일에 미리 입힌다.
- 음악·환경음은 OGG, 짧은 효과음은 WAV.

## 상업 이용

출시 게임에 쓰기 전에 사용 중인 ElevenLabs 요금제의 상업 이용 조건을 확인한다.
