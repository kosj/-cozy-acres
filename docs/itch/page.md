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

itch.io 페이지는 영어로 둔다. 입력값 전체는 출시 때 만든 `00_itch-page-fields.txt`(영어)와 같다.

- 화면: `GODOT=... tools/itch_shots.sh` → `docs/itch/en/01_field.png` … `10_journal.png`(1920×1080, 영어 화면, 저장소에는 넣지 않는다).
  번호 순서대로 올린다. 앞의 세 장(넓은 밭, 집 앞, 별빛 축제)이 페이지에서 먼저 보인다.
- 표지: `python3 tools/itch_cover.py` → `docs/itch/cover.png`(1260×1000). 배경 `cover_bg.jpg` 는 `tools/itch_shots.sh` 가 다시 찍는다.
- 움직이는 표지: `GODOT=... python3 tools/itch_cover_gif.py` → `docs/itch/cover.gif`(630×500, 약 1.8MB, 7.6초 반복).
  첫 장은 제목 카드(목록에서는 이 장이 보이고 마우스를 올리면 움직인다), 이어서 농장 노을·마당·혼례·별빛 축제 1.4초씩.
  itch 표지 파일은 3MB까지. GIF가 멈춘 그림으로 보이면 `python3 tools/itch_cover.py`의 정지 표지를 쓴다.

## 소개 글 (초안)

### 한국어

**Cozy Acres**에서 들꽃 마을 옆 작은 농장의 한 해를 보내요.

- 괭이로 밭을 갈고, 씨를 뿌리고, 물을 주고, 거둬서 출하 상자에 넣으면 밤사이 팔려요.
- 봄·여름·가을·겨울: 작물 12가지와 계절마다 바뀌는 풍경, 겨울에는 눈이 내려요.
- 풀밭에서 반짝이는 들것을 주워요: 달래, 산딸기, 알밤, 표고버섯, 겨울딸기…
- 마을 주민 여섯 명과 이야기하고 선물하며 친해지면, 저마다의 이야기와 선물을 들려줘요. 생일에는 선물이 세 배로 반가워요.
- 아주 가까워진 사람에게 꽃다발을 건네 사귀고, 나무 기러기로 청혼해 마을 광장에서 혼례를 올려요. 배우자는 농장에서 함께 살며 아침마다 조금씩 도와줘요.
- 우체부 도담이 아침마다 우체통에 편지를 넣어 줘요: 축제 초대, 생일 소식, 이웃들의 요리법.
- 집 옆 가마솥에서 감자전·매운탕·호박죽 같은 요리 열 가지를 만들어 먹고 선물해요. 국숫집 윤슬에게 잔치국수도 한 그릇.
- 길에서 온 하얀 진돗개 강아지에게 이름을 지어 주고 날마다 쓰다듬어요.
- 장독대·청사초롱·솟대·평상으로 마당을 꾸미고, 이장 솔과 함께 마을에 꽃밭·솟대·정자를 세워요.
- 여름엔 윤슬네 낚시 대회, 겨울엔 꽁꽁 언 연못에서 얼음낚시.
- 계절마다 하루, 광장에서 축제가 열려요: 북소리에 맞춰 춤추는 꽃 축제, 수박씨 멀리 뱉기 수박 잔치, 작물을 뽐내는 수확 품평회, 밤하늘에 소원 등을 띄우는 별빛 축제.
- 새해 아침에는 지난 한 해를 한 장으로 돌아봐요.
- 두 번째 해부터는 계절마다 마을의 큰 주문이 들어오고, 다 채우면 그 계절에만 받는 꾸미기 물건을 받아요. 축제도 해마다 조금씩 달라져요.
- 게시판 부탁을 들어주고, 목수 바우에게 도구를 손보고 스프링클러를 만들어 달라고 해요.
- 바우에게 맡겨 무너진 온실을 다시 세우면 겨울에도 농사를 지어요.
- 겨울에는 집 앞에 눈사람을 만들고, 마을 김장을 거들고, 동지에는 이웃에게 팥죽을 날라요.
- 농장 일지에 목표와 도감, 이번 계절 일정이 적혀 있어요.
- 처음에는 할 일 카드와 땅 위 화살표가 갈 곳까지 길을 알려 줘요.
- 해 질 녘 금빛 노을과 창문마다 켜지는 불빛, 여름밤 반딧불. 계절과 시간마다 바뀌는 배경음.
- 하루 길이를 메뉴에서 골라요(14분·10분·7분).
- 한국어 / English, 키보드·마우스, 게임패드, 터치 모두 지원. 휴대폰에서는 글자와 단추가 커져요(설정에서 바꿀 수 있어요).

