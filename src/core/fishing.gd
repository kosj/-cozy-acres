extends Node
## 낚시: 농장 연못에서 낚싯대로 물고기를 낚는다(2026-12 추가).
## 한 해 플레이 검사(tests/playthrough)에서 아침 농사·마을 일을 마치고 나면 하루의 절반쯤(게임 시간 5시간 반)이
## 비었다. 같은 장르의 대표작들은 농사 + "다른 한 가지"(낚시·채집·광산)로 남는 시간을 채우고, 그중 낚시가 가장 느긋한 놀이다.
## 계절·시간·날씨마다 나오는 물고기가 달라 "다른 때 다시 와 볼" 까닭을 만들고, 일지 도감·주민 선물로 이어진다.
##
## 하는 법(FishingSession): 연못을 보고 낚싯대를 쓰면 찌를 던진다 → 기다리다 찌가 쑥 들어가면(입질) 누른다 →
## 막대 위를 오가는 표시가 초록 칸에 올 때 한 번 더 누르면 낚는다. 실패해도 잃는 것은 기력 조금뿐이다.
## 저장 대상.

signal changed
signal caught(id: StringName, cm: int)

const ROD := &"fishing_rod"
const ENERGY := 6
## 하루에 낚을 수 있는 물고기 수가 정해져 있다(비 오는 날은 더). 다 낚으면 다음 날 다시 찬다.
## (2026-12 연못을 낚시터처럼 넓혔지만 한도는 그대로 둔다: 아래 균형 때문이다.)
## 한 해 봇 검사에서 제한 없이 오후 내내 낚으면 봄 한 철 낚시 수입(11,600G)이 농사 수입을 크게 넘어
## 농사가 곁가지가 됐다. 하루 6마리면 오후 두어 시간을 채우고 봄 수입의 1~2할쯤을 보탠다.
const DAILY := 6
const RAIN_BONUS := 3
## 첫해 봄 3일(늘 비 오는 날) 아침, 창고에서 할아버지의 낚싯대를 찾는다. 그 뒤에 시작한 옛 저장도 다음 아침에 받는다.
const ROD_DAY := 3

## 물고기: 계절(0 봄 ~ 3 겨울), 나오는 시각(시, 끝이 24를 넘으면 새벽까지), rain = 비 오는 날만,
## rain_any = 비 오는 날은 시각과 상관없이, weight = 나올 비중, cm = 크기 범위, hard = 어려움(0 쉬움 ~ 1 어려움).
## 판매가·이름·그림은 data/items/<id>.tres.
const FISH := {
	&"crucian_carp": {"seasons": [0, 1, 2], "hours": [6, 26], "weight": 30.0, "cm": [12, 30], "hard": 0.15},
	&"pale_chub": {"seasons": [0, 1], "hours": [6, 18], "weight": 26.0, "cm": [8, 16], "hard": 0.25},
	&"ricefish": {"seasons": [0, 1], "hours": [8, 17], "weight": 20.0, "cm": [2, 4], "hard": 0.1},
	&"chinese_minnow": {"seasons": [0, 2], "hours": [6, 12], "weight": 22.0, "cm": [7, 14], "hard": 0.25},
	&"carp": {"seasons": [0, 2], "hours": [6, 26], "weight": 12.0, "cm": [30, 80], "hard": 0.5},
	&"catfish": {"seasons": [1, 2], "hours": [18, 26], "rain_any": true, "weight": 14.0, "cm": [30, 90], "hard": 0.6},
	&"mandarin_fish": {"seasons": [1], "hours": [10, 17], "weight": 8.0, "cm": [20, 50], "hard": 0.75},
	&"loach": {"seasons": [2], "hours": [6, 26], "rain": true, "weight": 24.0, "cm": [10, 20], "hard": 0.35},
	&"smelt": {"seasons": [3], "hours": [6, 26], "weight": 40.0, "cm": [8, 15], "hard": 0.3},
	&"golden_carp": {"seasons": [0, 1, 2, 3], "hours": [6, 26], "weight": 1.2, "cm": [40, 70], "hard": 0.9},
}

## 여름 낚시 대회(윤슬네 국숫집이 연다): 그날 낚은 가장 큰 물고기로 상을 받는다. 결과와 상금은 다음 날 아침 편지로.
## 낚시를 "그냥 돈벌이"에서 한 해에 한 번 노려 보는 날로 만든다. 큰 놈이 나오는 시간·물고기를 알아 둘 까닭이 생긴다.
const CONTEST_SEASON := 1
const CONTEST_DAY := 9
## [최소 cm, 등수(한국어, 보일 때 tr), 상금]
const CONTEST_PRIZES := [[40, "1등", 2000], [25, "2등", 1000], [1, "참가상", 300]]

var save_key := "fishing"
## 물고기 id → {"n": 낚은 수, "best": 가장 큰 크기 cm}
var records: Dictionary = {}
var rod_given := false
var casts := 0
## 오늘 낚은 수(아침마다 0)
var caught_today := 0
## 낚시 대회 날 낚은 가장 큰 물고기(결과 편지를 보내면 비운다)
var contest_best := 0
var contest_fish: StringName = &""


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)
	EventBus.day_started.connect(func(_d: int) -> void:
		caught_today = 0
		_give_rod_if_due()
		_contest_morning())


func reset() -> void:
	records.clear()
	rod_given = false
	casts = 0
	caught_today = 0
	contest_best = 0
	contest_fish = &""
	changed.emit()


