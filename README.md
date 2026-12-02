# Cozy Acres

농사, 채집, 마을 주민과의 관계를 다루는 3D 코지 농장 게임. Godot 4.7로 만들고 웹(데스크톱·모바일 브라우저)에 먼저 내고, 같은 프로젝트로 윈도우 버전을 낸다.

- 플레이: main에 푸시하면 GitHub Pages로 자동 배포된다.
- 현재 단계: **M2 버티컬 슬라이스** — 농장 한 구역을 목표 아트로: VARCO 에셋 18종, 도구 동작, 바람·풀·물 셰이더, 아이템 아이콘.
  남은 것은 플레이어·농가의 손 폴리싱(A등급), 효과음, 실제 휴대폰 확인이다.

## 실행

1. [Godot 4.7](https://godotengine.org/download) (표준판, .NET 아님)을 설치한다.
2. 이 폴더의 `project.godot`을 연다. 처음 열 때 에셋을 가져오느라 1~2분 걸린다.
3. F5로 실행한다.

| 동작 | 키보드·마우스 | 게임패드 | 터치 |
| --- | --- | --- | --- |
| 이동 | WASD / 방향키 | 왼쪽 스틱 | 화면 왼쪽 절반을 누르고 끌기 |
| 도구·씨앗 사용 | 왼쪽 클릭 / C | X | 사용 버튼 |
| 수확·출하·상점·잠자기 | 오른쪽 클릭 / E / Space | A | 행동 버튼 (할 수 있는 일이 글자로 바뀜) |
| 핫바 고르기 | 1~8 / Tab / 핫바 클릭 | RB | 도구 버튼 / 핫바 탭 |
| 확대·축소 | 마우스 휠 | | |

도구는 바라보는 칸에 쓴다. 마우스를 쓰면 몸 바로 옆 칸 중 마우스가 가리키는 칸에 쓴다.

## 하루 흐름 (M1)

1. 집 앞에서 아침 6시에 일어난다. 괭이·물뿌리개·도끼·곡괭이·순무 씨앗 15개를 갖고 시작한다.
2. 울타리 안(16×12칸)을 괭이로 갈고, 씨앗을 들고 심고, 물뿌리개로 물을 준다. 물은 연못에서 채운다.
3. 물을 받은 밤마다 하루씩 자란다. 순무 4일, 당근 5일, 감자 6일.
4. 다 자라면 행동 버튼으로 수확하고, 출하 상자에 넣으면 다음 날 아침 돈이 들어온다.
5. 집 문에서 잠자기를 누르면 하루 정산 화면이 뜨고 자동 저장된다. 26:00까지 깨어 있으면 쓰러져서 기력이 절반만 찬다.
6. 씨앗은 집 왼쪽의 씨앗 상점에서 산다. 돌(곡괭이), 나뭇가지(도끼), 잡초(손)를 치우면 재료가 나온다.

## 구조

```
src/core/      오토로드: EventBus, Platform(입력·기기), Quality(품질 프리셋), GameClock, SaveGame,
               AudioDirector, ItemDB(아이템·작물 목록), PlayerState(돈·기력·물)
src/data/      ItemData, CropData 리소스 정의
src/farming/   FarmGrid: 갈기·물주기·심기·성장·수확·잔해
src/inventory/ Inventory: 24칸 가방, 앞 8칸이 핫바
src/world/     농장 씬, 플레이어(도구·상호작용), 카메라, 출하 상자, 상호작용 물체
src/ui/        첫 화면, HUD, 터치 조작, 창(확인·상점·하루 정산)
scenes/        .tscn
data/          게임 데이터: items/*.tres, crops/*.tres, audio_manifest.csv
assets/        게임에 들어가는 최종 에셋만 (models, audio, fonts, ui)
art_source/    VARCO 원본, .blend (Git LFS, 게임 빌드에서 제외)
tools/         Blender·오디오 자동화 스크립트 (게임 빌드에서 제외)
tests/         헤드리스 스모크 테스트, 화면 캡처 도구
docs/          아트 바이블, 공정 문서, 미리보기
```

시스템끼리는 `EventBus` 시그널로 이야기한다. 하루가 끝나는 순서는 `farm.gd` 한곳에서 정한다:
출하 정산 → 작물 성장 → 기력 회복 → 정산 화면 → 저장 → 아침.

아이템과 작물은 `data/items`, `data/crops`의 `.tres` 파일로 정의한다. 새 작물은 코드 수정 없이 파일 두 개(씨앗 아이템, 작물)를 추가하면 상점과 밭에 나온다.

## 기술 원칙

- 렌더러는 **Compatibility(WebGL 2)** 하나. 웹에서는 Forward+/Mobile이 동작하지 않는다.
- 언어는 **GDScript**. Godot 4의 C# 프로젝트는 웹으로 내보낼 수 없다.
- 웹 내보내기는 **스레드 없는 빌드**(기본값). itch.io·GitHub Pages·iOS Safari에서 별도 헤더 없이 돈다.
- 저장은 `user://save_0.json`. 웹에서는 브라우저 저장소에 남는다.
- 품질 프리셋: 웹 모바일 LOW, 웹 데스크톱 MEDIUM, 윈도우 HIGH. 게임 시작 후 3초간 FPS를 재서 모자라면 한 단계 내린다.

## 테스트

```bash
godot --headless --path . res://tests/smoke_test.tscn   # 이동, 농사 한 바퀴(갈기~출하 정산), 잔해, 저장·불러오기, 시간, 품질
```

CI(`.github/workflows/web.yml`)가 푸시마다 스모크 테스트 → 웹 내보내기 → Pages 배포를 한다.
윈도우 빌드는 `Windows build` 워크플로를 수동 실행하거나 `v*` 태그를 푸시하면 아티팩트로 나온다.

## 공정 문서

- [아트 바이블](docs/art-bible.md): 방향, 팔레트, 비율, 예산, 이름 규칙, VARCO 프롬프트, 시범 에셋 결과
- [3D 에셋 공정](docs/asset-pipeline.md): VARCO → Blender 자동 변환 → 검수 → 폴리싱 → Godot
- [사운드 공정](docs/audio-pipeline.md): ElevenLabs 목록, 생성 순서, 음량 맞추기

## 라이선스

- 글꼴: Pretendard (SIL Open Font License 1.1, `assets/fonts/Pretendard-LICENSE.txt`)
