extends Node
## 마을 게시판 부탁. 주마다(1·8·15·22일) 주민 한 명이 부탁을 하나 붙인다(한 번에 셋까지).
## 기한(14일) 안에 게시판에서 물건을 건네면 돈과 호감도를 받는다. 저장 대상.
##
## 부탁 하나: {npc, item, count, reward, points, due(총 날짜), line(문구 번호)}
## 미라·하늘·솔·도담은 그 계절 작물, 바우는 나무·돌·섬유, 윤슬은 연못 물고기를 자주 부탁한다.
## 기를 작물이 없는 겨울에는 모두 재료나 채집물(윤슬은 빙어)을 부탁한다.
##
## 두 번째 해부터는 계절마다 "큰 주문"(big)도 하나 붙는다: 세 가지 물건을 많이, 계절이 끝날 때까지.
## 있는 만큼 나눠서 건넬 수 있고, 다 채우면 큰돈과 그 계절에만 받는 꾸미기 물건이 온다(다음 날 편지로).

signal changed

const POST_DAYS := [1, 8, 15, 22]
const MAX_ACTIVE := 3
const DAYS_TO_DO := 14
## 부탁을 들어주면 오르는 호감도(하트 한 칸 = 250점)
const POINTS := 150
## 부탁하는 사람마다 하는 말(한국어 원문, 보일 때 tr). 몇 번째를 쓸지는 부탁마다 정해 둔다.
## 미라·하늘·솔의 세 번째 줄은 겨울(재료 부탁)에 쓴다.
const LINES := {
	&"mira": ["진열대가 텅 비었어요! 가져다주면 넉넉히 쳐 줄게요.", "단골손님이 꼭 찾는 게 있어서요. 도와줄래요?", "가게 난로 땔감이랑 선반 손볼 재료가 떨어졌어요. 좀 나눠 줄래요?"],
	&"bau": ["작업장에 쓸 재료가 모자라. 좀 구해다 주게.", "다리 하나 고쳐야 하는데 재료가 없구먼."],
	&"hanul": ["다음 그림에 꼭 그리고 싶은 게 있어요! 진짜를 보고 그려야 해요.", "색을 연구하려고요. 가져다주면 그림 한 장 값은 드릴게요!", "겨울 그림에 쓸 액자를 직접 만들어 보려고요. 재료 좀 구해 줄 수 있어요?"],
	&"sol": ["마을 잔치 음식을 준비하고 있어요. 조금만 보태 주세요.", "혼자 사는 어르신들께 나눠 드리려고요.", "어르신 댁 담장이 눈 무게에 무너졌대요. 고칠 재료가 필요해요."],
	&"yunseul": ["오늘 국물 낼 재료가 모자라요. 좀 구해다 줄래요? 국수 값은 넉넉히 쳐 드릴게요.", "새 메뉴를 시험해 보려고요. 재료 좀 나눠 줄 수 있어요?", "가게 아궁이 땔감이 다 떨어졌어요. 좀 나눠 줄래요?"],
	&"dodam": ["고개 너머 할머니께 갖다드릴 선물을 찾고 있어요. 도와주실래요?", "우체국 사람들 간식으로 나눠 먹고 싶어서요!", "우체국 지붕이 눈에 샜대요. 고칠 재료 좀 보태 주세요."],
}
## 윤슬은 연못 물고기를 자주 부탁한다(낚싯대를 받은 뒤). 귀한 물고기는 부탁하지 않는다.
const FISH_ASKERS := [&"yunseul"]
const FISH_CHANCE := 0.6
const FISH_MIN_WEIGHT := 12.0
const MATERIALS := {&"wood": 10, &"stone": 8, &"fiber": 12}
const MATERIAL_REWARD := 250
## 두 번째 해부터 부탁 개수·보상 배수
const YEAR2_COUNT := 1.5
const YEAR2_REWARD := 1.7

