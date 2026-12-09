# 사운드 공정: ElevenLabs → Godot

목록은 `data/audio_manifest.csv` 한 곳에서 관리한다. 게임(`AudioDirector`)도 같은 파일에서 id → 파일 경로를 읽는다.
파일이 아직 없으면 게임은 소리 없이 넘어가므로, 생성 전에도 코드를 먼저 붙여 둘 수 있다.

## 목록 열

| 열 | 뜻 |
| --- | --- |
| `id` | 코드에서 부르는 이름. `sfx_`, `ui_`, `vo_`, `amb_`, `mus_` 접두사 |
| `category` | tool, footstep, ui, crop, nature, voice, amb, music |
| `file` | `assets/audio/` 아래 경로 |
| `generator` | `sfx` = Sound Effects, `music` = Eleven Music, `varco` = VARCO Sound 음악 |
| `loop` | 1이면 이음매 없는 반복 소리로 생성 |
| `duration_s` | 목표 길이(초) |
| `prompt` | 영어 프롬프트 |
| `status` | todo → generated → picked → normalized → in_game |

현재 74개: 효과음 60, 환경음 6, 음악 8.

## 첫 판(지금 들어 있는 소리)

ElevenLabs 크레딧이 채워지기 전에 소리 자리를 채운 첫 판이다(`status` = `placeholder`).
`tools/audio/make_sfx.py`가 효과음 52개와 환경음 6개를 만든다.

- 대부분 코드로 합성: 흙 부스러기(짧은 잡음 알갱이), 나무·쇠·돌 울림(감쇠하는 사인 여러 개), 물방울(올라가는 짧은 사인),
  바람 가르는 소리(가운데 주파수가 움직이는 잡음), 마림바·글로켄슈필 알림음, 귀뚜라미, 빗소리.
- Kenney Starter Kit(CC0)에서 가져와 다듬은 것: 낮 새소리 환경음, 동전, 떨어뜨림, 발소리(잘라서 풀·흙·돌·나무로).
- 효과음은 WAV(가져올 때 QOA 압축), 환경음은 OGG(가져오기에서 반복 켬). 마을 환경음은 마을 묶음(town.pck)에 넣는다.
- 게임이 쓰는 자리: 도구 휘두름·내려침, 발소리(바닥 종류: 돌 광장·흙길·밭·풀), 시간대별 환경음(아침·낮·저녁·밤, 비),
  알림, 잠자기·문, 메뉴의 효과음·배경음 음량.
- 아직 없는 것: 주민 목소리. 나중에 같은 id 의 파일만 바꿔 넣으면 된다.
- `tests/assets_test`가 코드가 부르는 소리 id 가 목록에 있는지, 파일이 불러와지는지, 환경음이 반복하는지 본다.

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

## 웹 재생 방식(2026-12-09)

- 배경음·환경음은 `PLAYBACK_TYPE_STREAM`(조금씩 풀며 틀기), 효과음·UI음은 웹 기본 Sample.
  Sample은 처음 틀 때 곡 전체를 한꺼번에 풀어 브라우저에 넘긴다: PC 브라우저에서 저녁 곡 412ms, 밤 곡 460ms,
  밤 환경음 79ms 멈췄고 휴대폰은 17:00·20:00에 0.5초씩 멈췄다. 곡마다 PCM 40MB 넘게 든다.
- 스레드 없는 웹 빌드는 스트림 소리를 메인 루프에서 섞으므로 프레임이 오래 멈추면 음악이 잠깐 끊길 수 있다.
  그래서 `audio/driver/output_latency.web=150`(기본 50)으로 여유를 둔다. 효과음은 Sample이라 이 지연과 상관없다.
- 성능 재기 보고서에 5ms 넘게 걸린 `틀기 <id>`가 찍힌다. `&clock=1658`로 시작 시각을 정해 바뀌는 순간을 잴 수 있다.
