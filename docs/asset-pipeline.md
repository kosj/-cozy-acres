# 3D 에셋 공정: VARCO → Blender → Godot

VARCO는 형태와 색을 빨리 잡는 데 쓰고, 게임에 들어가는 메시는 Blender에서 다시 만든다.
자동 공정(아래 1~4단계)이 B·C등급 에셋을 거의 완성하고, A등급은 그 결과를 출발점으로 손질한다.

## 등급

| 등급 | 대상 | 자동 공정 뒤 손작업 |
| --- | --- | --- |
| A | 플레이어, NPC, 농가 | 리토폴로지·UV·텍스처 리페인트·가중치. 1~3일 |
| B | 나무, 울타리, 가구, 작물, 도구 | 실루엣 정리, 충돌 메시. 1~3시간 |
| C | 돌, 풀, 잡화 | 눈 검수만. 20~40분 |

## 1. 컨셉 이미지 (VARCO GenerateImage)

- 프롬프트는 `art-bible.md`의 템플릿을 쓴다. 한 번에 2장(count 2)을 만들어 고른다.
- 고른 원본은 `art_source/varco/<이름>_concept.png`에 둔다.

## 2. 3D 생성 (VARCO Generate3D → Remesh)

| 설정 | 소품·작물 | 캐릭터 |
| --- | --- | --- |
| polygonCount | 100,000 | 200,000 |
| topology | tri | tri |
| usePbrTexture | 1 | 1 |
| textureSize | 2048 | 2048 |
| tPose | 0 | 1 |

- 결과를 `pivotToBottom` glb로 받아 `art_source/varco/<이름>_raw.glb`에 둔다.
- B·A등급은 Remesh 노드(무료)로 쿼드 로우폴리를 만든다: 소품 1,000, 캐릭터 5,000. `<이름>_remesh.glb`.
- 캐릭터는 Remesh 결과에 Rig(humanoid) → Animate(`walk_looping`, `standing_idle_1_looping`, inPlace 1)를 붙여 `<이름>_rig_walk.glb`, `<이름>_rig_idle.glb`로 받는다.

M0 시범 3종에 쓴 VARCO 포인트: 컨셉 이미지 6장 300, 3D 생성 3개 600, 리메시·리깅·애니메이션 0. 합계 900.
M2 15종: 컨셉 이미지 16장 800, 3D 생성 15개 3,000. 합계 3,800. 누적 4,700.
M3 15종(주민 4, 건물 3, 마을 소품 5, 작물 3): 컨셉 이미지 19장 950, 3D 생성 15개 3,000, 리메시·리깅·동작 0. 합계 3,950. 누적 8,650.

## 3. 변환 (Blender, 자동)

```bash
# C등급: 데시메이트
blender -b --factory-startup --python tools/blender/varco_to_game.py -- \
  --high art_source/varco/crop_turnip_raw.glb --name crop_turnip \
  --fit height --size 0.38 --tris 1200 --tex 1024 \
  --out assets/models/crops/crop_turnip.glb \
  --blend art_source/blend/crop_turnip.blend \
  --preview docs/previews/crop_turnip.png --report docs/asset-reports/crop_turnip.json

# B등급: VARCO 리메시를 로우폴리로 사용
blender -b --factory-startup --python tools/blender/varco_to_game.py -- \
  --high art_source/varco/prop_fence_wood_raw.glb --low art_source/varco/prop_fence_wood_remesh.glb \
  --name prop_fence_wood_a --fit width --size 1.0 --tris 1400 --tex 1024 --smooth-angle 35 \
  --out assets/models/props/prop_fence_wood_a.glb --blend art_source/blend/prop_fence_wood_a.blend

# 캐릭터: 정적 메시를 만든 뒤 VARCO 뼈대와 동작을 옮겨 붙인다
blender -b --factory-startup --python tools/blender/varco_to_game.py -- \
  --high art_source/varco/char_player_raw.glb --low art_source/varco/char_player_remesh.glb \
  --name char_player --fit height --size 1.65 --tris 10000 --tex 1024 --smooth-angle 60 \
  --out art_source/varco/char_player_low.glb --blend art_source/blend/char_player.blend
blender -b --factory-startup --python tools/blender/rig_from_varco.py -- \
  --mesh art_source/varco/char_player_low.glb \
  --anim walk_loop=art_source/varco/char_player_rig_walk.glb \
  --anim idle_loop=art_source/varco/char_player_rig_idle.glb \
  --height 1.65 --out assets/models/characters/char_player.glb
```

`varco_to_game.py`가 하는 일: 크기·원점 맞춤, 중복 버텍스 병합, 떠 있는 조각 제거, 데시메이트, 각도 스무딩,
새 UV, 하이폴리 → 로우폴리 색·노멀 베이크, glb·.blend·미리보기·리포트 저장.