## 큰 주문: 셋째 날에 붙어 28일까지. 자리마다 후보 [물건, 개수] 가운데 하나를 해마다 다르게 고른다.
## 물고기는 낚싯대가 있을 때, 요리는 만들 줄 알 때만 고르고, 첫 후보는 언제나 구할 수 있는 것이다.
const BIG_YEAR := 2
const BIG_DAY := 3
const BIG_LAST_DAY_TO_POST := 14
const BIG := {
	GameClock.Season.SPRING: {"npc": &"sol", "gift": &"deco_pinwheels",
		"line": "고개 너머 봄 장터에 우리 마을 이름으로 한 수레 보내기로 했어요. 한 철 동안 천천히 모아 주세요!",
		"parts": [
			[[&"turnip", 30], [&"potato", 20], [&"carrot", 16]],
			[[&"strawberry", 12], [&"cauliflower", 8], [&"garlic", 18]],
			[[&"wild_chive", 5], [&"dandelion", 6], [&"crucian_carp", 4], [&"potato_pancake", 3]]]},
	GameClock.Season.SUMMER: {"npc": &"yunseul", "gift": &"deco_lotus",
		"line": "강 아랫마을 천렵 잔치 음식을 맡았어요! 재료가 산더미처럼 필요해요. 되는 대로 조금씩 가져다주세요.",
		"parts": [
			[[&"corn", 20], [&"tomato", 24]],
			[[&"watermelon", 7], [&"tomato", 16], [&"corn", 14]],
			[[&"mulberry", 6], [&"wild_raspberry", 6], [&"crucian_carp", 5], [&"grilled_corn", 3]]]},
	GameClock.Season.FALL: {"npc": &"mira", "gift": &"deco_mums",
		"line": "읍내 큰 상점에서 한가위 선물 바구니를 주문했어요. 우리 가게가 생긴 뒤로 제일 큰 주문이에요!",
		"parts": [
			[[&"eggplant", 18], [&"corn", 16], [&"sweet_potato", 12]],
			[[&"pumpkin", 6], [&"sweet_potato", 9]],
			[[&"chestnut", 6], [&"shiitake", 5], [&"roasted_chestnuts", 2], [&"pumpkin_porridge", 2]]]},
	GameClock.Season.WINTER: {"npc": &"bau", "gift": &"deco_stonelamp",
		"line": "눈에 갇힌 윗마을에 겨울 날 것을 올려 보내려 하네. 땔감이랑 먹을 것을 넉넉히 모아 주게.",
		"parts": [
			[[&"wood", 60], [&"stone", 50]],
			[[&"winter_berry", 8], [&"pinecone", 10]],
			[[&"fiber", 40], [&"smelt", 8], [&"fried_smelt", 3], [&"roasted_sweet_potato", 2]]]},
}
## 해가 갈수록 개수가 는다(3년차 +20%, 많아야 +60%)
const BIG_GROW := 0.2
const BIG_GROW_MAX := 0.6
## 물건값의 이만큼을 준다. 재료가 싼 겨울도 이보다는 많이 준다.
const BIG_REWARD := 1.7
const BIG_REWARD_MIN := 2500
const BIG_POINTS := 300

var save_key := "requests"
var active: Array[Dictionary] = []
## 지금까지 들어준 부탁 수(업적·대사용)
var done_count := 0
## 지금 붙은 큰 주문: {season, year, npc, reward, parts: [{item, count, got}]}. 없으면 비어 있다.
var big: Dictionary = {}
## 큰 주문을 채운 횟수: 계절 → 횟수
var big_done: Dictionary = {}
## 마지막으로 붙인 큰 주문의 계절 번호(한 계절에 한 번만 붙인다)
var big_posted := -1
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)
	EventBus.day_started.connect(func(_d: int) -> void: on_new_day())


func reset() -> void:
	active.clear()
	done_count = 0
	big = {}
	big_done.clear()
	big_posted = -1
	changed.emit()


## 하루가 시작될 때: 기한이 지난 부탁을 떼고, 붙이는 날이면 새 부탁을 붙인다.
func on_new_day() -> void:
	var today := GameClock.total_days()
	var expired := active.filter(func(r: Dictionary) -> bool: return int(r["due"]) < today)
	if not expired.is_empty():
		active = active.filter(func(r: Dictionary) -> bool: return int(r["due"]) >= today)
		EventBus.toast.emit(tr("게시판 부탁 %d개가 기한을 넘겨 떼어졌어요") % expired.size())
	# 첫해 봄 1일은 튜토리얼과 겹치므로 건너뛴다(첫 부탁은 8일).
	var first_day := GameClock.total_days() == 0
	if GameClock.day in POST_DAYS and active.size() < MAX_ACTIVE and not first_day:
		var r := make_request(today)
		if not r.is_empty():
			active.append(r)
			EventBus.toast.emit(tr("마을 게시판에 새 부탁이 붙었어요"))
	_big_morning()
	changed.emit()


