extends Node
## 마을 게시판 부탁. 주마다(1·8·15·22일) 주민 한 명이 부탁을 하나 붙인다(한 번에 셋까지).
## 기한(14일) 안에 게시판에서 물건을 건네면 돈과 호감도를 받는다. 저장 대상.
##
## 부탁 하나: {npc, item, count, reward, points, due(총 날짜), line(문구 번호)}
## 미라·하늘·솔은 그 계절 작물, 바우는 나무·돌·섬유를 부탁한다. 기를 작물이 없는 겨울에는 모두 재료를 부탁한다.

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
}
const MATERIALS := {&"wood": 10, &"stone": 8, &"fiber": 12}
const MATERIAL_REWARD := 250

var save_key := "requests"
var active: Array[Dictionary] = []
## 지금까지 들어준 부탁 수(업적·대사용)
var done_count := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)
	EventBus.day_started.connect(func(_d: int) -> void: on_new_day())


func reset() -> void:
	active.clear()
	done_count = 0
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
	changed.emit()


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
	var ask_wild := npc != &"bau" and not wild.is_empty() and _rng.randf() < (0.5 if options.is_empty() else 0.25)
	if ask_wild:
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
	return {"npc": npc, "item": item_id, "count": count, "reward": reward, "points": POINTS,
		"due": today + DAYS_TO_DO - 1, "line": line}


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
	return {"active": list, "done": done_count}


func from_dict(d: Dictionary) -> void:
	active.clear()
	for r: Dictionary in d.get("active", []):
		active.append({"npc": StringName(r["npc"]), "item": StringName(r["item"]), "count": int(r["count"]),
			"reward": int(r["reward"]), "points": int(r.get("points", POINTS)), "due": int(r["due"]), "line": int(r.get("line", 0))})
	done_count = int(d.get("done", 0))
	changed.emit()
