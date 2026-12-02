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


func interact(_player: Node3D) -> void:
	var item := Inventory.selected_item()
	if item == null:
		EventBus.toast.emit(tr("출하할 물건을 손에 드세요"))
		return
	if item.sell_price <= 0 or item.kind == ItemData.Kind.TOOL:
		EventBus.toast.emit(tr("%s은(는) 출하할 수 없습니다") % tr(item.display_name))
		AudioDirector.play_ui("ui_error")
		return
	var stack := Inventory.take_stack(Inventory.selected)
	contents.append({"id": stack["id"], "count": int(stack["count"])})
	EventBus.toast.emit(tr("%s %d개를 출하 상자에 넣었습니다") % [tr(item.display_name), stack["count"]])
	AudioDirector.play_sfx("sfx_shipping_bin")
	EventBus.item_shipped.emit(stack["id"], int(stack["count"]))


## 하루가 끝날 때 부른다. 판매 내역을 돌려주고 상자를 비운다. 돈은 부른 쪽에서 더한다.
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
