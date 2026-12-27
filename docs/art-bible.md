# Cozy Acres 아트 바이블

모든 3D 에셋과 VARCO 프롬프트는 이 문서를 기준으로 만든다. 값이 바뀌면 `tools/blender/budgets.py`도 같이 고친다.

## 방향

손으로 다듬은 스타일라이즈드 3D. 둥근 실루엣, 손그림 느낌의 알베도, 따뜻한 햇빛과 시원한 그림자.
사실적인 PBR 디테일(긁힘, 미세 노멀, 금속 반사)은 쓰지 않는다. 웹(WebGL 2)과 휴대폰에서 같은 그림이 나와야 하기 때문이다.

품질은 세 가지에서 나온다.

1. 실루엣: 멀리서 3/4 시점으로 봐도 무엇인지 읽혀야 한다. 얇고 잘게 쪼개진 형태는 피한다.
2. 색: 아래 팔레트 안에서 고른다. 한 화면에 채도 높은 색은 두세 개만.
3. 빛: 텍스처에 그림자·하이라이트를 굽지 않는다. 빛은 엔진이 만든다.

## 팔레트

| 이름 | 값 | 쓰임 |
| --- | --- | --- |
| 크림 | `#F4E6C8` | UI 바탕, 벽, 밝은 천 |
| 갈색 글씨 | `#5C4029` | UI 글씨, 테두리 |
| 흙 | `#94664A` | 경작지, 길 |
| 풀 | `#80AD4C` | 땅, 잎 |
| 세이지 | `#7D9A6A` | 옷, 차분한 초록 |
| 나무 | `#C98A4B` | 울타리, 가구, 손잡이 |
| 순무 자주 | `#B5559A` | 작물 포인트 색 |
| 지붕 빨강 | `#B85C47` | 지붕, 강조 |
| 하늘 | `#5C99E6` | 하늘, 물 |
| 강조 주황 | `#F29E33` | 선택 표시, 알림 |

## 비율과 크기

- 1 유닛 = 1 m. 원점은 바닥 중앙. Blender는 Z가 위, glb는 +Z가 앞.
- 타일 한 칸 = 1 m. 울타리 한 토막은 폭 1 m.
- 플레이어 키 1.65 m, 머리 높이는 키의 약 1/4. NPC도 같은 비율.
- 소품은 실제보다 약 1.2배 크게(읽히게) 만든다. 다 자란 순무는 높이 약 0.38 m.

## 재질

- 알베도 1장 + 노멀 1장. 거칠기 0.85 고정, 금속성 0.
- VARCO 텍스처에는 그림자와 하이라이트가 섞여 있다. 폴리싱에서 지우고 평평한 색으로 되돌린다.
- 텍셀 밀도: 1 m당 약 256 px. 소품은 공용 아틀라스(2048)에 모은다(M2부터).

## 예산

모바일 웹에서 30 fps를 지키기 위한 상한이다. 자동 검수(`validate_asset.py`)가 같은 값으로 검사한다.

| 종류 | 접두사 | 삼각형 | 텍스처 |
| --- | --- | --- | --- |
| 플레이어 | `char_` | 12,000 | 1024 |
| NPC | `npc_` | 8,000 | 1024 |
| 반려동물 | `pet_` | 3,000 | 1024 |
| 건물 | `bld_` | 8,000 | 1024 |
| 나무 | `tree_` | 3,000 | 1024 |
| 소품 | `prop_` | 1,500 | 1024 |
| 작물 | `crop_` | 1,500 | 1024 |
| 도구 | `tool_` | 1,500 | 1024 |
| 바위 | `rock_` | 800 | 1024 |
| 지형 타일 | `tile_` | 100 | 아틀라스 |

화면 전체: 삼각형 15만, 드로우콜 150, 텍스처 메모리 150 MB 이하.

## 이름 규칙

`종류_이름_변형` 형식, 영어 소문자·숫자·밑줄만 쓴다. 성장 단계는 `_s1`~`_s4`.
예: `crop_turnip_s2`, `prop_fence_wood_a`, `char_player`, `npc_mira`.

## VARCO 프롬프트

컨셉 이미지 하나에 물체 하나만 담는다. 공통 꼬리말을 붙여 스타일을 맞춘다.

공통 꼬리말:

