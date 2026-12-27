# 사운드 공정: ElevenLabs → Godot

목록은 `data/audio_manifest.csv` 한 곳에서 관리한다. 게임(`AudioDirector`)도 같은 파일에서 id → 파일 경로를 읽는다.
파일이 아직 없으면 게임은 소리 없이 넘어가므로, 생성 전에도 코드를 먼저 붙여 둘 수 있다.

## 목록 열

| 열 | 뜻 |
| --- | --- |
| `id` | 코드에서 부르는 이름. `sfx_`, `ui_`, `vo_`, `amb_`, `mus_` 접두사 |
| `category` | tool, footstep, ui, crop, nature, voice, amb, music |
| `file` | `assets/audio/` 아래 경로 |
| `generator` | `sfx` = Sound Effects, `music` = Eleven Music, `varco` = VARCO Sound, `synth` = 이 저장소의 `make_sfx.py` |
| `loop` | 1이면 이음매 없는 반복 소리로 생성 |
| `duration_s` | 목표 길이(초) |
| `prompt` | 영어 프롬프트 |
| `status` | todo → generated → picked → normalized → in_game |

현재 92개: 효과음 64, 목소리 13, 환경음 7, 음악 8.

## 첫 판(지금 들어 있는 소리)

ElevenLabs 크레딧이 채워지기 전에 소리 자리를 채운 첫 판이다(`status` = `placeholder`).
`tools/audio/make_sfx.py`가 효과음 58개(0.12 축제 놀이의 북·수박씨·소원 등 6개 포함)와 환경음 6개를 만든다.

- 대부분 코드로 합성: 흙 부스러기(짧은 잡음 알갱이), 나무·쇠·돌 울림(감쇠하는 사인 여러 개), 물방울(올라가는 짧은 사인),
  바람 가르는 소리(가운데 주파수가 움직이는 잡음), 마림바·글로켄슈필 알림음, 귀뚜라미, 빗소리.
- Kenney Starter Kit(CC0)에서 가져와 다듬은 것: 낮 새소리 환경음, 동전, 떨어뜨림, 발소리(잘라서 풀·흙·돌·나무로).
- 효과음은 WAV(가져올 때 QOA 압축), 환경음은 OGG(가져오기에서 반복 켬). 마을 환경음은 마을 묶음(town.pck)에 넣는다.
- 게임이 쓰는 자리: 도구 휘두름·내려침, 발소리(바닥 종류: 돌 광장·흙길·밭·풀), 시간대별 환경음(아침·낮·저녁·밤, 비),
  알림, 잠자기·문, 메뉴의 효과음·배경음 음량.
- `tests/assets_test`가 코드가 부르는 소리 id 가 목록에 있는지, 파일이 불러와지는지, 환경음이 반복하는지 본다.
  효과음은 파일 속 소리도 잰다: 무음이거나, 첫 소리가 0.15초 넘게 늦거나(나무 쓰러짐은 빼고), 혼자 너무 크면 실패한다.

### 주민 목소리

말이 되지 않는 짧은 소리를 코드로 합성한다(`make_sfx.py`의 `voice()`: 성대 톱니파에 모음의 울림 셋을 건 것).

- 감탄: `vo_npc_hey`·`yay`·`oh`·`hmm`·`huh`·`sigh`·`laugh`, 주인공 하품 `vo_player_yawn`. `AudioDirector.play_voice(id, npc)`로 부른다.
- 대화 웅얼거림: 글이 찍히는 동안 네 글자마다 그 글자의 모음에 가까운 `vo_say_a·e·i·o·u`를 작게 낸다(`AudioDirector.say_letter`).
- 주민마다 높이가 다르다(`NpcData.voice_pitch`: 바우 0.64 ~ 하늘 1.28).
- 사람이 녹음하거나 생성한 목소리로 바꾸려면 같은 id 의 파일만 바꿔 넣으면 된다.

## 배경음(VARCO Sound)

VARCO Sound(NCSOFT)의 음악 생성으로 8곡을 만든다(연주곡, 생성 한 번에 후보 2곡). 프롬프트는 목록의 `prompt` 열.

