# itch.io 출시 절차

페이지 글과 화면은 [page.md](page.md)에 있다. 여기는 페이지 설정, 자동 업로드, 버전을 올려 출시하는 순서다.

## 1. 페이지 만들기 (한 번)

itch.io → Dashboard → **Create new project**

| 칸 | 값 |
| --- | --- |
| Title | Cozy Acres |
| Project URL | 원하는 주소(예: `cozy-acres`). 아래 `ITCH_GAME` 에 쓴다. |
| Kind of project | **HTML** (브라우저에서 바로 하고, 윈도우판은 내려받기로 함께 둔다) |
| Classification | Games |
| Release status | 음악까지 들어갔으니 Released 를 권한다(조금 더 다듬을 거면 In development) |
| Pricing | 무료 / 기부 받기 등 원하는 대로 |

**Embed options** (Kind of project 가 HTML 일 때 나온다)

| 칸 | 값 | 까닭 |
| --- | --- | --- |
| Viewport dimensions | 1280 × 720 | 게임이 창 크기에 맞춰 늘어나고 줄어든다. |
| Mobile friendly | 켬, Orientation: Default | 휴대폰 가로·세로 모두 화면이 맞춰진다. |
| Fullscreen button | 켬 | |
| Automatically start on page load | 끔 | 누르고 시작해야 브라우저가 소리를 막지 않는다. |
| SharedArrayBuffer support | 끔 | 스레드를 쓰지 않는 빌드라 필요 없다. 켜면 오히려 일부 브라우저에서 안 뜰 수 있다. |
| Enable scrollbars | 끔 | |

**Details**

- Description: page.md 의 소개 글(한국어 + 영어)
- Genre: Simulation, Tags: page.md 의 태그 후보
- Cover image: `docs/itch/cover.png` (`python3 tools/itch_cover.py`, 1260×1000)
- Screenshots: `docs/itch/en/*.png` (`tools/itch_shots.sh`, 1920×1080)
- Theme(Edit theme): Background image `docs/itch/background.png`(반복), Embed BG `docs/itch/embed_bg.png`(1280×720). 둘 다 `python3 tools/itch_backgrounds.py`.
  색은 BG `#26352B`, BG2 `#F3E9D2`, Text `#26352B`, Link `#2F6B2F`, Button `#3F7A34`.
- Languages: Korean, English / Inputs: Keyboard, Mouse, Xbox controller(게임패드), Touchscreen / Made with: Godot
- **Generative AI disclosure: Yes.** 어디에 썼는지 고르는 칸은 아래처럼 체크한다.
  - Graphics: 켬. 3D 모델·텍스처, 주민 얼굴 그림, 첫 화면 배경, 채집물 그림을 VARCO 3D로 만들었다(`docs/licenses.md`).
  - Text & Dialog: 켬. 대사와 화면 글을 AI(Claude)와 함께 썼다.
  - Code: 켬. 코드를 AI(Claude)와 함께 썼다.
  - Sound: 켬. 배경음 8곡을 VARCO Sound(NCSOFT)로 만들었다(효과음은 코드로 합성하거나 Kenney CC0를 다듬음).
  - itch.io는 손으로 고친 것도 AI가 만든 결과물이면 "Yes"로 적으라고 한다.

## 2. 자동 업로드 설정 (한 번)

태그를 올리면 GitHub Actions 가 검사·빌드 뒤 itch.io 에 올린다(`.github/workflows/web.yml` 의 `release` 작업, butler 사용).

1. itch.io → Settings → **API keys** → Generate new API key. 이 키는 비밀번호처럼 다룬다.
2. GitHub 저장소 → Settings → Secrets and variables → Actions
   - **Secrets** 에 `BUTLER_API_KEY` = 1번의 키 (직접 붙여 넣는다)
   - **Variables** 에 `ITCH_GAME` = `itch사용자명/프로젝트주소` (예: `kosj/cozy-acres`)
3. 둘 중 하나라도 없으면 itch.io 업로드는 건너뛰고(알림만 남긴다) GitHub 릴리스만 만든다.

## 3. 출시할 때마다

1. `project.godot` 의 `config/version` 을 올린다(예: `0.9.0` → `0.9.1`). 첫 화면 오른쪽 아래와 윈도우 실행 파일 속성에 이 번호가 찍힌다.
2. 커밋하고 main 에 푸시한다(테스트·웹 배포).
3. 같은 번호로 태그를 올린다.
   ```
   git tag v0.9.1
   git push origin v0.9.1
   ```
   태그와 `config/version` 이 다르면 release 작업이 멈춘다.
