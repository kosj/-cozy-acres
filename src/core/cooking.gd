extends Node
## 요리. 집 옆 가마솥(아궁이)에서 아는 요리법으로 음식을 만든다.
##   - 요리법은 편지로 배운다: 윤슬과 처음 만난 다음 날 감자전, 윤슬 2·4·6·8하트, 다른 주민 4하트(LEARN).
##   - 음식(ItemData.Kind.FOOD)은 먹으면 기력이 많이 차고(item.energy), 재료보다 비싸게 팔리며, 주민이 좋아하는 선물이 된다.
##   - 한 번 만드는 데 기력은 들지 않고 게임 시간 30분이 흐른다.
## 저장 대상.

signal changed

## 요리법: 이름은 음식 아이템의 display_name, 재료 {아이템: 개수}
const RECIPES := {
	&"potato_pancake": {&"potato": 2},
	&"grilled_corn": {&"corn": 2},
	&"braised_carp": {&"crucian_carp": 2, &"garlic": 1},
	&"fish_stew": {&"catfish": 1, &"turnip": 1, &"garlic": 1},
	&"bibimbap": {&"wild_chive": 1, &"carrot": 1, &"shiitake": 1},
	&"watermelon_punch": {&"watermelon": 1, &"wild_raspberry": 1},
	&"roasted_chestnuts": {&"chestnut": 3, &"wood": 1},
	&"pumpkin_porridge": {&"pumpkin": 1},
	&"roasted_sweet_potato": {&"sweet_potato": 1, &"wood": 1},
	&"fried_smelt": {&"smelt": 3},
}
## 요리법을 배우는 때: 주민 → [[하트, 요리법], …]. 하트 0 은 처음 만난 다음 날.
const LEARN := {
	&"yunseul": [[0, &"potato_pancake"], [2, &"grilled_corn"], [4, &"braised_carp"], [6, &"fish_stew"], [8, &"bibimbap"]],
	&"hanul": [[4, &"watermelon_punch"]],
	&"bau": [[4, &"roasted_chestnuts"]],
	&"sol": [[4, &"pumpkin_porridge"]],
	&"mira": [[4, &"roasted_sweet_potato"]],
	&"dodam": [[4, &"fried_smelt"]],
}
const COOK_MINUTES := 30

var save_key := "cooking"
var known: Dictionary = {}  # 요리법 id -> true
var cooked: Dictionary = {}  # 요리법 id -> 만든 수


func _ready() -> void:
	add_to_group(&"saveable")
	Relationships.changed.connect(func(id: StringName, _p: int) -> void: _check_learn(id))
	EventBus.day_started.connect(func(_d: int) -> void:
		for id: StringName in LEARN:
			_check_learn(id))


func name_of(recipe: StringName) -> String:
	var it := ItemDB.item(recipe)
	return tr(it.display_name) if it else String(recipe)


func knows(recipe: StringName) -> bool:
	return known.has(recipe)


## 요리법을 배운다. 처음이면 true.
func learn(recipe: StringName) -> bool:
	if known.has(recipe) or not RECIPES.has(recipe):
		return false
	known[recipe] = true
	changed.emit()
	return true


func can_cook(recipe: StringName) -> bool:
	if not knows(recipe):
		return false
	var need: Dictionary = RECIPES[recipe]
	for id: StringName in need:
		if Inventory.count_of(id) < int(need[id]):
			return false
	return Inventory.can_add(recipe, 1)


## 만든다. 재료를 쓰고 음식을 가방에 넣고 시간이 흐른다. 만들었으면 true.
## 윤슬 비법 혜택으로 하나 더 만들어질 확률
const EXTRA_CHANCE := 0.25
## 방금 요리에서 하나 더 만들어졌는지(알림용)
var last_extra := false


func cook(recipe: StringName) -> bool:
	if not can_cook(recipe):
		return false
	var need: Dictionary = RECIPES[recipe]
	for id: StringName in need:
		Inventory.remove_item(id, int(need[id]))
	# 윤슬 10하트 혜택: 네 번에 한 번꼴로 하나 더
	last_extra = Relationships.has_perk(&"cook_extra") and randf() < EXTRA_CHANCE
	Inventory.add_item(recipe, 2 if last_extra else 1)
	cooked[recipe] = int(cooked.get(recipe, 0)) + 1
	GameClock.minutes = mini(GameClock.minutes + COOK_MINUTES, GameClock.DAY_END_MINUTES - 1)
	changed.emit()
	return true


func kinds_cooked() -> int:
	return cooked.size()


## 하트가 오르면 그 주민이 요리법 편지를 부친다(다음 날 아침 도착).
func _check_learn(id: StringName) -> void:
	if not LEARN.has(id) or not Relationships.has_met(id):
		return
	for pair: Array in LEARN[id]:
		var h: int = pair[0]
		var recipe: StringName = pair[1]
		if known.has(recipe) or Relationships.hearts(id) < h:
			continue
		Mail.send(StringName("recipe_%s" % recipe), 1, [String(id)], {"recipe": recipe})


func reset() -> void:
	known.clear()
	cooked.clear()
	changed.emit()


func to_dict() -> Dictionary:
	var k := []
	for r: StringName in known:
		k.append(String(r))
	var c := {}
	for r: StringName in cooked:
		c[String(r)] = int(cooked[r])
	return {"known": k, "cooked": c}


func from_dict(d: Dictionary) -> void:
	reset()
	for r: String in d.get("known", []):
		known[StringName(r)] = true
	var c: Dictionary = d.get("cooked", {})
	for r: String in c:
		cooked[StringName(r)] = int(c[r])
	changed.emit()