```
Hand-painted texture look with soft painterly color gradients, gentle chunky proportions,
clean readable silhouette, no fine noisy detail. Object centered and fully visible,
plain flat light gray background, even soft studio lighting, no cast shadow, no ground,
no text, no other objects.
```

- 소품·작물: `as a stylized 3D game asset for a cozy farming game` + 생김새 + `Three-quarter view from slightly above` + 꼬리말
- 캐릭터: 생김새 + `Full body standing in a strict T-pose, arms straight out horizontally, palms down, legs slightly apart, front view facing camera, entire body visible` + 꼬리말
- 실존 게임의 캐릭터나 디자인을 이름으로 부르지 않는다. 생김새는 우리 말로 새로 쓴다.

## 에셋 목록과 상태 (M2)

모두 `validate_asset.py` 검수를 통과했다. 등급별 손 폴리싱이 남은 것은 "남은 일"에 적었다.

| 에셋 | 삼각형 | 텍스처 | 변환 방식 | 남은 일 |
| --- | --- | --- | --- | --- |
| `char_player` | 9,971 | 1024 | 리메시 + 베이크, VARCO 리깅 | A등급 폴리싱(아래 목록) |
| `bld_farmhouse` | 7,000 | 1024 | 데시메이트 + 베이크 | A등급: 창문·지붕 기와가 뭉개짐. 리토폴로지와 텍스처 리페인트 |
| `crop_turnip` / `crop_carrot` / `crop_potato` | 1,200 / 1,200 / 1,400 | 1024 | 베이크 / 베이크 / UV 유지 | 없음 |
| `crop_sprout` / `crop_young` | 400 / 800 | 512 | 베이크 / UV 유지 | 모든 작물이 같이 씀. 작물별 어린잎은 나중에 |
| `tree_oak` | 2,800 | 1024 | UV 유지 | 변형 1~2종 더 |
| `prop_fence_wood_a` | 1,400 | 1024 | 리메시 + 베이크 | 없음 |
| `prop_shipping_bin` / `prop_seed_stand` | 1,200 / 1,500 | 1024 | 베이크 / UV 유지 | 없음 |
| `rock_stone` / `prop_twig` / `prop_weed` | 594 / 500 / 598 | 512 | 베이크 / UV 유지 / UV 유지 | 없음 |
| `tool_hoe` / `tool_watering_can` / `tool_axe` / `tool_pickaxe` | 600~800 | 512 | UV 유지 + 손잡이 정렬 | 도끼 날 모양 다듬기 |

"UV 유지"(`--keep-uv`)는 잎처럼 얇은 물체에서 베이크 광선이 빗나가 검은 얼룩이 생길 때 쓴다. VARCO의 UV와 텍스처를 그대로 줄여 쓴다.

아이템 아이콘(`assets/ui/icons`)은 `render_icons.py`로 게임 모델을 찍어 만든다. 씨앗 아이콘은 삼베 주머니 위에 작물 아이콘을 얹은 것이다.

## 화면 예산 측정 (M2, 1280×720, 농장 한가운데, 작물 36포기)

| 품질 | 드로우콜 | 삼각형 | 텍스처 메모리 |
| --- | --- | --- | --- |
| LOW (모바일 웹) | 118 | 12.8만 | 36.5 MB |
| MEDIUM (데스크톱 웹) | 143 | 16.5만 | 48.5 MB |
| HIGH (윈도우) | 145 | 17.6만 | 68.8 MB |

LOW는 예산(드로우콜 150, 삼각형 15만, 텍스처 150 MB) 안이다. LOW에서는 작물·잔해 그림자를 끄고 풀 포기를 절반만 쓴다.
작물이 많아지면 드로우콜이 늘어나므로, M3에서 같은 작물·단계를 MultiMesh 하나로 묶는다.

## 풀밭 (0.13)

넓은 풀밭이 한 가지 초록으로 보이지 않게 세 겹으로 꾸민다. 모두 코드이고 그림 파일은 없다.

1. **땅 무늬**(`ground_grass.gdshader`의 `detail`): 가장자리를 뜯은 짙고 옅은 풀 무더기, 짧은 풀잎 획, 짙은 무더기 안의 클로버.
   LOW에서는 끈다(`Quality`의 `ground_detail`).
