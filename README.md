# Cozy Acres

농사, 채집, 마을 주민과의 관계를 다루는 3D 코지 농장 게임. Godot 4.7로 만들고 웹(데스크톱·모바일 브라우저)에 먼저 내고, 같은 프로젝트로 윈도우 버전을 낸다.

- 플레이: main에 푸시하면 GitHub Pages로 자동 배포된다.
- 현재 단계: **M3 봄 한 철** — 봄 28일을 처음부터 끝까지 할 수 있다: 농장 남쪽 길로 가는 마을, 주민 4명(일과·대화·선물·호감도),
  마을 잡화점, 봄 작물 6종, 비 오는 날 자동 물주기, 계절이 바뀌면 시드는 작물. 난이도 곡선은 장르 기준(스타듀 밸리 1년차 봄)에 맞추고 자동으로 검사한다([밸런스](docs/balance.md)).
  남은 것은 A등급 손 폴리싱(플레이어·농가·주민), 효과음·음악, 실제 휴대폰 확인이다.

## 실행

1. [Godot 4.7](https://godotengine.org/download) (표준판, .NET 아님)을 설치한다.
2. 이 폴더의 `project.godot`을 연다. 처음 열 때 에셋을 가져오느라 1~2분 걸린다.
3. F5로 실행한다.

| 동작 | 키보드·마우스 | 게임패드 | 터치 |
| --- | --- | --- | --- |
| 이동 | WASD / 방향키 | 왼쪽 스틱 | 화면 왼쪽 절반을 누르고 끌기 |
| 도구·씨앗 사용 | 왼쪽 클릭 / C | X | 사용 버튼 |
| 수확·출하·대화·선물·잠자기 | 오른쪽 클릭 / E / Space | A | 행동 버튼 (할 수 있는 일이 글자로 바뀜) |
| 주민 목록(호감도) | Esc / 왼쪽 위 주민 버튼 | | 주민 버튼 |
| 핫바 고르기 | 1~8 / Tab / 핫바 클릭 | RB | 도구 버튼 / 핫바 탭 |
| 확대·축소 | 마우스 휠 | | |

도구는 바라보는 칸에 쓴다. 마우스를 쓰면 몸 바로 옆 칸 중 마우스가 가리키는 칸에 쓴다.

## 하루 흐름 (M3)

1. 집 앞에서 아침 6시에 일어난다. 괭이·물뿌리개·도끼·곡괭이·순무 씨앗 15개, 500G를 갖고 시작한다. 기력 270.
2. 울타리 안(16×12칸)을 괭이로 갈고, 씨앗을 들고 심고, 물뿌리개로 물을 준다(한 번 채우면 40칸). 물은 연못에서 채운다.
3. 물을 받은 밤마다 하루씩 자란다. 비 오는 날은 밭이 저절로 젖는다(첫해 봄 3일은 늘 비).
4. 다 자라면 행동 버튼으로 수확하고, 출하 상자에 넣으면 다음 날 아침 돈이 들어온다.
5. 농장 남쪽 길로 나가면 마을이다. 잡화점(9:00~17:00)에서 미라에게 씨앗을 산다. 딸기 씨앗은 13일 하루만 들어온다.
6. 주민(미라·바우·하늘·솔)은 시간마다 정해진 곳으로 다니고 밤에는 집에 들어간다. 하루 한 번 대화하면 호감도 +20,
   선물은 하루 1번·주 2번(아주 좋아함 +80). 하트 1칸 = 250점, 최대 10칸. 말을 안 건 날은 조금씩 준다.
7. 집 문에서 잠자기를 누르면 하루 정산 화면(내일 날씨 포함)이 뜨고 자동 저장된다. 24시 넘어 자면 기력이 덜 차고,
   26시까지 깨어 있으면 쓰러져서 기력 절반, 가진 돈 10%(최대 1,000G)를 잃는다. 마을에서 쓰러져도 집 앞에서 깬다.
8. 28일이 지나 여름이 되면 봄 작물은 시든다. 시든 작물은 손이나 괭이로 치운다.

| 작물 | 씨앗 | 판매 | 자라는 날 |
| --- | --- | --- | --- |
| 순무 | 20 | 35 | 4 |
| 마늘 | 40 | 60 | 4 |
| 감자 | 50 | 80 (25% 확률로 하나 더) | 6 |
| 당근 | 70 | 110 | 6 |
| 콜리플라워 | 80 | 175 | 12 |
| 딸기 | 100 | 120 | 8, 이후 4일마다 다시 열림 |

## 구조

```
src/core/      오토로드: EventBus, Platform(입력·기기), Quality(품질 프리셋), Balance(밸런스 수치), GameClock, SaveGame,
               AudioDirector, ItemDB(아이템·작물 목록), PlayerState(돈·기력·물), World(장소 이동·하루 끝·날씨)
src/data/      ItemData, CropData, NpcData, BalanceData 리소스 정의
src/npc/       Relationships(호감도), Npc(일과·대화·선물), Dialogue(대사 CSV)
src/farming/   FarmGrid: 갈기·물주기·심기·성장·수확·잔해
src/inventory/ Inventory: 24칸 가방, 앞 8칸이 핫바
src/world/     장소(농장·마을), 플레이어(도구·상호작용), 카메라, 시간·날씨 조명, 출입구, 출하 상자
src/ui/        첫 화면, HUD, 터치 조작, 창(확인·상점·하루 정산·대화·주민 목록)
scenes/        .tscn
data/          게임 데이터: items, crops, npcs(*.tres), balance/default.tres, dialogue.csv(대사), audio_manifest.csv
assets/        게임에 들어가는 최종 에셋만 (models, audio, fonts, ui)
art_source/    VARCO 원본, .blend (Git LFS, 게임 빌드에서 제외)
tools/         Blender·오디오 자동화 스크립트 (게임 빌드에서 제외)
tests/         헤드리스 스모크 테스트, 밸런스 시뮬레이터·곡선 검사(balance/), 화면 캡처 도구
docs/          아트 바이블, 공정 문서, 미리보기
```

시스템끼리는 `EventBus` 시그널로 이야기한다. 하루가 끝나는 순서는 `World`(src/core/world.gd) 한곳에서 정한다:
(마을이면 농장으로 돌아옴) → 쓰러짐 벌금 → 출하 정산 → 날씨 → 작물 성장·시듦·비 → 기력 회복 → 정산 화면 → 저장 → 아침.
장소를 떠날 때 그 씬의 저장 대상(밭·출하 상자)은 `SaveGame.stash`로 맡겨 두고, 돌아오면 각자 `claim`으로 되찾는다.

아이템과 작물은 `data/items`, `data/crops`의 `.tres` 파일로 정의한다. 새 작물은 코드 수정 없이 파일 두 개(씨앗 아이템, 작물)를 추가하면 상점과 밭에 나온다.

## 기술 원칙

- 렌더러는 **Compatibility(WebGL 2)** 하나. 웹에서는 Forward+/Mobile이 동작하지 않는다.
- 언어는 **GDScript**. Godot 4의 C# 프로젝트는 웹으로 내보낼 수 없다.
- 웹 내보내기는 **스레드 없는 빌드**(기본값). itch.io·GitHub Pages·iOS Safari에서 별도 헤더 없이 돈다.
- 저장은 `user://save_0.json`. 웹에서는 브라우저 저장소에 남는다.
- 품질 프리셋: 웹 모바일 LOW, 웹 데스크톱 MEDIUM, 윈도우 HIGH. 게임 시작 후 3초간 FPS를 재서 모자라면 한 단계 내린다.

## 테스트

```bash
godot --headless --path . res://tests/smoke_test.tscn              # 농사 한 바퀴, 저장, 시간, 마을 오가기, 대화·선물, 비, 봄 28일→여름
godot --headless --path . res://tests/balance/balance_test.tscn    # 난이도 곡선을 기준 게임과 비교 (1초)
godot --headless --path . res://tests/balance/fidelity_test.tscn   # 시뮬레이터 = 실제 게임 규칙인지 (30초)
```

CI(`.github/workflows/web.yml`)가 푸시마다 세 테스트 → 웹 내보내기 → Pages 배포를 하고, 밸런스 결과 표(balance_report.csv)를 산출물로 올린다.
윈도우 빌드는 `Windows build` 워크플로를 수동 실행하거나 `v*` 태그를 푸시하면 아티팩트로 나온다.

## 공정 문서

- [아트 바이블](docs/art-bible.md): 방향, 팔레트, 비율, 예산, 이름 규칙, VARCO 프롬프트, 시범 에셋 결과
- [3D 에셋 공정](docs/asset-pipeline.md): VARCO → Blender 자동 변환 → 검수 → 폴리싱 → Godot
- [사운드 공정](docs/audio-pipeline.md): ElevenLabs 목록, 생성 순서, 음량 맞추기
- [밸런스](docs/balance.md): 기준 게임 수치와 출처, 난이도 곡선, 자동 검사 구조, 수치 바꾸는 법

## 라이선스

- 글꼴: Pretendard (SIL Open Font License 1.1, `assets/fonts/Pretendard-LICENSE.txt`)