## 일지 도감 순서(계절 순, 같은 계절은 값 순).
static func all_fish() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in FISH:
		out.append(id)
	out.sort_custom(func(a: StringName, b: StringName) -> bool:
		var sa: int = FISH[a]["seasons"][0]
		var sb: int = FISH[b]["seasons"][0]
		if a == &"golden_carp" or b == &"golden_carp":
			return b == &"golden_carp" and a != &"golden_carp"
		if sa != sb:
			return sa < sb
		var ia := ItemDB.item(a)
		var ib := ItemDB.item(b)
		return (ia.sell_price if ia else 0) < (ib.sell_price if ib else 0))
	return out


## 지금(계절·시각·날씨) 낚일 수 있는 물고기.
func available(season: int = -1, minutes: int = -1, raining: int = -1) -> Array[StringName]:
	if season < 0:
		season = GameClock.season
	if minutes < 0:
		minutes = GameClock.minutes
	var rain := World.is_raining() if raining < 0 else raining == 1
	var hour := minutes / 60.0
	var out: Array[StringName] = []
	for id: StringName in FISH:
		var f: Dictionary = FISH[id]
		if not (f["seasons"] as Array).has(season):
			continue
		if f.get("rain", false) and not rain:
			continue
		var in_hours := hour >= float(f["hours"][0]) and hour < float(f["hours"][1])
		if not in_hours and not (f.get("rain_any", false) and rain):
			continue
		out.append(id)
	return out


## 지금 낚일 물고기 하나를 비중대로 고른다. 없으면 &"".
func pick(rng: RandomNumberGenerator) -> StringName:
	var pool := available()
	var total := 0.0
	for id in pool:
		total += float(FISH[id]["weight"])
	if total <= 0.0:
		return &""
	var r := rng.randf() * total
	for id in pool:
		r -= float(FISH[id]["weight"])
		if r <= 0.0:
			return id
	return pool[pool.size() - 1]


func size_of(id: StringName, rng: RandomNumberGenerator) -> int:
	var cm: Array = FISH[id]["cm"]
	# 작은 쪽이 흔하고 큰 것은 드물게
	return int(round(lerpf(float(cm[0]), float(cm[1]), pow(rng.randf(), 1.8))))


func hardness(id: StringName) -> float:
	return float(FISH.get(id, {}).get("hard", 0.3))


## 낚은 것을 적는다. 가장 큰 기록을 넘었으면 true.
func record(id: StringName, cm: int) -> bool:
	var r: Dictionary = records.get(id, {"n": 0, "best": 0})
	var first := int(r["n"]) == 0
	var best := cm > int(r["best"])
	r["n"] = int(r["n"]) + 1
	r["best"] = maxi(int(r["best"]), cm)
	records[id] = r
	caught_today += 1
	if is_contest_day() and cm > contest_best:
		contest_best = cm
		contest_fish = id
		EventBus.toast.emit(tr("낚시 대회 기록: %s %dcm!") % [tr(ItemDB.item(id).display_name) if ItemDB.item(id) else String(id), cm])
	caught.emit(id, cm)
	changed.emit()
	return best and not first


func count_of(id: StringName) -> int:
	return int(records.get(id, {}).get("n", 0))


func best_of(id: StringName) -> int:
	return int(records.get(id, {}).get("best", 0))


## 오늘 연못에 남은 물고기 수
func left_today() -> int:
	return maxi(0, DAILY + (RAIN_BONUS if World.is_raining() else 0) - caught_today)


## 낚아 본 물고기 가짓수
func kinds() -> int:
	return records.size()


func is_contest_day() -> bool:
	return int(GameClock.season) == CONTEST_SEASON and GameClock.day == CONTEST_DAY


## 크기에 맞는 상(CONTEST_PRIZES 의 번호)
static func contest_rank(cm: int) -> int:
	for i in CONTEST_PRIZES.size():
		if cm >= int(CONTEST_PRIZES[i][0]):
			return i
	return CONTEST_PRIZES.size() - 1


## 대회 날 아침 알림, 다음 날 아침 결과 편지(상금 첨부)
func _contest_morning() -> void:
	if is_contest_day() and rod_given:
		EventBus.toast.emit(tr("오늘은 윤슬네 낚시 대회 날! 오늘 낚은 가장 큰 물고기로 상을 받아요"))
	elif contest_best > 0:
		var rank := contest_rank(contest_best)
		Mail.send(&"fish_contest_result", 0, ["yunseul", contest_best, String(contest_fish), GameClock.year, rank],
			{"money": int(CONTEST_PRIZES[rank][2])})
		contest_best = 0
		contest_fish = &""


func _give_rod_if_due() -> void:
	if rod_given or GameClock.total_days() + 1 < ROD_DAY:
		return
	if Inventory.count_of(ROD) > 0:
		rod_given = true
		return
	if Inventory.add_item(ROD, 1) > 0:
		return  # 가방이 가득 — 다음 아침에 다시
	rod_given = true
	EventBus.toast.emit(tr("창고에서 할아버지가 쓰던 낚싯대를 찾았어요! 연못 가에서 물을 보고 쓰면 낚시해요. 비 오는 날엔 더 잘 물어요"))
	changed.emit()


func to_dict() -> Dictionary:
	var r := {}
	for id: StringName in records:
		r[String(id)] = records[id]
	return {"records": r, "rod_given": rod_given, "casts": casts, "caught_today": caught_today,
		"contest_best": contest_best, "contest_fish": String(contest_fish)}


func from_dict(d: Dictionary) -> void:
	reset()
	var r: Dictionary = d.get("records", {})
	for id: String in r:
		var e: Dictionary = r[id]
		records[StringName(id)] = {"n": int(e.get("n", 0)), "best": int(e.get("best", 0))}
	rod_given = bool(d.get("rod_given", false))
	casts = int(d.get("casts", 0))
	caught_today = int(d.get("caught_today", 0))
	contest_best = int(d.get("contest_best", 0))
	contest_fish = StringName(d.get("contest_fish", ""))
	changed.emit()
