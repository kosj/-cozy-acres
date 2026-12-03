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
- `run_loop`(뛰기)는 VARCO `run`이다. VARCO의 `run`·`jog_looping`은 몸 전체가 옆(90도)을 보고 뛰므로,
  `add_actions.py`가 엉덩이 방향을 재서 90도 단위로 되돌린다(`straighten_heading`, 로그에 `HEADING`).
  ```
  blender -b --factory-startup --python tools/blender/add_actions.py -- \
    --model assets/models/characters/char_player.glb \
    --varco run_loop=art_source/varco/char_player_rig_run.glb --out assets/models/characters/char_player.glb
  ```
- 도구 쓰기(괭이·도끼·곡괭이 휘두르기, 물 주기)는 모델 동작이 아니라 게임 안 `ToolRig`(`src/world/tool_rig.gd`)가 만든다.
  도구가 지나갈 길(손 자리·자루 각도·무릎·허리)을 키로 정하면, 두 손은 IK(`TwoBoneIK3D`)로 자루를 잡고
  다리는 IK로 발을 땅에 붙인 채 무릎을 굽힌다. 내려치는 순간의 자세는 날이 앞 칸 땅에 닿도록 계산한다.
  도구 모델마다 자루를 축으로 돌리는 각도(`mount`)로 날·끝이 내려치는 방향을 보게 맞춘다.
  휘두르기는 몸 앞으로 들었다가 오른쪽 어깨 위로 감는다(`roll`로 자루 끝을 오른쪽으로 눕힌다). 머리가 크고 팔이 짧은
  비율이라 머리 위로 들면 자루가 얼굴 앞을 지나가므로, 손은 오른쪽 귀 옆까지만 올리고 도구 머리를 어깨 뒤 위로 넘긴다.
  위에서 내려다보는 카메라에서는 세로가 짧아 보이므로 꼭대기 자루 각도는 뒤로 30°쯤으로 세운다.
  예전 스크립트 동작(`swing`, `water`)은 모델에 남아 있지만 쓰지 않는다.
- 걷기·뛰기 재생 속도는 "1배속에서 땅에 닿은 발이 뒤로 미는 속도"(`walk_anim_speed`, `run_anim_speed`, 주민은 `NpcData.walk_anim_speed`)로 맞춘다.
  모델을 바꾸면 `tests/anim_test.gd`가 재서 15% 넘게 어긋나면 실패한다.
- 동작 검수: `tests/anim_sheet.tscn`(프레임별 옆모습·게임 카메라 그림), `tests/anim_test.tscn`(손이 자루에, 날이 땅에, 발이 제자리에, 날·자루가 머리를 뚫거나 얼굴 앞을 지나지 않는지).
  게임 카메라에서 방향별로 보려면 `tests/screenshot.tscn -- --pose=swing:0.31:pickaxe:east`.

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

### 아틀라스 바탕 채우기와 얼룩 고치기

다시 구운 텍스처는 작은 섬 수백 개가 검은 바탕 위에 있다. 게임 카메라 거리에서는 1/8~1/16 밉맵을 읽어서
섬이 2~3px 로 줄고 검정이 섞여 캐릭터·건물이 거무스름하고 얼룩져 보인다.
`tools/textures/fill_atlas.py`가 삼각형이 덮지 않는 곳을 가장 가까운 섬 색으로 채운다(알베도·노멀 둘 다).
glb 안 이미지만 바꿔 끼우므로(`tools/textures/glb_io.py`) 뼈대·동작은 그대로이고, Godot 이 풀어 둔 PNG 도 같이 바꾼다.
몇 번 돌려도 결과가 같다. 새 모델을 넣은 뒤에도 돌린다.

특정 자리의 얼룩(플레이어 코끝의 갈색)은 `tools/textures/repaint.py`의 RULES 에 모델 공간 상자로 적고 고친다.
바른 색을 가진 곳(ref)의 중앙값으로 고칠 곳(box)의 튀는 텍셀을 바꾼다.

```bash
python3 tools/textures/repaint.py && python3 tools/textures/fill_atlas.py --all
```

모델을 눈으로 볼 때는 `tests/model_preview.tscn`(Godot, 몇 초)을 쓴다. 예:
`-- --model=res://assets/models/characters/char_player.glb --views=f,q,t --zoom=4 --focus=0,1.45,0.05 --anim=idle`.

### 월드 꾸미기 (꽃·덤불·숲 가장자리)

`src/world/decor.gd`(Decor)가 장소마다 들꽃 무리, 덤불, 맵 둘레 숲, 작은 돌을 흩뿌린다. 무엇을 어디에 둘지는 `farm.gd`·`town.gd`의 `_dress()`에 적는다.

