extends Interactable
## 출하 상자. 손에 든 칸을 통째로 넣으면 다음 날 아침 돈으로 바뀐다.
## 저장 대상(아직 정산되지 않은 물건).

var save_key := "shipping_bin"
var contents: Array[Dictionary] = []  # {"id": StringName, "count": int}


func _ready() -> void:
	super._ready()
	add_to_group(SaveGame.SAVEABLE_GROUP)
	prompt = "출하 상자"
	SaveGame.claim(self)


## 들고 있는 물건이 팔 수 있는 것이면 바로 넣고, 아니면 가방을 열어 고르게 한다.
func interact(_player: Node3D) -> void:
	var item := Inventory.selected_item()
	if item != null and item.sell_price > 0 and item.kind != ItemData.Kind.TOOL:
		ship_slot(Inventory.selected)
		return
	if Inventory.sellable_slots().is_empty():
		EventBus.toast.emit(tr("가방에 출하할 물건이 없어요"))
		AudioDirector.play_ui("ui_error")
		return
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs:
		dialogs.call("open_bag", self)


## 가방 칸 하나를 통째로 넣는다. 넣었으면 true.
func ship_slot(index: int) -> bool:
	var item := Inventory.item_at(index)
	if item == null:
		return false
	if item.sell_price <= 0 or item.kind == ItemData.Kind.TOOL:
		EventBus.toast.emit(tr("%s은(는) 출하할 수 없습니다") % tr(item.display_name))
		AudioDirector.play_ui("ui_error")
		return false
	var stack := Inventory.take_stack(index)
	contents.append({"id": stack["id"], "count": int(stack["count"])})
	EventBus.toast.emit(tr("%s %d개를 출하 상자에 넣었습니다") % [tr(item.display_name), stack["count"]])
	AudioDirector.play_sfx("sfx_shipping_bin")
	EventBus.item_shipped.emit(stack["id"], int(stack["count"]))
	return true


## 오늘 넣은 물건 값의 합(내일 아침에 받을 돈).
func pending_total() -> int:
	var total := 0
	for e in contents:
		var data := ItemDB.item(e["id"])
		if data:
			total += data.sell_price * int(e["count"])
	return total


func settle() -> Dictionary:
	var merged := {}
	for e in contents:
		merged[e["id"]] = merged.get(e["id"], 0) + e["count"]
	var lines: Array[Dictionary] = []
	var total := 0
	for id: StringName in merged:
		var data := ItemDB.item(id)
		var count: int = merged[id]
		lines.append({"name": data.display_name, "count": count, "price": data.sell_price, "subtotal": data.sell_price * count})
		total += data.sell_price * count
	contents.clear()
	return {"lines": lines, "total": total}


func to_dict() -> Dictionary:
	var out := []
	for e in contents:
		out.append({"id": String(e["id"]), "count": e["count"]})
	return {"contents": out}


func from_dict(d: Dictionary) -> void:
	contents.clear()
	for e: Dictionary in d.get("contents", []):
		contents.append({"id": StringName(e["id"]), "count": int(e["count"])})