# ---------------------------------------------------------------- 큰 주문

func _big_morning() -> void:
	var now := _season_index()
	if not big.is_empty() and int(big["year"]) * 4 + int(big["season"]) != now + 4:
		_close_big()
	if GameClock.year < BIG_YEAR or big_posted == now or GameClock.day < BIG_DAY or GameClock.day > BIG_LAST_DAY_TO_POST:
		return
	big_posted = now
	big = make_big(int(GameClock.season), GameClock.year)
	EventBus.toast.emit(tr("게시판에 이번 계절의 큰 주문이 붙었어요!"))


## 첫해 봄이 0 인 계절 번호
func _season_index() -> int:
	return (GameClock.year - 1) * 4 + int(GameClock.season)


## 그해 그 계절의 큰 주문. 같은 해에는 늘 같다(그때 낚싯대·요리법이 있는지만 다르다).
func make_big(season: int, year: int) -> Dictionary:
	_rng.seed = hash("big:%d:%d" % [year, season])
	var def: Dictionary = BIG[season]
	var grow := 1.0 + minf((year - BIG_YEAR) * BIG_GROW, BIG_GROW_MAX)
	var parts: Array = []
	var worth := 0.0
	for slot: Array in def["parts"]:
		var pick := _rng.randi()
		var can := slot.filter(func(c: Array) -> bool: return _big_can_get(c[0]) and not parts.any(func(p: Dictionary) -> bool: return p["item"] == c[0]))
		var c: Array = can[pick % can.size()]
		var count := ceili(int(c[1]) * grow)
		parts.append({"item": c[0], "count": count, "got": 0})
		worth += ItemDB.item(c[0]).sell_price * count
	return {"season": season, "year": year, "npc": def["npc"], "reward": maxi(BIG_REWARD_MIN, roundi(worth * BIG_REWARD / 100.0) * 100), "parts": parts}


func _big_can_get(id: StringName) -> bool:
	if Fishing.FISH.has(id):
		return Fishing.rod_given
	if Cooking.RECIPES.has(id):
		return Cooking.knows(id)
	return true


func big_gift() -> StringName:
	return BIG[int(big["season"])]["gift"] if not big.is_empty() else &""


func big_line() -> String:
	return tr(BIG[int(big["season"])]["line"]) if not big.is_empty() else ""


## 큰 주문 남은 날(오늘 포함)
func big_days_left() -> int:
	return GameClock.DAYS_PER_SEASON - GameClock.day + 1


## 가방에 있는 것으로 지금 더 건넬 수 있는 개수
func big_ready() -> int:
	var n := 0
	for p: Dictionary in big.get("parts", []):
		n += mini(Inventory.count_of(p["item"]), int(p["count"]) - int(p["got"]))
	return n


## 지금 건네면 다 채워지는지
func big_can_finish() -> bool:
	if big.is_empty():
		return false
	return (big["parts"] as Array).all(func(p: Dictionary) -> bool: return Inventory.count_of(p["item"]) >= int(p["count"]) - int(p["got"]))


## 가진 만큼 건넨다. 건넨 개수를 돌려준다. 다 채우면 보상을 주고 떼며 선물은 다음 날 아침 편지로 온다.
func give_big() -> int:
	var given := 0
	for p: Dictionary in big.get("parts", []):
		var n := mini(Inventory.count_of(p["item"]), int(p["count"]) - int(p["got"]))
		if n > 0 and Inventory.remove_item(p["item"], n):
			p["got"] = int(p["got"]) + n
			given += n
	if given == 0:
		return 0
	if (big["parts"] as Array).all(func(p: Dictionary) -> bool: return int(p["got"]) >= int(p["count"])):
		var season := int(big["season"])
		PlayerState.add_money(big_reward())
		Relationships.add_points(big["npc"], BIG_POINTS)
		Mail.send(StringName("big_thanks_%d" % season), 1, [int(big["year"])], {"items": {big_gift(): 1}})
		big_done[season] = int(big_done.get(season, 0)) + 1
		big = {}
	changed.emit()
	return given


