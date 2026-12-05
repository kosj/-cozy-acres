extends Node
## 바우(목수)에게 맡겨 짓는 건물. 지금은 온실 하나.
##   - 돈과 재료를 내고 맡기면 DAYS 밤이 지난 아침에 다 지어진다(그동안 "짓는 중").
##   - 온실: 농장 북쪽 낡은 온실 터에 다시 세운다. 안의 밭은 계절과 상관없이 심을 수 있고 시들지 않으며 비를 맞지 않는다.
##     겨울에는 잡화점이 온실에 심을 씨앗을 판다(ItemDB.greenhouse_seeds).
## 저장 대상.

signal changed

const GREENHOUSE := &"greenhouse"
## 건물: 값, 재료, 짓는 데 걸리는 밤 수, 설명(한국어, 보일 때 tr)
const LIST := {
	&"greenhouse": {"cost": 15000, "items": {&"wood": 40, &"stone": 30}, "days": 2, "name": "온실",
		"text": "농장의 낡은 온실을 다시 세워요. 안에서는 계절과 상관없이 심을 수 있고, 겨울에도 작물이 자라요"},
}

var save_key := "buildings"
## 다 지은 건물 id -> true
var built: Dictionary = {}
## 짓는 중인 건물 id -> 남은 밤 수
var pending: Dictionary = {}


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)
	EventBus.day_started.connect(func(_d: int) -> void: _advance())


func reset() -> void:
	built.clear()
	pending.clear()
	changed.emit()


func is_built(id: StringName) -> bool:
	return built.has(id)


func is_pending(id: StringName) -> bool:
	return pending.has(id)


func days_left(id: StringName) -> int:
	return int(pending.get(id, 0))


func can_order(id: StringName) -> bool:
	if not LIST.has(id) or is_built(id) or is_pending(id):
		return false
	var b: Dictionary = LIST[id]
	if PlayerState.money < int(b["cost"]):
		return false
	for mat: StringName in b["items"]:
		if Inventory.count_of(mat) < int(b["items"][mat]):
			return false
	return true


## 돈과 재료를 내고 맡긴다.
func order(id: StringName) -> bool:
	if not can_order(id):
		return false
	var b: Dictionary = LIST[id]
	for mat: StringName in b["items"]:
		Inventory.remove_item(mat, int(b["items"][mat]))
	PlayerState.add_money(-int(b["cost"]))
	pending[id] = int(b["days"])
	changed.emit()
	return true


## 아침: 짓는 중인 건물의 남은 밤을 줄이고, 다 지으면 알린다.
func _advance() -> void:
	var finished: Array[StringName] = []
	for id: StringName in pending.keys():
		pending[id] = int(pending[id]) - 1
		if int(pending[id]) <= 0:
			pending.erase(id)
			built[id] = true
			finished.append(id)
	if finished.is_empty() and pending.is_empty():
		return
	changed.emit()
	for id in finished:
		EventBus.toast.emit(tr("바우가 %s을(를) 다 지었어요!") % tr(LIST[id]["name"]))


## 개발·검사용: 바로 짓는다.
func debug_build(id: StringName) -> void:
	pending.erase(id)
	built[id] = true
	changed.emit()


func to_dict() -> Dictionary:
	var b := []
	for id: StringName in built:
		b.append(String(id))
	var p := {}
	for id: StringName in pending:
		p[String(id)] = pending[id]
	return {"built": b, "pending": p}


func from_dict(d: Dictionary) -> void:
	built.clear()
	pending.clear()
	for id in d.get("built", []):
		built[StringName(id)] = true
	var p: Dictionary = d.get("pending", {})
	for id: String in p:
		pending[StringName(id)] = int(p[id])
	changed.emit()
