# 밸런스: 기준 곡선과 자동 검사

난이도 곡선은 같은 장르의 대표작 **스타듀 밸리 1년차 봄**을 기준으로 맞춘다.
수치는 규칙(기력·시간·날씨·호감도)과 작물(가격·성장일)로 나뉜다. 규칙은 `data/balance/default.tres`(`src/data/balance_data.gd`)에 있고, 작물은 `data/crops`·`data/items`에 있다.
기준 수치는 출처와 함께 `tests/balance/reference/`에 CSV로 두고, 자동 검사가 우리 수치와 비교한다.

## 1. 기준 수치와 우리 값

### 규칙

| 항목 | 기준 게임 | 우리 | 출처 |
| --- | --- | --- | --- |
| 시작 돈·씨앗 | 500G, 파스닙 씨앗 15 | 500G, 순무 씨앗 15 | [StrategyWiki](https://strategywiki.org/wiki/Stardew_Valley/First_Spring) |
| 최대 기력 | 270 | 270 | [Energy](https://stardewvalleywiki.com/energy) |
| 도구 한 번 기력 | 2 (괭이·도끼·곡괭이·물뿌리개) | 2, 잡초는 맨손 0 | [Tools](https://stardewvalleywiki.com/Tools) |
| 물뿌리개 용량 | 40칸 | 40칸 | [Watering Can](https://stardewvalleywiki.com/Watering_can) |
| 하루 길이 | 06:00~02:00, 게임 1분 = 0.7초(약 14분) | 같음 | [Time](https://stardewvalleywiki.com/Time) |
| 늦게 자기 | 24시 이후 잘수록 기력 덜 참, 2시에 쓰러지면 50% | 같음(24시 100% → 26시 50%) | [Day Cycle](https://stardewvalleywiki.com/Day_Cycle) |
| 쓰러짐 벌금 | 가진 돈 10%, 최대 1,000G | 같음 | [Passing out](https://stardewvalleywiki.com/Passing_out) |
| 봄 비 확률 | 18.3%, 첫해 봄 1·2·4·5일 맑음, 3일 비 | 같음 | [Weather data](https://stardewvalleywiki.com/Modding:Weather_data) |
| 하트 1칸 | 250점, 10칸 | 같음 | [Heart](https://stardewvalleywiki.com/Heart) |
| 대화 | 하루 첫 대화 +20 | 같음 | [Gifts](https://stardewvalleywiki.com/Gifts) |
| 선물 | 아주 좋아함 80, 좋아함 45, 보통 20, 싫어함 −20 | 같음 | [Friendship guide](https://gamerant.com/stardew-valley-friendship-point-system-guide/) |
| 선물 횟수 | 하루 1번, 주 2번, 꽉 채우면 +10 | 같음 | [Gifting](https://www.stardewvalleywiki.com/Gifting), [Friendship](https://stardewvalleywiki.com/friendship) |
| 호감도 감소 | 말을 안 건 날 −2 | 같음(10하트부터 멈춤) | [Social](https://stardewvalleywiki.com/Social) |

### 작물 (같은 역할끼리)

| 우리 작물 | 기준 작물 | 씨앗 | 판매가 | 성장일 | 다시 열림 | 하루당 이익(봄 1일 심기) |
| --- | --- | --- | --- | --- | --- | --- |
| 순무 | 파스닙 | 20 | 35 | 4 | – | 3.75 |
| 마늘 | 마늘 | 40 | 60 | 4 | – | 5.00 |
| 감자 | 감자 (덤 25%) | 50 | 80 | 6 | – | 8.33 |
| 당근 | 케일 | 70 | 110 | 6 | – | 6.67 |
| 콜리플라워 | 콜리플라워 | 80 | 175 | 12 | – | 7.92 |
| 딸기 | 딸기 (13일 하루만 판매) | 100 | 120 | 8 | 4일 | 11.67 (13일 심기) |

하루당 이익 = (거두는 횟수 × 판매가 − 씨앗값) / 자리 차지 날 수 ([위키 공식](https://stardewvalleywiki.com/Spring_Crops)). 출처: [Spring](https://stardewvalleywiki.com/Spring), [Crops guide](https://carlsguides.com/stardewvalley/farming/crops.php).

같은 장르의 다른 게임도 봄 작물이 비슷한 자리에 있다. 코랄 아일랜드는 순무 씨앗 15·판매 40·4일, 감자 25·75·5일, 콜리플라워 70·175·10일, 딸기 145·102·10일(4일마다 다시 열림)이다([Coral Island 공략](https://gamepur.com/?p=571361), [PCInvasion](https://pcinvasion.com/?p=401334)). "싼 4일 작물 → 6일 중급 → 10~12일 고가 → 다시 열리는 베리" 구성이 장르 공통이고, 우리도 이 구성을 따른다.

### 의도한 차이

- **마늘**: 기준 게임은 2년차부터지만 우리는 첫해부터 판다. 하루당 이익이 감자보다 낮아 곡선에는 영향이 없고(검사로 확인), 이장 솔이 아주 좋아하는 선물이라 일찍 필요하다.
- **당근·마늘의 쓸모**: 돈만 보면 감자·콜리플라워가 낫다. 당근은 하늘, 마늘은 솔이 아주 좋아하는 선물이라 다른 쓸모가 있다(기준 게임의 케일·마늘과 같은 위치).
- **딸기**: 기준 게임은 봄 13일 축제에서만 판다. 우리는 축제가 아직 없어서 미라의 가게가 13일 하루만 들여놓는다. 축제를 만들면 그쪽으로 옮긴다.
- **아직 없는 것**: 탈진 상태(기력 0 아래 −15까지 쓰기), 집 안 침대(우리는 어디서 쓰러져도 벌금), 채집·낚시 수입. 시뮬레이터도 잔해 치우기 비용과 채집을 넣지 않았다.

### 돈 쓸 곳과 목표 (씨앗 말고)

- **바우의 도구 손보기**(`PlayerState.UPGRADES`): 괭이 600G+나무 10(세 칸 갈기), 물뿌리개 800G+돌 10(세 칸 물 주기, 물 두 배), 도끼·곡괭이 각 400G+재료 6(잔해 치울 때 기력 절반). 넷 다 하면 2,200G로, 보통 플레이 봄 순이익(약 5,000G)의 절반쯤이다. 괭이·물뿌리개는 기력 한계가 오는 봄 중반(보통 봇 기준 15일 전후)에 살 수 있는 값으로 잡았다. 기준 게임의 첫 도구 강화(구리 2,000G + 구리 주괴 5)보다 싸고 기다리는 날이 없다. 아늑한 쪽으로 기울인 것이다.
- **마을 게시판 부탁**(`src/core/requests.gd`): 1·8·15·22일에 하나씩 붙고 14일 안에 건네면 된다(동시에 많아야 둘). 작물 부탁은 그 계절 6일 안에 자라는 작물을 판매가 ×1.5로 사 주고(최소 100G), 재료 부탁은 250G다. 들어주면 그 사람 호감도 +150점(하트 0.6칸). 계절마다 약 1,500G와 하트 2~3칸이 더 생긴다. 기를 작물이 없는 겨울에는 모두 재료를 부탁해서 겨울에도 할 일이 남는다.

## 2. 난이도 곡선의 모양

봇 세 가지를 같은 규칙으로 돌린 봄 28일 결과(기준 = 우리, `balance_test` 출력):

| 봇 | 플레이 | 7일 | 14일 | 21일 | 28일(판매 합계) | 봄 순이익 | 가장 많이 심은 칸 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 느긋함 | 기력 30%, 싼 씨앗, 4일마다 장보기, 주 1회 물 깜빡 | 1,050 | 2,275 | 3,080 | 4,830 | 2,370 | 36 |
| 보통 | 기력 50%, 이익 좋은 씨앗, 3일마다 장보기 | 525 | 2,325 | 3,725 | 9,305 | 4,955 | 44 |
| 효율 | 기력 90%, 매일 장보기, 번 돈 전부 재투자 | 525 | 2,525 | 4,525 | 18,425 | 8,475 | 85 |

- **초반(1~7일)은 돈이 한계다.** 씨앗 살 돈이 모자라 심을 칸을 다 못 채운다. 효율 봇은 첫 주 7일 내내 돈에 막힌다.
- **중반 이후는 기력이 한계다.** 효율 봇은 22일에 처음 기력에 막힌다(매일 물 줄 수 있는 칸 ≈ 270 × 0.9 / 2).
- **보통 플레이의 봄 순이익은 약 5,000G**로, 1년차 공략이 권하는 봄 작물 수입 3,000~5,000G와 맞는다([공략](https://lootlore-d2ce2.web.app/en/stardew-valley/guides/year-one-money-guide)). 시뮬레이터가 실제 플레이와 비슷한 크기를 낸다는 보정 근거다.
- **호감도**: 매일 대화 + 주 2번 아주 좋아하는 선물이면 4하트 22일, 8하트 45일, 10하트 57일(약 2계절). 이틀에 한 번 대화만 하면 4하트까지 111일.

## 3. 자동 검사 구조

| 층 | 파일 | 무엇을 | 시간 |
| --- | --- | --- | --- |
| 규칙 단위 | `tests/smoke_test.gd` | 실제 씬에서 규칙이 그대로 동작하는지(선물 주 2번, 쓰러짐 벌금, 비 자동 물주기, 딸기 판매일 등) | 약 1분 |
| 곡선 비교 | `tests/balance/balance_test.gd` | 기준 vs 우리 곡선(±15%, 느긋함 ±20%), 모양(돈 한계 날 수, 처음 기력 한계 날 ±3일, 최대 칸 ±20%), 작물 역할별 하루당 이익(±10%), 손해 작물 없음, 시뮬레이터 보정, 호감도 속도(±3일) | 1초 |
| 재현 | `tests/balance/fidelity_test.gd` | 같은 장보기 계획을 시뮬레이터와 실제 플레이어 동작으로 9일 돌려 아침 돈·쓴 기력·심은 칸이 날마다 같은지 | 약 30초 |

`FarmSim`(`tests/balance/farm_sim.gd`)은 게임 규칙을 숫자로만 돌리는 시뮬레이터다. 우리 수치는 게임 데이터에서 바로 읽으므로 따로 옮겨 적을 필요가 없다.
재현 검사가 있어서 게임 코드의 규칙이 바뀌면(예: 물주기 기력) 시뮬레이터와 어긋난 것이 바로 드러난다.

CI(`.github/workflows/web.yml`)가 푸시마다 세 검사를 돌리고, 날짜별 결과 표 `balance_report.csv`를 산출물로 올린다.

```bash
godot --headless --path . res://tests/balance/balance_test.tscn -- --out=balance_report.csv
godot --headless --path . res://tests/balance/fidelity_test.tscn
```

## 4. 수치를 바꿀 때

1. 규칙은 `data/balance/default.tres`, 작물은 `data/items/*.tres`·`data/crops/*.tres`를 고친다.
2. `balance_test`를 돌린다. 곡선이 기준 범위를 벗어나면 실패하고, 어느 날 얼마나 벗어났는지 나온다.
3. 일부러 기준과 다르게 가는 결정이면 이 문서의 "의도한 차이"에 이유를 적고, 검사 허용 범위(`CURVE_TOLERANCE` 등)를 조정한다.
4. 새 작물은 `tests/balance/reference/role_map.csv`에 기준 게임의 어느 작물 역할인지 적는다.
5. 새 계절·도구 업그레이드·스프링클러를 만들 때는 기준 게임의 해당 수치를 `reference/`에 출처와 함께 더하고, 봇 전략에 업그레이드 구매를 넣는다. 다음 기준점은 구리 물뿌리개 2,000G(용량 55칸, [Watering Can](https://stardewvalleywiki.com/Watering_can))와 여름 작물이다.
