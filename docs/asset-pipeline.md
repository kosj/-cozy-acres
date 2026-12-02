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