| id | 언제 |
| --- | --- |
| `mus_title` | 첫 화면(웹은 첫 탭 뒤부터). Harvest harmony_1 |
| `mus_spring`·`mus_summer`·`mus_fall`·`mus_winter` | 농장 낮(5~17시), 계절마다 |
| `mus_town` | 마을 낮 |
| `mus_evening` | 어디서나 17~20시 |
| `mus_night` | 어디서나 20시~새벽 |

- 들어간 곡(2026-12-06): Springtime farm melodies_1(봄), Harvest harmony_1(타이틀), Sunny summer vibes_1, Autumn harvest melody_1,
  Winter hearth melody_1, Village plaza melody_1, Golden sunset melody_1, Starry night serenity_1. 모두 146~185초, 합쳐 15MB.
- 음량: 곡은 -16 LUFS 로 맞추고 Music 버스를 -10 dB 로 둬서 효과음 아래에 깔린다(환경음 버스 -6 dB, 환경음 파일 약 -33 LUFS).
- 곡을 고르는 곳: `Location.music_at()`(장소의 `music` 이 `"season"` 이면 계절 곡). 10분마다 다시 묻고, 바뀌면 2초 교차 전환.
- 다듬기: `tools/audio/normalize.sh <mp3> <id>` → -16 LUFS, 끝 4초 줄임, MP3 96kbps(2026-12-08 OGG에서 바꿈: Godot는 OGG를 불러올 때 쪽마다 쪼개 읽어 PC에서도 한 곡 14~290ms, 웹 휴대폰에서 0.4~1.8초 멈췄다. MP3는 2~4ms). 가져오기에서 Loop 를 켠다.
- 웹: 첫 화면에 필요한 `mus_title`·`mus_spring`만 기본 묶음에, 나머지는 마을 묶음(town.pck)에 넣어 뒤에서 받는다.
  받기 전에는 그 곡 자리가 조용하고, 받은 뒤 다음 10분에 나온다.
- 받기: VARCO 결과 파일은 S3 주소로 오는데, 작업 공간 네트워크 허용 목록에 없으면 VARCO 라이브러리에서 내려받아 넣는다.
- 넣기: `tools/audio/import_varco_music.sh <mp3 폴더> [godot]` 가 곡 이름으로 id 를 찾아(후보 _1 먼저) 다듬고, 반복을 켜고, 목록 status 를 in_game 으로 바꾼다.

## 순서(ElevenLabs)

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

## 웹 재생 방식(2026-12-11)

참고: Godot "Web export in 4.3" 진행 보고 — 스레드 없는 웹 빌드에서 Stream 재생은 메인 스레드에서 프레임마다 섞어서
프레임이 떨어지면 소리가 깨진다. 그래서 웹 기본이 Sample 이고, 느린 기기는 레벨을 불러올 때
`AudioServer.register_stream_as_sample()` 로 미리 바꿔 두라고 권한다.

- 배경음: 웹 첫 화면(`tools/web_shell/shell.template.html`)의 `window.cozyMusic` 이 브라우저 `<audio>` 로
  빌드 옆 `music/*.mp3` 를 받아 가며 튼다(Web Audio 게인으로 크기·교차 전환, iOS 도 됨). 게임 묶음(.pck)에서 뺐다
  (첫 묶음 25.4→21.4MB, 마을 묶음 27.4→15.3MB). 빌드할 때 `assets/audio/music/*.mp3` 를 `build/web/music/` 에 복사한다.
  전체·배경음 크기 설정은 0.25초마다 `cozyMusic.setVolume` 으로 옮긴다. 첫 터치(pointerdown·keydown 등) 때 소리를 연다.
- 효과음·UI음·환경음: 웹 기본 Sample. 첫 화면에 머무는 동안 효과음을 한 프레임에 하나씩, 나머지(환경음, 게임 중 받은 소리)는
  불러오기 카드가 떠 있을 때 한꺼번에 Sample 로 바꾼다(`register_pending_samples`, PC 브라우저 58개 약 1초).
- 2026-12-09 에 배경음·환경음을 Stream 으로 바꿨다가(17:00·20:00 멈춤 때문) 게임 중 소리가 끊겨 위 방식으로 바꿨다.
- PC(윈도우)판은 그대로: 소리 스레드가 따로 돌아 Stream 으로 문제없다.
- 웹 검사(`tests/web/smoke.py`)가 마을에서 키를 누른 뒤 배경음이 실제로 흐르는지(`cozyMusic.state()`) 본다.
