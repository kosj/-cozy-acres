# itch.io 페이지 준비

출시 절차(페이지 설정, 자동 업로드, 버전 태그)는 [release.md](release.md)에 있다.

## 올릴 파일

GitHub Actions의 "Web build" 실행 결과(Artifacts)에서 받는다. 태그(v0.9.0 등)를 올리면 같은 파일이 GitHub 릴리스에도 붙는다.

| 산출물 | itch.io 설정 |
| --- | --- |
| `cozy-acres-web` | 압축(zip) 그대로 올리고 "This file will be played in the browser"를 켠다. 첫 파일이 `index.html`이다. 스레드를 쓰지 않는 빌드라 "SharedArrayBuffer support"는 켜지 않아도 된다. 화면 크기는 1280×720, "Fullscreen button"과 "Mobile friendly"(가로·세로 모두)를 켠다. |
| `cozy-acres-windows` | 압축해서 "Windows"로 표시한다. `CozyAcres.exe` 하나에 데이터가 들어 있다. |

두 산출물 모두 `THIRD-PARTY-NOTICES.txt`(글꼴·엔진 라이선스)를 담고 있다. 게임 첫 화면의 "만든 것과 라이선스"에도 같은 내용이 있다.

## 화면과 표지

`tools/itch_shots.sh`로 1920×1080 화면을 한국어·영어로 다시 찍는다(`docs/itch/*.png`, 저장소에는 넣지 않는다).
첫 화면, 해 질 녘 농장, 축제, 밤 별빛 축제, 대화, 일지, 출하 상자, 정산, 겨울(온실·눈사람) 순으로 9장씩 찍는다.
첫 화면, 해 질 녘 농장, 축제, 밤 별빛 축제, 대화, 일지, 가방, 정산 순으로 8장씩 찍는다.

표지(Cover image)는 `python3 tools/itch_cover.py`로 만든다(`docs/itch/cover.png`, 1260×1000 = itch.io 권장 630×500의 2배).
첫 화면 배경 렌더에 게임과 같은 종이 카드로 제목을 얹는다.

## 소개 글 (초안)

### 한국어

**Cozy Acres**에서 들꽃 마을 옆 작은 농장의 한 해를 보내요.

- 괭이로 밭을 갈고, 씨를 뿌리고, 물을 주고, 거둬서 출하 상자에 넣으면 밤사이 팔려요.
- 봄·여름·가을·겨울: 작물 12가지와 계절마다 바뀌는 풍경, 겨울에는 눈이 내려요.
- 풀밭에서 반짝이는 들것을 주워요: 달래, 산딸기, 알밤, 표고버섯, 겨울딸기…
- 마을 주민 네 명과 이야기하고 선물하며 친해지면, 저마다의 이야기와 선물을 들려줘요.
- 계절마다 하루, 광장에서 축제가 열려요: 꽃 축제, 수박 잔치, 수확 품평회, 밤하늘 별빛 축제.
- 게시판 부탁을 들어주고, 목수 바우에게 도구를 손보고 스프링클러를 만들어 달라고 해요.
- 바우에게 맡겨 무너진 온실을 다시 세우면 겨울에도 농사를 지어요.
- 겨울에는 집 앞에 눈사람을 만들고, 마을 김장을 거들고, 동지에는 이웃에게 팥죽을 날라요.
- 농장 일지에 목표와 도감, 이번 계절 일정이 적혀 있어요.
- 처음에는 할 일 카드와 땅 위 화살표가 갈 곳까지 길을 알려 줘요.
- 해 질 녘 금빛 노을과 창문마다 켜지는 불빛, 여름밤 반딧불. 계절과 시간마다 바뀌는 배경음.
- 하루 길이를 메뉴에서 골라요(14분·10분·7분).
- 한국어 / English, 키보드·마우스, 게임패드, 터치 모두 지원

조작: WASD 걷기, 왼쪽 클릭(C) 도구, 오른쪽 클릭(E) 말 걸기·수확, I 가방, J 일지, N 주민, Esc 메뉴

저장: 잠들 때마다 저장돼요. 브라우저판은 이 브라우저에 남으니, 사이트 데이터를 지우기 전에는 메뉴의 "저장 파일 백업"으로 내려받아 두세요.
윈도우판: 서명하지 않은 프로그램이라 처음 실행할 때 "Windows의 PC 보호" 창이 뜨면 "추가 정보 → 실행"을 눌러 주세요.

### English

Spend a year on a small farm next to Wildflower Village in **Cozy Acres**.

- Till, sow, water and harvest, then drop your crops in the shipping bin to sell them overnight.
- Spring, summer, fall and winter: 12 crops, changing scenery and snowy winters.
- Pick up sparkling wild finds in the grass: wild chives, raspberries, chestnuts, shiitake, winter strawberries…
- Chat with four villagers and give them gifts. Grow close and they'll share their stories, and a few perks.
- A festival in the plaza every season: the Flower Festival, the Watermelon Feast, the Harvest Fair and the Starlight Festival at night.
- Help with requests on the notice board, and have Bau the carpenter upgrade your tools and build sprinklers.
- Have Bau rebuild the old greenhouse and keep farming through the winter.
- In winter, build a snowman by the house, help with the village kimchi-making day and deliver red bean porridge on the solstice.
- Your farm journal tracks goals, collections and what's coming up this season.
- A to-do card and arrows on the ground show you where to go while you learn the ropes.
- Golden sunsets, glowing windows at night and fireflies on summer evenings, with music that changes with the season and the hour.
- Choose how long a day lasts in the menu (14, 10 or 7 minutes).
- Korean and English, keyboard and mouse, gamepad or touch.

Controls: WASD to walk, left-click (C) to use a tool, right-click (E) to talk or harvest, I for your bag, J for the journal, N for villagers, Esc for the menu.

Saving: the game saves every time you go to bed. The browser version keeps your save in this browser, so use "Back up save" in the menu before clearing site data.
Windows version: the program isn't code-signed, so if "Windows protected your PC" appears on first launch, click "More info → Run anyway".

### 태그 후보

farming, cozy, relaxing, 3D, life-simulation, cute, singleplayer, Korean, festivals, foraging, seasons