2. **풀 포기**(`grass_field.gd`): 고르게 뿌리지 않고 무리 짓는다. 무리 안은 촘촘하고 키가 크고, 밖은 성기고 짧다.
3. **강아지풀**: 가장 우거진 곳에만 MultiMesh 하나로. 겨울에는 이삭을 그리지 않는다.

농장 960×540 MEDIUM 에서 소프트웨어 그리기로 앞뒤를 번갈아 쟀을 때 차이는 측정 오차 안이었다(드로우콜 +1). 실제 GPU 에서는 재지 않았다.

## 시범 에셋 결과 (M0)

미리보기: `docs/previews/`. 수치: `docs/asset-reports/`.

| 에셋 | 등급 | 결과 | 남은 폴리싱 |
| --- | --- | --- | --- |
| `crop_turnip` | C | 데시메이트 1,200 삼각형, 1024 베이크. 형태와 색이 컨셉과 거의 같다 | 성장 단계 `_s1`~`_s3` 만들기 |
| `prop_fence_wood_a` | B | VARCO 쿼드 리메시 → 1,400 삼각형, 1024 베이크 | 충돌용 `-col` 메시, 기둥 윗면 정리 |
| `char_player` | A | 리메시 → 9,971 삼각형, 1024 베이크, VARCO 자동 리깅·걷기·대기 동작 | 아래 목록 |

`char_player` 폴리싱 목록 (A등급, Blender에서 직접):

1. 모자 챙 가장자리가 너덜거린다 → 챙을 새로 모델링.
2. 코·눈 주변에 구운 그림자가 남아 있다 → 얼굴 텍스처 리페인트.
3. 머리카락 실루엣이 거칠다 → 큰 덩어리 몇 개로 다시 정리.
4. 자동 리깅 가중치: 팔꿈치·앞치마·모자가 동작 중에 찌그러진다 → Weight Paint 손질.
5. 걷기 동작과 이동 속도 맞추기(발 미끄러짐) → `player.gd`의 `walk_anim_speed` 조정.
6. 농사 동작(괭이질, 물주기, 수확)은 직접 키 애니메이션.

## 에셋 목록과 상태 (M3)

| 이름 | 등급 | 삼각형 | 텍스처 | 크기(m) | 비고 |
| --- | --- | --- | --- | --- | --- |
| npc_mira / npc_bau / npc_hanul / npc_sol | A | 약 7,000 | 1024 | 키 1.62 / 1.52 / 1.72 / 1.58 | VARCO 리메시 + 리깅 + 걷기·대기. 가중치·앞치마 얼룩은 손 폴리싱 |
| bld_general_store | A | 7,000 | 1024 | 7.2 × 7.1 × 6.6 | 차양·진열 상자 포함 |
| bld_cottage_a / bld_cottage_b | B | 6,500 | 1024 | 5.6 폭 | 파란 지붕 / 초가지붕 |
| prop_fountain | B | 1,500 | 1024 | 3.6 × 2.3 | 마을 광장 가운데, 원통 충돌 |
| prop_bench / prop_lamp_post / prop_notice_board / prop_signpost | B·C | 600~1,200 | 512~1024 | | 가로등은 밤에 빛나는 공을 붙인다 |
| crop_strawberry / crop_cauliflower / crop_garlic | B | 1,000~1,400 | 512~1024 | | 잎이 얇아 `--keep-uv` |
| crop_tomato / crop_corn / crop_watermelon (여름) | B | 1,500 | 1024 | 높이 0.62 / 1.0 / 폭 0.62 | 컨셉(gpt-image-2.5-flare) → Generate3D, `--keep-uv` |
| crop_pumpkin / crop_eggplant / crop_sweet_potato (가을) | B | 1,500 | 1024 | 폭 0.62 / 높이 0.55 / 폭 0.6 | 같음. 옥수수는 여름·가을 둘 다 |

미리보기는 `docs/previews/`, 변환 기록은 `docs/asset-reports/`에 있다. 표지판 왼쪽 화살표가 VARCO 생성 단계에서 접혀 나왔던 것은 `tools/blender/fix_signpost.py`로 고쳤다.
모든 구운 텍스처는 바탕을 섬 색으로 채웠다(`tools/textures/fill_atlas.py`). 플레이어 코끝 얼룩은 `repaint.py`로 고쳤다.

