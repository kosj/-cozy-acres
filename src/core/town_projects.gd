extends Node
## 마을 가꾸기. 이장 솔에게 돈과 재료를 조금씩 맡겨 마을을 고친다. 다 모이면 그 다음 날 아침 마을 모습이 바뀐다.
## 후반에 쌓이는 돈을 쓸 곳이자, 마을이 나와 함께 자라는 느낌을 주는 목표다.
##   - 꽃밭과 청사초롱: 광장 둘레에 꽃 화단과 등불(밤에 켜짐)
##   - 마을 어귀 솟대: 북쪽 길 들머리에 솟대와 장독대
##   - 정자: 광장 남동쪽에 정자. 주민들이 오후에 쉬러 온다
## 다 지으면 모든 주민 호감도가 조금 오르고 솔이 편지를 보낸다.
## 저장 대상.

signal changed

const LIST := {
	&"flowers": {"name": "광장 꽃밭과 청사초롱", "money": 12000, "items": {&"wood": 40, &"fiber": 30},
		"text": "광장 둘레에 꽃 화단을 놓고 밤에 켜지는 청사초롱을 달아요"},
	&"gate": {"name": "마을 어귀 솟대", "money": 20000, "items": {&"wood": 50, &"stone": 60},
		"text": "북쪽 길 들머리에 솟대를 세우고 장독대를 놓아 마을을 지켜요"},
	&"pavilion": {"name": "느티나무 정자", "money": 35000, "items": {&"wood": 100, &"stone": 80},
		"text": "광장 남동쪽에 정자를 지어요. 주민들이 오후에 쉬러 와요"},
}
const ORDER: Array[StringName] = [&"flowers", &"gate", &"pavilion"]
const THANKS_POINTS := 100
## 이장 솔이 마을 가꾸기를 부탁하는 날(총 날짜, 0부터). 1년차 봄 22일.
const UNLOCK_DAY := 21

var save_key := "town_projects"
## 맡긴 것: id -> {"money": n, "items": {item: n}}
var given: Dictionary = {}
## 다 모인 날(총 날짜). 그 다음 날부터 마을에 보인다.
var finished: Dictionary = {}


func _ready() -> void:
	add_to_group(&"saveable")


func name_of(id: StringName) -> String:
	return tr(LIST[id]["name"])


## 솔에게 마을 가꾸기를 맡길 수 있는지(넷째 주부터)
func unlocked() -> bool:
	return GameClock.total_days() >= UNLOCK_DAY


## 지금 맡길 수 있는 가꾸기(차례대로 하나씩). 다 지었으면 &"".
func current() -> StringName:
	for id in ORDER:
		if not finished.has(id):
			return id
	return &""


func is_built(id: StringName) -> bool:
	return finished.has(id) and int(finished[id]) < GameClock.total_days()


func built_count() -> int:
	var n := 0
	for id in ORDER:
		if is_built(id):
			n += 1
	return n


func money_left(id: StringName) -> int:
	return int(LIST[id]["money"]) - int(given.get(id, {}).get("money", 0))


func items_left(id: StringName, item: StringName) -> int:
	return int(LIST[id]["items"].get(item, 0)) - int(given.get(id, {}).get("items", {}).get(item, 0))


## 돈을 맡긴다(가진 만큼, 남은 만큼까지). 맡긴 돈.
func give_money(id: StringName, amount: int) -> int:
	var n := mini(amount, mini(money_left(id), PlayerState.money))
	if n <= 0:
		return 0
	PlayerState.spend(n)
	_entry(id)["money"] = int(_entry(id).get("money", 0)) + n
	_check_done(id)
	changed.emit()
	return n


## 가방의 재료를 맡긴다(남은 만큼까지). 맡긴 개수 합.
func give_items(id: StringName) -> int:
	var total := 0
	for item: StringName in LIST[id]["items"]:
		var n := mini(items_left(id, item), Inventory.count_of(item))
		if n <= 0:
			continue
		Inventory.remove_item(item, n)
		var items: Dictionary = _entry(id).get("items", {})
		items[item] = int(items.get(item, 0)) + n
		_entry(id)["items"] = items
		total += n
	_check_done(id)
	changed.emit()
	return total


func is_funded(id: StringName) -> bool:
	if money_left(id) > 0:
		return false
	for item: StringName in LIST[id]["items"]:
		if items_left(id, item) > 0:
			return false
	return true


func _entry(id: StringName) -> Dictionary:
	if not given.has(id):
		given[id] = {"money": 0, "items": {}}
	return given[id]


func _check_done(id: StringName) -> void:
	if finished.has(id) or not is_funded(id):
		return
	finished[id] = GameClock.total_days()
	for npc: StringName in Relationships.npcs:
		if Relationships.has_met(npc):
			Relationships.add_points(npc, THANKS_POINTS)
	Mail.send(StringName("project_%s" % id), 1)
	EventBus.toast.emit(tr("%s 준비가 다 됐어요! 내일 아침이면 마을이 바뀌어 있을 거예요") % name_of(id))


func reset() -> void:
	given.clear()
	finished.clear()
	changed.emit()


func to_dict() -> Dictionary:
	var g := {}
	for id: StringName in given:
		var items := {}
		for k in given[id].get("items", {}):
			items[String(k)] = int(given[id]["items"][k])
		g[String(id)] = {"money": int(given[id].get("money", 0)), "items": items}
	var f := {}
	for id: StringName in finished:
		f[String(id)] = int(finished[id])
	return {"given": g, "finished": f}


func from_dict(d: Dictionary) -> void:
	reset()
	var g: Dictionary = d.get("given", {})
	for k: String in g:
		var items := {}
		for i in g[k].get("items", {}):
			items[StringName(i)] = int(g[k]["items"][i])
		given[StringName(k)] = {"money": int(g[k].get("money", 0)), "items": items}
	var f: Dictionary = d.get("finished", {})
	for k: String in f:
		finished[StringName(k)] = int(f[k])
	changed.emit()
