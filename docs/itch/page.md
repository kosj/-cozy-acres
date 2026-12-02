# itch.io 페이지 준비

## 올릴 파일

GitHub Actions의 "Web build" 실행 결과(Artifacts)에서 받는다.

| 산출물 | itch.io 설정 |
| --- | --- |
| `cozy-acres-web` | 압축(zip) 그대로 올리고 "This file will be played in the browser"를 켠다. 첫 파일이 `index.html`이다. 스레드를 쓰지 않는 빌드라 "SharedArrayBuffer support"는 켜지 않아도 된다. 화면 크기는 1280×720, "Fullscreen button"과 "Mobile friendly"(가로·세로 모두)를 켠다. |
| `cozy-acres-windows` | 압축해서 "Windows"로 표시한다. `CozyAcres.exe` 하나에 데이터가 들어 있다. |

두 산출물 모두 `THIRD-PARTY-NOTICES.txt`(글꼴·엔진 라이선스)를 담고 있다. 게임 첫 화면의 "만든 것과 라이선스"에도 같은 내용이 있다.

## 화면

`tools/itch_shots.sh`로 1920×1080 화면을 한국어·영어로 다시 찍는다(`docs/itch/*.png`, 저장소에는 넣지 않는다).
월드 꾸미기를 더 한 뒤에 찍는 것이 좋다.

## 소개 글 (초안)

### 한국어

**Cozy Acres**에서 들꽃 마을 옆 작은 농장의 첫 봄을 보내요.

- 괭이로 밭을 갈고, 씨를 뿌리고, 물을 주고, 거둬서 출하 상자에 넣으면 밤사이 팔려요.
- 봄 작물 6가지: 순무, 마늘, 감자, 당근, 콜리플라워, 딸기
- 농장 남쪽 길을 따라가면 마을이 있어요. 주민 네 명과 이야기하고 선물하며 친해져요.
- 비 오는 날은 물을 주지 않아도 돼요. 계절이 바뀌면 봄 작물은 시들어요.
- 한국어 / English, 키보드·마우스와 터치 모두 지원

조작: WASD 걷기, 왼쪽 클릭(C) 도구, 오른쪽 클릭(E) 말 걸기·수확, 1–8 도구 고르기, Esc 메뉴

### English

Spend your first spring on a small farm next to Wildflower Village in **Cozy Acres**.

- Till, sow, water and harvest, then drop your crops in the shipping bin to sell them overnight.
- Six spring crops: turnip, garlic, potato, carrot, cauliflower and strawberry.
- Follow the path south to the village. Chat with four villagers and give gifts to become friends.
- Rain waters your crops for you. Spring crops wither when the season changes.
- Korean and English, keyboard and mouse or touch.

Controls: WASD to walk, left-click (C) to use a tool, right-click (E) to talk or harvest, 1–8 to pick a tool, Esc for the menu.

### 태그 후보

farming, cozy, relaxing, 3D, life-simulation, cute, singleplayer, Korean