4. Actions "Web build" 가 끝나면
   - GitHub Releases 에 `cozy-acres-<버전>-web.zip`, `cozy-acres-<버전>-windows.zip` 이 붙는다.
   - itch.io 에 `html5`(웹)·`windows` 채널로 올라간다(같은 채널로 다시 올리면 바뀐 부분만 올라간다).
5. **처음 한 번만**: itch.io 편집 화면 Uploads 에서 `html5` 업로드의 "This file will be played in the browser" 를 켜고,
   전에 손으로 올린 파일이 있으면 지운다. 윈도우 업로드에 Windows 표시가 붙었는지 본다.

## 3-1. 손으로 올리기(자동 업로드 없이)

API 키를 등록하지 않았거나 먼저 한 번 올려 보고 싶을 때.

1. 웹 zip 을 준비한다: GitHub Releases 의 `cozy-acres-<버전>-web.zip`(태그를 올린 경우), 또는 Actions "Web build" 실행의
   Artifacts `cozy-acres-web`. zip 을 풀지 말고 그대로 올린다. 맨 위에 `index.html` 이 있다.
2. itch.io 편집 화면 → Uploads → **Upload files** 로 올리고 "This file will be played in the browser" 를 켠다.
3. 윈도우판 zip 도 올려 "Windows" 를 표시한다.
4. 나중에 자동 업로드(butler)로 바꾸면 손으로 올린 파일은 지운다(같은 게임이 두 번 보이지 않게).

itch.io 의 HTML zip 조건(파일 1,000개 이하, 풀었을 때 500MB 이하, 파일 하나 200MB 이하, `index.html` 포함)은 넉넉히 맞는다.
웹 빌드는 파일 20개, 풀었을 때 약 128MB(0.13.0 기준: `index.pck` 53MB, `town.pck` 33MB, 엔진 `index.wasm` 25MB, 배경음 17MB).

## 4. 올리기 전 확인

- [ ] 실제 휴대폰(안드로이드 크롬, 아이폰 사파리)에서 itch.io 페이지로 열어 보기: 터치 조작, 세로 화면, 소리
- [ ] 게임패드로 한 바퀴(메뉴, 가방, 대화)
- [ ] 윈도우판 실행: 아이콘, 창 이름, 전체 화면 전환, 저장(`%APPDATA%\CozyAcres\`)
- [ ] 배경음 음량과 분위기(휴대폰 스피커·이어폰), 메뉴의 음량 조절
- [ ] VARCO Sound 약관에서 생성 음악의 상업적 이용 조건 확인(`docs/licenses.md`)
- [ ] 페이지 미리 보기에서 표지·화면·소개 글, AI 표시 확인

## 알아 둘 것

- **itch.io 와 같은 환경 검사**: itch.io 는 게임을 다른 주소(html-classic.itch.zone)의 하위 폴더에 두고 페이지 안 iframe 으로 띄운다.
  CI 의 브라우저 검사가 같은 모양(다른 주소의 iframe, `/html/<번호>/` 폴더)으로도 띄워, 농장 진입·마을 묶음 받기·저장이 되는지 본다
  (`python3 tests/web/smoke.py build/web --itch`).
- **사파리(아이폰)**: iframe 안 게임의 저장은 브라우저 정책에 따라 itch.io 를 오래 방문하지 않으면 지워질 수 있다.
  소개 글의 "저장 파일 백업" 안내를 그대로 둔다. itch.io 의 Fullscreen 버튼으로 키우면 조작이 편하다.

- **저장 위치**: 브라우저판은 그 브라우저의 IndexedDB(`/userfs/CozyAcres/`)에 남는다. itch.io 는 모든 HTML 게임이 같은 주소에서 돌지만,
  게임 이름 폴더(프로젝트 설정 `custom_user_dir_name`) 안에 있어서 다른 게임과 겹치지 않는다. 브라우저 검사(`tests/web/smoke.py`)가 이 자리를 확인한다.
  주소가 바뀌어도(GitHub Pages ↔ itch.io) 저장은 따로다.
- **윈도우 경고**: 코드 서명을 하지 않아 처음 실행할 때 SmartScreen 경고가 뜰 수 있다. 소개 글에 "추가 정보 → 실행" 안내를 넣어 두었다.
- **버전 번호**: 0.9.x 는 출시 후보, 음악까지 들어가면 1.0.0 으로 올리는 것을 권한다.
