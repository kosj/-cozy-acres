extends Node
## 돈, 기력, 물뿌리개 물, 바우에게 손본 도구 단계. 저장 대상.

signal energy_changed(current: int, maximum: int)
signal water_changed(current: int, maximum: int)
signal tools_changed
## 바우가 물건을 만들어 줬다(Tutorial 새 소식)
signal crafted(id: StringName)

## 이 비율 아래로 떨어지면 알린다
const LOW_ENERGY := 0.2

## 바우(목수)가 손봐 주는 도구. 한 번 손보면 2단계, 한 번 더 손보면 3단계(UPGRADES_3)가 된다.
## reach: 겨눈 칸부터 같은 방향으로 몇 칸에 닿는지. half_energy: 잔해 치울 때 기력 절반. no_energy: 기력이 안 든다.
const UPGRADES := {
	&"hoe": {"cost": 600, "mat": &"wood", "count": 10, "reach": 3, "text": "한 번에 세 칸을 갈아요"},
	&"watering_can": {"cost": 800, "mat": &"stone", "count": 10, "reach": 3, "water": 2, "text": "세 칸에 물을 주고, 물을 두 배로 담아요"},
	&"axe": {"cost": 400, "mat": &"stone", "count": 6, "half_energy": true, "text": "나뭇가지를 치울 때 기력이 절반만 들어요"},
	&"pickaxe": {"cost": 400, "mat": &"wood", "count": 6, "half_energy": true, "text": "돌을 깰 때 기력이 절반만 들어요"},
}
## 두 번째 손보기(2단계 → 3단계). 여름 이후 쌓이는 돈을 쓸 곳.
const UPGRADES_3 := {
	&"hoe": {"cost": 3000, "mat": &"wood", "count": 20, "reach": 5, "text": "한 번에 다섯 칸을 갈아요"},
	&"watering_can": {"cost": 4000, "mat": &"stone", "count": 20, "reach": 5, "water": 3, "text": "다섯 칸에 물을 주고, 물을 세 배로 담아요"},
	&"axe": {"cost": 2000, "mat": &"stone", "count": 15, "half_energy": true, "no_energy": true, "text": "나뭇가지를 치울 때 기력이 들지 않아요"},
	&"pickaxe": {"cost": 2000, "mat": &"wood", "count": 15, "half_energy": true, "no_energy": true, "text": "돌을 깰 때 기력이 들지 않아요"},
}
## 도구 단계의 끝
const MAX_TOOL_LEVEL := 3

## 수치(시작 돈, 최대 기력, 물뿌리개 용량)는 Balance.data 에서 읽는다.

var save_key := "player"
## 윤슬의 잔치국수를 마지막으로 먹은 날(GameClock.total_days, 하루 한 그릇)
var noodle_day := -1
var money: int = 0
var energy: int = 0
var water: int = 0
## 최대값. Balance.data 를 따른다.
var max_energy: int:
	get: return Balance.data.max_energy
var max_water: int:
	get: return Balance.data.water_capacity * int(upgrade_spec(&"watering_can", tool_level(&"watering_can")).get("water", 1))
## 도구 id → 단계. 없으면 1.
var tool_levels: Dictionary = {}


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)
	money = Balance.data.start_money
	energy = max_energy
	water = max_water


func reset() -> void:
	tool_levels.clear()
	tools_changed.emit()
	money = Balance.data.start_money
	energy = max_energy
	water = max_water
	noodle_day = -1
	_emit_all()


func add_money(amount: int) -> void:
	money = maxi(money + amount, 0)
	EventBus.money_changed.emit(money)


func spend(amount: int) -> bool:
	if amount > money:
		return false
	add_money(-amount)
	return true