func big_reward() -> int:
	return reward_of(big)


## 지금까지 채운 큰 주문 수
func big_count() -> int:
	var n := 0
	for s: int in big_done:
		n += int(big_done[s])
	return n


## 계절이 바뀌어 기한이 지난 큰 주문: 모아 준 만큼은 물건값을 받는다.
func _close_big() -> void:
	var worth := 0
	for p: Dictionary in big["parts"]:
		worth += ItemDB.item(p["item"]).sell_price * int(p["got"])
	big = {}
	if worth > 0:
		PlayerState.add_money(worth)
		EventBus.toast.emit(tr("큰 주문이 기한을 넘겼어요. 모아 준 만큼 값을 받았어요 +%sG") % Look.number(worth))
	else:
		EventBus.toast.emit(tr("큰 주문이 기한을 넘겨 떼어졌어요"))


## 새 부탁 하나. 날짜로 씨앗을 정해 같은 날에는 같은 부탁이 나온다(저장·불러오기 뒤에도).
func make_request(today: int) -> Dictionary:
	_rng.seed = hash("request:%d" % today)
	var npcs: Array = LINES.keys()
	# 이미 부탁 중인 사람은 빼고 고른다
	npcs = npcs.filter(func(n: StringName) -> bool: return not active.any(func(r: Dictionary) -> bool: return r["npc"] == n))
	if npcs.is_empty():
		return {}
	var npc: StringName = npcs[_rng.randi() % npcs.size()]
	var item_id := &""
	var count := 0
	var reward := 0
	var line := _rng.randi() % 2
	var options := season_products()
	# 그 계절 채집물도 가끔 부탁한다(작물이 없는 겨울에는 재료와 반반).
	var wild := forage_products()
	var fish := fish_products()
	var ask_fish := npc in FISH_ASKERS and not fish.is_empty() and _rng.randf() < FISH_CHANCE
	var ask_wild := not ask_fish and npc != &"bau" and not wild.is_empty() and _rng.randf() < (0.5 if options.is_empty() else 0.25)
	if ask_fish:
		var f: ItemData = fish[_rng.randi() % fish.size()]
		item_id = f.id
		count = clampi(int(100.0 / maxf(f.sell_price, 1.0)), 1, 3)
		reward = maxi(150, int(round(f.sell_price * count * 2.5 / 10.0)) * 10)
	elif ask_wild:
		var w: ItemData = wild[_rng.randi() % wild.size()]
		item_id = w.id
		count = clampi(int(150.0 / maxf(w.sell_price, 1.0)), 2, 4)
		reward = maxi(100, int(round(w.sell_price * count * 2.0 / 10.0)) * 10)
	elif npc == &"bau" or options.is_empty():
		var keys: Array = MATERIALS.keys()
		item_id = keys[_rng.randi() % keys.size()]
		count = MATERIALS[item_id]
		reward = MATERIAL_REWARD
		if npc != &"bau":
			line = 2
	else:
		var it: ItemData = options[_rng.randi() % options.size()]
		item_id = it.id
		count = clampi(int(400.0 / maxf(it.sell_price, 1.0)), 2, 8)
		reward = maxi(100, int(round(it.sell_price * count * 1.5 / 10.0)) * 10)
	# 두 번째 해부터는 큰 부탁: 더 많이, 더 넉넉히(밭이 커진 만큼)
	if today >= GameClock.DAYS_PER_SEASON * 4:
		count = ceili(count * YEAR2_COUNT)
		reward = int(round(reward * YEAR2_REWARD / 10.0)) * 10
	return {"npc": npc, "item": item_id, "count": count, "reward": reward, "points": POINTS,
		"due": today + DAYS_TO_DO - 1, "line": line}


## 이번 계절 연못에서 흔히 낚이는 물고기(낚싯대를 받은 뒤). 귀한 물고기는 빼고.
func fish_products() -> Array[ItemData]:
	var out: Array[ItemData] = []
	if not Fishing.rod_given:
		return out
	for id: StringName in Fishing.FISH:
		var f: Dictionary = Fishing.FISH[id]
		if not (f["seasons"] as Array).has(int(GameClock.season)) or float(f["weight"]) < FISH_MIN_WEIGHT:
			continue
		if f.get("rain", false) or int(f["hours"][0]) >= 18:
			continue
		var it := ItemDB.item(id)
		if it:
			out.append(it)
	return out