조작: WASD 걷기, 왼쪽 클릭(C) 도구, 오른쪽 클릭(E) 말 걸기·수확, I 가방, J 일지, N 주민, Esc 메뉴
휴대폰: 화면 왼쪽을 누르고 끌어 걷기, 오른쪽 단추로 도구와 행동

저장: 잠들 때마다 저장돼요. 브라우저판은 이 브라우저에 남으니, 사이트 데이터를 지우기 전에는 메뉴의 "저장 파일 백업"으로 내려받아 두세요.
윈도우판: 서명하지 않은 프로그램이라 처음 실행할 때 "Windows의 PC 보호" 창이 뜨면 "추가 정보 → 실행"을 눌러 주세요.

### English

Your grandpa has left you his farm on the hill. It's been empty for years and the fields have gone to grass. Spend a cozy year bringing it back to life next to Wildflower Village in Cozy Acres.

FARM
- Till, sow, water and harvest, then drop your crops in the shipping bin to sell them overnight.
- Spring, summer, fall and winter: 12 crops, changing scenery and snowy winters.
- Pick up sparkling wild finds in the grass: wild chives, raspberries, chestnuts, shiitake, winter strawberries...
- Cook ten dishes at the iron pot by your house, from potato pancakes to pumpkin porridge.
- Fish in the farm pond, enter the summer fishing contest, and go ice fishing when it freezes over in winter.
- Have Bau the carpenter upgrade your tools, build sprinklers and rebuild the old greenhouse to farm all winter.
- Name the little white Jindo puppy that wanders in from the road, and give it a pat every day.
- Decorate your yard with crock stands, silk lanterns, sotdae poles and a wooden platform.

VILLAGE
- Get to know six villagers. Chat and give gifts to grow close, and they'll share their stories, recipes and a few perks. Birthday gifts count triple.
- Give a bouquet to someone very dear, propose with a pair of wooden geese and marry in the village square. Your spouse moves to the farm and helps out most mornings.
- Dodam the mail carrier fills your mailbox every morning: festival invitations, birthday reminders and your neighbors' recipes.
- Grab a bowl of noodles at Yunseul's shop, and help with requests on the notice board.
- Help Sol, the village chief, build flower beds, a village gate and a pavilion.
- A festival to play in the square every season: dance to the drum at the Flower Festival, spit seeds at the Watermelon Feast, show off your crop at the Harvest Fair, and float wish lanterns at the Starlight Festival at night.
- Look back on your year on a single page every New Year's morning.
- From your second year, the village posts one big order each season. Fill it to earn a decoration you can only get that season. The festivals change a little every year, too.
- In winter, build a snowman, help with kimchi-making day and deliver red bean porridge on the solstice.

COZY BY DESIGN
- A note at the top left and arrows on the ground show you what to try next, from your first turnip to your first festival. You can switch them off.
- Your farm journal tracks goals, collections and what's coming up this season.
- Golden sunsets, glowing windows at night and fireflies on summer evenings, with music that changes with the season and the hour.
- Choose how long a day lasts in the menu (14, 10 or 7 minutes).
- English and Korean. Keyboard and mouse, gamepad or touch. Text and buttons grow on phones, and you can change the size in the settings.

CONTROLS
WASD to walk, left-click (C) to use a tool, right-click (E) to talk or harvest, I for your bag, J for the journal, N for villagers, Esc for the menu.
On a phone: drag on the left side of the screen to walk, and use the buttons on the right for tools and actions.

SAVING
The game saves every time you go to bed. The browser version keeps your save in this browser, so use "Back up save" in the menu before clearing site data.

WINDOWS
The program isn't code-signed. If "Windows protected your PC" appears on first launch, click "More info" and then "Run anyway".

### 태그 후보

farming, cozy, life-simulation, relaxing, 3d, cute, romance, cooking, fishing, seasons (10개). 바꿔 넣을 것: pets, foraging, singleplayer, korean