## 기력이 모자라면 false 를 돌려주고 깎지 않는다.
func use_energy(amount: int) -> bool:
	if energy < amount:
		return false
	var before := energy
	energy -= amount
	energy_changed.emit(energy, max_energy)
	# 기력이 20% 아래로 처음 떨어질 때 한 번 알린다(작물을 먹으면 찬다는 것도).
	var low := int(max_energy * LOW_ENERGY)
	if before > low and energy <= low:
		EventBus.toast.emit(tr("기력이 얼마 안 남았어요. 작물을 먹거나 일찍 쉬세요"))
		AudioDirector.play_ui("ui_notify")
	return true


func use_water() -> bool:
	if water <= 0:
		return false
	water -= 1
	water_changed.emit(water, max_water)
	return true


func refill_water() -> void:
	water = max_water
	water_changed.emit(water, max_water)


## 잠을 자고 일어날 때. 늦게 잘수록(24:00 이후) 기력이 덜 차고, 쓰러지면 절반만 찬다.
func rest(passed_out: bool, bed_minutes: int = 0) -> void:
	energy = Balance.data.energy_after_sleep(bed_minutes, passed_out)
	energy_changed.emit(energy, max_energy)


# ---------------------------------------------------------------- 먹기

## 이 물건을 먹으면 차는 기력. 0 이면 못 먹는다. 거둔 작물(비쌀수록 많이)과 요리만 먹을 수 있다.
static func eat_energy(item: ItemData) -> int:
	if item == null:
		return 0
	# 요리는 정해진 만큼 찬다(가마솥 요리, Cooking)
	if item.kind == ItemData.Kind.FOOD:
		return item.energy
	if item.kind != ItemData.Kind.PRODUCE:
		return 0
	# 물고기는 날로 먹지 않는다(팔거나 선물한다)
	if Fishing.FISH.has(item.id):
		return 0
	return clampi(roundi(12.0 + item.sell_price * 0.35), 15, 80)


## 가방 칸의 물건 하나를 먹는다. 먹었으면 true.
func eat(index: int) -> bool:
	var item := Inventory.item_at(index)
	var gain := eat_energy(item)
	if gain <= 0:
		return false
	if energy >= max_energy:
		EventBus.toast.emit(tr("배가 불러요. 기력이 가득해요"))
		return false
	Inventory.remove_at(index, 1)
	var before := energy
	energy = mini(max_energy, energy + gain)
	energy_changed.emit(energy, max_energy)
	AudioDirector.play_sfx("sfx_eat")
	EventBus.toast.emit(tr("%s을(를) 먹었어요. 기력 +%d") % [tr(item.display_name), energy - before])
	return true


# ---------------------------------------------------------------- 만들기(바우)

## 바우가 만들어 주는 물건: 값, 재료, 설명. 몇 개든 만들 수 있다.
const CRAFTS := {
	&"sprinkler": {"cost": 250, "items": {&"wood": 5, &"stone": 5}, "text": "밭에 놓으면 아침마다 둘레 네 칸에 물을 줘요"},
	&"wooden_geese": {"cost": 2000, "items": {&"wood": 30}, "text": "혼례 때 주고받는 나무 기러기 한 쌍. 사귀는 사람이 10하트가 되면 건네 청혼해요"},
	&"deco_lantern": {"cost": 900, "items": {&"wood": 8, &"fiber": 10}, "text": "마당에 세우는 청사초롱. 밤이면 은은하게 빛나요"},
	&"deco_scarecrow": {"cost": 700, "items": {&"wood": 10, &"fiber": 20}, "text": "밭가를 지키는 허수아비. 마당 꾸미기용이에요"},
	&"deco_cairn": {"cost": 600, "items": {&"stone": 30}, "text": "소원을 비는 돌탑. 마당 어디에든 놓아요"},
	&"deco_sotdae": {"cost": 1200, "items": {&"wood": 15}, "text": "오리 세 마리가 앉은 솟대. 집을 지켜 준대요"},
	&"deco_jangdok": {"cost": 1500, "items": {&"stone": 25}, "text": "옹기 셋을 올린 장독대"},
	&"deco_pyeongsang": {"cost": 1800, "items": {&"wood": 30}, "text": "여름밤에 쉬어 가는 평상(2×2칸)"},
}