- 종류마다 20m 칸으로 나눈 MultiMesh 하나씩이라 화면 밖 칸은 통째로 건너뛴다. 꽃 네 종류는 메시 하나를 같이 쓰고 인스턴스 custom data로 아틀라스 칸만 바꾼다.
- 꽃: 사각형 한 장을 셰이더가 카메라 쪽으로 돌리고 윗부분을 살짝 젖힌다(`decor_flower.gdshader`). 그림자 없음.
- 덤불: 덩어리 6개를 합친 메시에 잎 무늬를 세 방향에서 입힌다(`decor_bush.gdshader`). 걸어 다니는 범위 안 덤불에는 원기둥 충돌이 붙는다. 마을 사람이 다니는 길·일과 자리에는 두지 않는다.
- 숲: `tools/blender/make_far_tree.py`로 tree_oak를 1,260 삼각형(원본 2,800, 45%)으로 줄인 `tree_oak_far.obj`를 쓰고, 재질은 원래 나무 것을 그대로 쓴다. 그림자를 끄고 땅 셰이더가 범위 밖을 숲 바닥 색으로 칠한다. 카메라가 남쪽 위에서 보므로 남쪽 줄은 4m 더 떨어뜨린다.
- 텍스처(`assets/textures/decor/`)는 `tools/decor/make_decor_textures.py`가 코드로 그린다.
- 품질이 낮으면 꽃·돌·숲 나무를 일부만 그린다(`visible_instance_count`).
- `tests/decor_test.tscn`: 밭·길·광장·문 앞·일과 자리를 막지 않는지, 숲이 범위 밖인지, MultiMesh 40개·삼각형 26만 개 예산을 넘지 않는지 본다.

## 4. 검수 (자동)

```bash
blender -b --factory-startup --python tools/blender/validate_asset.py -- "assets/models/**/*.glb"
```

이름, 삼각형·텍스처 예산, UV, 원점, 높이(스케일), 떠 있는 버텍스를 검사하고 실패하면 종료 코드 1을 낸다.

## 5. 폴리싱 (Blender, 손작업)

스크립트로 고친 것: 표지판의 접힌 왼쪽 화살표(`tools/blender/fix_signpost.py`: 접힌 면을 지우고 아래 화살표를 뒤집어 올림).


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


## 건물 창문 불빛과 지붕 눈

- 건물 glb 재질은 게임에서 `assets/shaders/building.gdshader`로 바꾼다(`src/fx/building_look.gd`). 알베도·노멀은 그대로 쓰고,
  밤에는 `<건물>_windows.png`(발광 그림)를 `night_glow`(DayLighting) 만큼 켜고, 겨울에는 위를 보는 면에 `season_snow` 만큼 눈을 얹는다.
- 창문 그림은 `tools/textures/window_mask.py`가 만든다. VARCO 건물은 창문이 벽 텍스처에 그려져 있어서, 창문마다 모델 공간 상자(벽 쪽, 가로·높이 범위)를
  적어 두고 그 벽 면의 텍셀 중 유리 색만 칠한다(가게 진열창은 안이 보이게 전부). 상자는 벽 정사영(0.5m 격자)을 찍어 보고 정했다.
  건물 모델을 바꾸면 상자를 다시 맞추고 스크립트를 다시 돌린다.

## 첫 화면 배경과 대화 얼굴

- 첫 화면 배경(`assets/ui/title_bg.jpg`)은 게임 장면을 찍은 것이다:
  `tests/screenshot.gd -- --demo --nohud --clean --time=18:40 --quality=high --cam=6,3.4,9:-4,1.6,-7:46` (1920×1080, JPG 84).
  가져오기는 손실 압축(WebP 0.82)이라 웹 첫 다운로드에 약 160KB만 더한다.
- 대화 얼굴(`assets/ui/portraits/<npc>.png`, 384px)은 주민 원화를 VARCO 이미지 편집으로 어깨 위 초상으로 다시 그린 것이다(원본 1024px은 `art_source/varco/portrait_*_raw.png`).
  같은 그림체를 지키도록 원화를 원본으로 넣고, 배경은 크라프트지 색(#E6D0A8) 하나로 했다.

## 보관 상자와 스프링클러 (2차 검수)

```bash
blender -b --factory-startup --python tools/blender/varco_to_game.py -- --high art_source/varco/prop_storage_chest_raw.glb \
  --name prop_storage_chest --fit width --size 0.95 --tris 1400 --tex 1024 --out assets/models/props/prop_storage_chest.glb
blender -b --factory-startup --python tools/blender/varco_to_game.py -- --high art_source/varco/prop_sprinkler_raw.glb \
  --name prop_sprinkler --fit height --size 0.6 --tris 1400 --tex 1024 --out assets/models/props/prop_sprinkler.glb
python3 tools/textures/fill_atlas.py assets/models/props/prop_storage_chest.glb assets/models/props/prop_sprinkler.glb
blender -b --factory-startup --python tools/blender/render_icons.py -- --size 128 --out assets/ui/icons sprinkler=assets/models/props/prop_sprinkler.glb
```

원화 프롬프트는 다른 소품과 같은 꼬리말(손그림 질감, 3/4 뷰, 밝은 회색 배경)을 썼다. 원화는 `art_source/varco/prop_*_concept.png`.
축제 장식(깃발 줄, 전구 줄, 꽃잎)은 코드로 만든다(`src/world/festival_decor.gd`). 소품은 작물 모델을 그대로 쓴다.

## 채집물 그림

채집물은 3D 모델 없이 그림 한 장으로 만든다(아이콘이자 땅에 세우는 그림). VARCO 이미지 생성으로 다른 소품과 같은 꼬리말의 원화를 만들고,
배경을 오려 192px 정사각형으로 맞춘다.

```bash
python3 tools/icons/cutout.py art_source/varco/forage_wild_chive_concept.png assets/ui/icons/wild_chive.png --size 192
```

게임에서는 `ForageSpot`이 그림을 카메라를 보는 판 하나로 세우고(밉맵 없이 선형 필터), 둥근 그림자와 반짝이를 붙인다.
놓이는 자리는 `tests/forage_spots.tscn -- --location=farm|town`이 걸을 수 있고 지붕·나무 갓에 가리지 않는 빈 풀밭에서 서로 멀리 떨어지게 뽑는다.