## 이번 계절 채집물(Forage).
func forage_products() -> Array[ItemData]:
	var out: Array[ItemData] = []
	for id: StringName in Forage.ITEMS.get(GameClock.season, []):
		var it := ItemDB.item(id)
		if it:
			out.append(it)
	return out


## 이번 계절에 7일 안에 길러 낼 수 있는 작물 수확물(부탁 기한 안에 해낼 수 있는 것만).
func season_products() -> Array[ItemData]:
	var out: Array[ItemData] = []
	for it: ItemData in ItemDB.items.values():
		if it.kind != ItemData.Kind.SEED:
			continue
		var c := ItemDB.crop(it.crop_id)
		if c == null or not c.seasons.has(int(GameClock.season)) or c.total_days() > 6 or it.shop_until_day < 28:
			continue
		var product := ItemDB.item(c.product_id)
		if product:
			out.append(product)
	return out


func can_deliver(r: Dictionary) -> bool:
	return Inventory.count_of(r["item"]) >= int(r["count"])


## 부탁을 들어준다. 물건을 빼고 돈·호감도를 준다. 성공하면 true.
func deliver(index: int) -> bool:
	if index < 0 or index >= active.size():
		return false
	var r := active[index]
	if not Inventory.remove_item(r["item"], int(r["count"])):
		return false
	PlayerState.add_money(reward_of(r))
	Relationships.add_points(r["npc"], int(r["points"]))
	active.remove_at(index)
	done_count += 1
	changed.emit()
	return true


## 실제로 받는 보상. 솔과 6하트가 되면 늘어난다(Relationships 혜택 board_bonus).
func reward_of(r: Dictionary) -> int:
	if Relationships.has_perk(&"board_bonus"):
		return roundi(int(r["reward"]) * Relationships.BOARD_BONUS / 10.0) * 10
	return int(r["reward"])


func line_of(r: Dictionary) -> String:
	var lines: Array = LINES.get(StringName(r["npc"]), [""])
	return tr(lines[int(r["line"]) % lines.size()])


func days_left(r: Dictionary) -> int:
	return int(r["due"]) - GameClock.total_days() + 1


func to_dict() -> Dictionary:
	var list := []
	for r in active:
		list.append({"npc": String(r["npc"]), "item": String(r["item"]), "count": r["count"], "reward": r["reward"],
			"points": r["points"], "due": r["due"], "line": r["line"]})
	var out := {"active": list, "done": done_count, "big_posted": big_posted}
	if not big.is_empty():
		var parts := []
		for p: Dictionary in big["parts"]:
			parts.append({"item": String(p["item"]), "count": p["count"], "got": p["got"]})
		out["big"] = {"season": big["season"], "year": big["year"], "npc": String(big["npc"]), "reward": big["reward"], "parts": parts}
	var seasons := {}
	for s: int in big_done:
		seasons[str(s)] = big_done[s]
	out["big_done"] = seasons
	return out


func from_dict(d: Dictionary) -> void:
	active.clear()
	for r: Dictionary in d.get("active", []):
		active.append({"npc": StringName(r["npc"]), "item": StringName(r["item"]), "count": int(r["count"]),
			"reward": int(r["reward"]), "points": int(r.get("points", POINTS)), "due": int(r["due"]), "line": int(r.get("line", 0))})
	done_count = int(d.get("done", 0))
	big_posted = int(d.get("big_posted", -1))
	big = {}
	var b: Dictionary = d.get("big", {})
	if not b.is_empty():
		var parts := []
		for p: Dictionary in b["parts"]:
			parts.append({"item": StringName(p["item"]), "count": int(p["count"]), "got": int(p["got"])})
		big = {"season": int(b["season"]), "year": int(b["year"]), "npc": StringName(b["npc"]), "reward": int(b["reward"]), "parts": parts}
	big_done.clear()
	var seasons: Dictionary = d.get("big_done", {})
	for s: String in seasons:
		big_done[int(s)] = int(seasons[s])
	changed.emit()