func can_craft(id: StringName) -> bool:
	if not CRAFTS.has(id):
		return false
	var c: Dictionary = CRAFTS[id]
	if money < int(c["cost"]) or not Inventory.can_add(id, 1):
		return false
	for mat: StringName in c["items"]:
		if Inventory.count_of(mat) < int(c["items"][mat]):
			return false
	return true


func craft(id: StringName) -> bool:
	if not can_craft(id):
		return false
	var c: Dictionary = CRAFTS[id]
	for mat: StringName in c["items"]:
		Inventory.remove_item(mat, int(c["items"][mat]))
	add_money(-int(c["cost"]))
	Inventory.add_item(id, 1)
	crafted.emit(id)
	return true


# ---------------------------------------------------------------- 도구 손보기

func tool_level(id: StringName) -> int:
	return int(tool_levels.get(id, 1))


## 그 단계 도구의 성능(1단계면 빈 사전)
func upgrade_spec(id: StringName, level: int) -> Dictionary:
	match level:
		2:
			return UPGRADES.get(id, {})
		3:
			return UPGRADES_3.get(id, {})
	return {}


## 다음에 손볼 내용(다 손봤으면 빈 사전)
func next_upgrade(id: StringName) -> Dictionary:
	return upgrade_spec(id, tool_level(id) + 1)


## 이 도구가 한 번에 닿는 칸 수(겨눈 칸 포함).
func reach(id: StringName) -> int:
	return int(upgrade_spec(id, tool_level(id)).get("reach", 1))


func half_energy(id: StringName) -> bool:
	return upgrade_spec(id, tool_level(id)).get("half_energy", false)


func no_energy(id: StringName) -> bool:
	return upgrade_spec(id, tool_level(id)).get("no_energy", false)


## 다음 손보기 값. 바우와 10하트면 절반(혜택 tool_half_price).
func upgrade_cost(id: StringName) -> int:
	var cost := int(next_upgrade(id).get("cost", 0))
	return cost / 2 if Relationships.has_perk(&"tool_half_price") else cost


func can_upgrade(id: StringName) -> bool:
	var u := next_upgrade(id)
	if u.is_empty():
		return false
	return money >= upgrade_cost(id) and Inventory.count_of(u["mat"]) >= materials_needed(id)


## 손볼 때 낼 재료 수. 바우와 6하트가 되면 바우가 재료를 댄다(혜택 free_materials).
func materials_needed(id: StringName) -> int:
	if Relationships.has_perk(&"free_materials"):
		return 0
	return int(next_upgrade(id).get("count", 0))


func upgrade_tool(id: StringName) -> bool:
	if not can_upgrade(id):
		return false
	var u := next_upgrade(id)
	if materials_needed(id) > 0:
		Inventory.remove_item(u["mat"], materials_needed(id))
	add_money(-upgrade_cost(id))
	tool_levels[id] = tool_level(id) + 1
	if id == &"watering_can":
		water = max_water
	tools_changed.emit()
	_emit_all()
	return true


func to_dict() -> Dictionary:
	var levels := {}
	for id: StringName in tool_levels:
		levels[String(id)] = tool_levels[id]
	return {"money": money, "energy": energy, "water": water, "tools": levels, "noodle_day": noodle_day}


func from_dict(d: Dictionary) -> void:
	tool_levels.clear()
	var levels: Dictionary = d.get("tools", {})
	for id: String in levels:
		tool_levels[StringName(id)] = int(levels[id])
	tools_changed.emit()
	money = int(d.get("money", Balance.data.start_money))
	energy = int(d.get("energy", max_energy))
	water = int(d.get("water", max_water))
	noodle_day = int(d.get("noodle_day", -1))
	_emit_all()


func _emit_all() -> void:
	EventBus.money_changed.emit(money)
	energy_changed.emit(energy, max_energy)
	water_changed.emit(water, max_water)