잎·천막처럼 얇은 물체는 베이크가 빗나가 검은 얼룩이 생긴다. 이때는 `--keep-uv`를 붙여 VARCO의 UV와 텍스처를 그대로 줄여 쓴다.
미리보기(`docs/previews`)에서 검은 얼룩이 보이면 이 옵션으로 다시 돌린다.

### 손에 쥐는 도구

```bash
blender -b --factory-startup --python tools/blender/orient_tool.py -- assets/models/tools/tool_hoe.glb --grip 0.15
blender -b --factory-startup --python tools/blender/orient_tool.py -- assets/models/tools/tool_watering_can.glb --hang
```

가장 긴 축(자루)을 찾아 +Y로 세우고, 날이 위로 오게 하고, 원점을 손이 쥐는 곳에 둔다. 게임에서는 오른손 뼈에 달린다.

### 캐릭터 동작 더하기

```bash
blender -b --factory-startup --python tools/blender/add_actions.py -- \
  --model assets/models/characters/char_player.glb \
  --varco pickup=art_source/varco/char_player_rig_pickup.glb:34:134 \
  --procedural swing water --out assets/models/characters/char_player.glb
```

- VARCO Animate 결과(`pick_up` 등)에서 필요한 구간만 잘라 붙인다. 같은 VARCO Rig 뼈대여야 한다.
- `swing`(괭이·도끼·곡괭이)과 `water`(물뿌리개)는 VARCO 목록에 맞는 동작이 없어 스크립트로 키프레임을 만든다.
  뼈마다 "어느 방향을 가리켜라"를 정하면 회전값을 계산해 넣는다. 자세를 고치려면 `make_swing`, `make_water`의 방향 값을 바꾼다.
- 동작 파일은 24fps다. 게임의 재생 속도와 효과 타이밍은 `player.gd`의 `ACTIONS`에서 맞춘다.

### 아이콘

```bash
blender -b --factory-startup --python tools/blender/render_icons.py -- --size 128 --out assets/ui/icons \
  turnip=assets/models/crops/crop_turnip.glb hoe=assets/models/tools/tool_hoe.glb
```

### 씨앗 아이콘

```bash
python3 tools/icons/seed_pouch.py assets/ui/icons strawberry cauliflower garlic
```

작물 아이콘(`render_icons.py` 결과)을 씨앗 주머니 그림에 얹어 `<작물>_seeds.png`를 만든다.

### 텍스처 압축

모델에서 풀린 텍스처는 VRAM 압축(`compress/mode=2`)으로 가져와야 한다. 압축하지 않으면 텍스처 메모리가 약 3배가 된다.
새 모델을 넣은 뒤 아래를 돌린다(노멀맵은 노멀맵 압축도 켠다).
웹 빌드는 데스크톱(S3TC)·모바일(ETC2) 두 형식을 다 담으므로 가져올 때 해상도 상한도 건다:
건물·캐릭터·나무는 색 1024·노멀 512, 작물·소품·도구·잔해는 색 512·노멀 256.
M3에서 에셋이 33종으로 늘었는데 웹 패키지는 106MB → 38.7MB로 줄었다(M2 50MB). 화면 차이는 캡처 비교로 보이지 않았다.

```bash
python3 tools/fix_texture_imports.py && godot --headless --path . --import
```

## 4. 검수 (자동)

```bash
blender -b --factory-startup --python tools/blender/validate_asset.py -- "assets/models/**/*.glb"
```

이름, 삼각형·텍스처 예산, UV, 원점, 높이(스케일), 떠 있는 버텍스를 검사하고 실패하면 종료 코드 1을 낸다.

## 5. 폴리싱 (Blender, 손작업)

`art_source/blend/<이름>.blend`를 연다. 하이폴리(`<이름>_high`)는 숨겨져 있어 다시 베이크할 수 있다.

- 실루엣이 무너진 곳만 고친다. 딱딱한 물체는 VARCO 메시를 참고만 하고 박스 모델링이 빠르다.
- 텍스처의 구운 그림자·하이라이트를 지우고 팔레트 색으로 맞춘다.
- 충돌이 필요한 물체는 단순한 박스 메시를 `<이름>-col`로 추가하면 Godot이 충돌체로 가져온다.
- 고친 뒤 glb로 다시 내보내고 4단계 검수를 다시 돌린다.

## 6. Godot

- `assets/models/<종류>/`에 glb를 두면 자동으로 가져온다. 텍스처는 같은 폴더에 PNG로 풀린다.
- 눈 검수: `tests/screenshot.tscn`으로 시간대별 화면을 찍어 다른 에셋과 나란히 본다.

```bash
xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 \
  res://tests/screenshot.tscn -- --out=/tmp/shot.png --time=10:00
```
