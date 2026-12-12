extends Node
## 가방. 24칸이고 앞의 8칸이 핫바다. 칸마다 {"id": StringName, "count": int} 또는 빈 Dictionary.
## 저장 대상.

signal changed

const SIZE := 24
const HOTBAR_SIZE := 8
## 처음 드는 도구. 씨앗은 Balance.data.start_seeds 에서 더한다.
const START_TOOLS := [&"hoe", &"watering_can", &"axe", &"pickaxe"]

var save_key := "inventory"
var slots: Array[Dictionary] = []
var selected: int = 0


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)
	reset()


func reset() -> void:
	slots.clear()
	for i in SIZE:
		slots.append({})
	for id: StringName in START_TOOLS:
		add_item(id, 1)
	var seeds: Dictionary = Balance.data.start_seeds
	for id: StringName in seeds:
		add_item(id, int(seeds[id]))
	selected = 0
	changed.emit()


func selected_item() -> ItemData:
	return item_at(selected)


func item_at(index: int) -> ItemData:
	if index < 0 or index >= slots.size() or slots[index].is_empty():
		return null
	return ItemDB.item(slots[index]["id"])


func count_at(index: int) -> int:
	return 0 if slots[index].is_empty() else int(slots[index]["count"])


func select(index: int) -> void:
	selected = clampi(index, 0, HOTBAR_SIZE - 1)
	EventBus.hotbar_selected.emit(selected)
	changed.emit()


func select_next() -> void:
	select((selected + 1) % HOTBAR_SIZE)


func select_prev() -> void:
	select((selected + HOTBAR_SIZE - 1) % HOTBAR_SIZE)


func count_of(id: StringName) -> int:
	var n := 0
	for s in slots:
		if not s.is_empty() and s["id"] == id:
			n += int(s["count"])
	return n


## count 개를 모두 넣을 자리가 있는지.
func can_add(id: StringName, count: int = 1) -> bool:
	var data := ItemDB.item(id)
	if data == null:
		return false
	var room := 0
	for s in slots:
		if s.is_empty():
			room += data.stack_max if data.is_stackable() else 1
		elif data.is_stackable() and s["id"] == id:
			room += data.stack_max - int(s["count"])
		if room >= count:
			return true
	return false


## 넣지 못하고 남은 개수를 돌려준다(0이면 전부 들어감).
func add_item(id: StringName, count: int = 1) -> int:
	var data := ItemDB.item(id)
	if data == null:
		push_warning("모르는 아이템: %s" % id)
		return count
	var left := count
	if data.is_stackable():
		for s in slots:
			if left == 0:
				break
			if not s.is_empty() and s["id"] == id and s["count"] < data.stack_max:
				var take := mini(left, data.stack_max - int(s["count"]))
				s["count"] += take
				left -= take
	for i in _empty_order(data):
		if left == 0:
			break
		if slots[i].is_empty():
			var take := mini(left, data.stack_max if data.is_stackable() else 1)
			slots[i] = {"id": id, "count": take}
			left -= take
	if left < count:
		EventBus.item_added.emit(id, count - left)
		changed.emit()
	return left


## 빈 칸을 채울 순서. 재료(나무·돌·풀섬유·솔방울)는 손에 들 일이 없으니 가방 칸부터 채워
## 핫바를 씨앗·도구·작물에 남긴다(첫날 장 본 씨앗이 가방으로 밀려 들어가던 것을 막는다).
func _empty_order(data: ItemData) -> Array:
	if data.kind == ItemData.Kind.MATERIAL:
		return range(HOTBAR_SIZE, SIZE) + range(HOTBAR_SIZE)
	return range(SIZE)


func remove_at(index: int, count: int = 1) -> void:
	if slots[index].is_empty():
		return
	var id: StringName = slots[index]["id"]
	slots[index]["count"] -= count
	if slots[index]["count"] <= 0:
		slots[index] = {}
	EventBus.item_removed.emit(id, count)
	changed.emit()


## id 아이템을 count 개 뺀다(여러 칸에 걸쳐도 된다). 모자라면 아무것도 빼지 않고 false.
func remove_item(id: StringName, count: int) -> bool:
	if count_of(id) < count:
		return false
	var left := count
	for i in slots.size():
		if left == 0:
			break
		if not slots[i].is_empty() and slots[i]["id"] == id:
			var take := mini(left, int(slots[i]["count"]))
			remove_at(i, take)
			left -= take
	return true


## 한 칸을 통째로 꺼낸다(출하할 때).
## 두 칸을 맞바꾼다. 같은 물건이고 쌓이면 b 칸에 합친다(넘치는 만큼 a 에 남는다).
func swap(a: int, b: int) -> void:
	if a == b or a < 0 or b < 0 or a >= SIZE or b >= SIZE:
		return
	var sa: Dictionary = slots[a]
	var sb: Dictionary = slots[b]
	if not sa.is_empty() and not sb.is_empty() and sa["id"] == sb["id"]:
		var data := ItemDB.item(sa["id"])
		if data and data.is_stackable():
			var take := mini(int(sa["count"]), data.stack_max - int(sb["count"]))
			sb["count"] += take
			sa["count"] -= take
			if sa["count"] <= 0:
				slots[a] = {}
			changed.emit()
			return
	slots[a] = sb
	slots[b] = sa
	changed.emit()


## 가방 전체에서 출하할 수 있는 물건이 든 칸 번호들.
func sellable_slots() -> Array[int]:
	var out: Array[int] = []
	for i in SIZE:
		var it := item_at(i)
		if it and it.sell_price > 0 and it.kind != ItemData.Kind.TOOL:
			out.append(i)
	return out


func take_stack(index: int) -> Dictionary:
	var s := slots[index].duplicate()
	if not s.is_empty():
		slots[index] = {}
		EventBus.item_removed.emit(s["id"], s["count"])
		changed.emit()
	return s


func to_dict() -> Dictionary:
	var out := []
	for s in slots:
		out.append({} if s.is_empty() else {"id": String(s["id"]), "count": s["count"]})
	return {"slots": out, "selected": selected}


func from_dict(d: Dictionary) -> void:
	slots.clear()
	for s: Dictionary in d.get("slots", []):
		slots.append({} if s.is_empty() else {"id": StringName(s["id"]), "count": int(s["count"])})
	while slots.size() < SIZE:
		slots.append({})
	selected = int(d.get("selected", 0))
	changed.emit()
