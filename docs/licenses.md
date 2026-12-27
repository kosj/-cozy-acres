# 에셋과 라이선스

게임에 들어가는 모든 파일의 출처와 라이선스. itch.io 등에서 무료·유료로 배포해도 되도록,
돈을 내거나 따로 허락받아야 하는 에셋은 넣지 않는다.

- 아래 표에 없는 파일이 `assets/`에 들어오면 `tests/licenses_test.gd`가 실패한다(CI).
  새 에셋을 넣을 때는 이 표에 먼저 한 줄을 적는다.
- 게임 안 첫 화면의 "만든 것과 라이선스"(`src/ui/credits.gd`)에 저작권 표시와 라이선스 전문이 나온다.
- 웹 빌드에는 같은 내용이 `THIRD-PARTY-NOTICES.txt`로 함께 들어간다(`tools/write_notices.gd`, CI).

## 표

| 경로 | 내용 | 출처 | 라이선스 | 지킬 것 |
| --- | --- | --- | --- | --- |
| `assets/fonts/Gaegu-*` | 손글씨 글꼴 Gaegu Bold (KS X 1001 한글 2,350자 + 라틴으로 줄임) | [google/fonts](https://github.com/google/fonts/tree/main/ofl/gaegu) | SIL OFL 1.1 | 라이선스 전문 함께 배포. 글꼴만 따로 팔지 않기 |
| `assets/fonts/GowunDodum-*` | 본문 글꼴 Gowun Dodum (같은 방식으로 줄임) | [google/fonts](https://github.com/google/fonts/tree/main/ofl/gowundodum) | SIL OFL 1.1 | 위와 같음 |
| `assets/ui/fonts/*` | 위 두 글꼴의 Godot 설정(굵기, 글자 사이) | 이 프로젝트 (`tools/build_ui_theme.gd`) | 위 글꼴과 같음 | — |
| `assets/models/*` | 3D 모델·텍스처 | 이 프로젝트 계정으로 VARCO 3D(NC AI)에서 만들고 Blender로 다듬음 (`art_source/README.md`) | VARCO 3D 이용약관: 유료 플랜 생성물은 상업 이용 가능. 무료 플랜·Public(CC BY 4.0)은 출처 표시 | 게임 안 라이선스 화면에 "VARCO 3D" 표시 |
| `assets/ui/icons/<채집물>.png` | 채집물 8가지(달래·민들레·산딸기·오디·알밤·표고버섯·겨울딸기·솔방울) 아이콘과 땅에 세우는 그림 | 이 프로젝트 계정으로 VARCO 이미지 생성(원화 `art_source/varco/forage_*_concept.png`) → 배경 오려 냄(`tools/icons/cutout.py`) | 위 3D 모델과 같음 | 위와 같음 |
| `assets/ui/icons/<물고기>.png`, `fishing_rod.png` | 물고기 10가지(붕어·피라미·송사리·버들치·잉어·메기·쏘가리·미꾸라지·빙어·황금 잉어)와 낚싯대 아이콘 | 이 프로젝트 계정으로 VARCO 이미지 생성(원화 `art_source/varco/fish_*_concept.png`, `tool_fishing_rod_concept.png`) → 배경 오려 냄(`tools/icons/cutout.py`) | 위 3D 모델과 같음 | 위와 같음 |
| `assets/ui/icons/<요리·선물>.png` | 요리 10가지(감자전·군옥수수·붕어찜·매운탕·산나물 비빔밥·수박화채·군밤·호박죽·군고구마·빙어튀김)와 꽃다발·나무 기러기 아이콘 | 이 프로젝트 계정으로 VARCO 이미지 생성(원화 `art_source/varco/food_*_concept.png` 등) → 배경 오려 냄(`tools/icons/cutout.py`) | 위 3D 모델과 같음 | 위와 같음 |
| `assets/ui/icons/*` | 아이템 아이콘 | 위 3D 모델을 Blender로 찍음 (`tools/blender/render_icons.py`, `tools/icons/seed_pouch.py`) | 위 3D 모델과 같음 | 위와 같음 |
| `assets/ui/portraits/*` | 대화창 주민 얼굴 | 이 프로젝트 계정으로 VARCO(이미지 편집)에서 주민 원화(`art_source/varco/npc_*_concept.png`)를 바탕으로 그림. 원본은 `art_source/varco/portrait_*_raw.png` | 위 3D 모델과 같음 | 위와 같음 |
| `assets/ui/splash/splash.png` | 엔진이 켜지는 동안 보이는 첫 그림(크라프트지 위 종이 카드, Cozy Acres, 새싹 여덟 개). 고도 기본 로고 대신 | 이 프로젝트에서 Pillow 로 그림(글자는 Gaegu Bold) | 이 프로젝트, 글꼴은 Gaegu OFL | — |
| `assets/ui/title_bg.jpg` | 첫 화면 배경(해 질 녘 농장) | 게임 화면을 찍음(`tests/screenshot.gd --cam`) | 위 3D 모델과 같음(게임 장면) | 위와 같음 |
| `assets/ui/paper_grain.png` | 크라프트지 결 | 이 프로젝트 (`tools/ui/make_paper_grain.py`) | 이 프로젝트 소유 | — |
| `assets/ui/theme.tres` | UI 테마 | 이 프로젝트 (`tools/build_ui_theme.gd`) | 이 프로젝트 소유 | — |
| `assets/shaders/*` | 땅·풀·물·흙·들꽃·덤불 셰이더 | 이 프로젝트 | 이 프로젝트 소유 | — |
| `assets/textures/*` | 들꽃 아틀라스, 덤불 잎 무늬 | 이 프로젝트 (`tools/decor/make_decor_textures.py`, 코드로 그림) | 이 프로젝트 소유 | — |
| `assets/audio/*` | 효과음·환경음(첫 판) | 대부분 이 프로젝트가 코드로 합성(`tools/audio/make_sfx.py`). 새소리 환경음·동전·떨어뜨림·발소리 일부는 Kenney Starter Kit(3D Platformer, City Builder, FPS)의 소리를 다듬음 | 합성: 이 프로젝트 소유. Kenney 소리: CC0 1.0(저장소 README) | 없음(Kenney 는 크레딧에 예의로 적음). 나중에 ElevenLabs Starter(유료)로 바꾸는 소리는 구독 중에 만든 것만 쓴다 |
| `assets/models/decor/gift_*.scn`, 아이콘 `deco_pinwheels`·`deco_lotus`·`deco_mums`·`deco_stonelamp` | 큰 주문 선물 네 가지 | 이 프로젝트 (`tools/decor/make_order_gifts.gd`, 코드로 만든 모양) | 이 프로젝트 소유 | — |
| `icon.svg` | 게임 아이콘 | 이 프로젝트 | 이 프로젝트 소유 | — |
| `icon.ico` | 윈도우 실행 파일·창 아이콘(icon.svg 를 16~256px 로 그려 묶음) | 이 프로젝트 | 이 프로젝트 소유 | — |

## 엔진

Godot Engine은 MIT 라이선스다. 엔진 저작권 표시와, 엔진 안에 들어 있는 라이브러리(FreeType 등)의
저작권 표시·라이선스를 함께 배포해야 한다. 게임 안 라이선스 화면이 `Engine.get_license_text()`,
`Engine.get_copyright_info()`, `Engine.get_license_info()`로 엔진이 가진 목록을 그대로 보여 주므로
엔진 버전이 바뀌어도 따로 고칠 것이 없다.

## 확인할 것

- VARCO 3D: 계정 등급이 `NC_MEMBER`로 나온다. 상업 배포 전에 이 등급이 유료(상업 이용 가능) 플랜과 같은지
  VARCO 계정 화면이나 NC AI에 확인한다. 어느 쪽이든 출처 표시는 이미 하고 있다.
- ElevenLabs: 2026-12-02 기준 Starter(유료) 플랜. 소리를 만들 때 구독이 유지되어 있어야 한다.
- VARCO Sound(NCSOFT): 배경음 8곡(`assets/audio/music/`, 목록 generator `varco`). 2026-12-05 MAX(유료) 등급 계정으로 생성.
  0.11 효과음 5개(`sfx_dog_bark`, `sfx_dog_happy`, `sfx_letter_open`, `sfx_cook`, `sfx_mailbox`)도 같은 계정으로 생성(audio_manifest generator `varco`).
  이 가운데 `sfx_mailbox`는 받은 파일이 무음이라 0.13에서 코드로 합성한 소리로 바꿨다(generator `synth`).
  상업적 이용 범위는 VARCO Sound 이용약관을 따른다(출시 전에 약관의 생성물 이용 조항을 한 번 더 확인할 것).
