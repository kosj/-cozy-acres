extends Interactable
## 집 앞 보관 상자: 36칸. 말을 걸면 상자와 가방이 함께 뜨고, 칸을 누르면 그 칸이 통째로 건너간다.
## 저장 대상(농장 씬에 있으므로 장소를 떠날 때 SaveGame.stash 로 맡겨 둔다).

const SIZE := 36
const MODEL := "res://assets/models/props/prop_storage_chest.glb"

var save_key := "storage_chest"
var slots: Array[Dictionary] = []


func _ready() -> void:
	super._ready()
	add_to_group(SaveGame.SAVEABLE_GROUP)
	prompt = "보관 상자"
	slots.resize(SIZE)
	for i in SIZE:
		slots[i] = {}
	_build_visual()
	SaveGame.claim(self)


func _build_visual() -> void:
	if ResourceLoader.exists(MODEL):
		add_child((ResKeep.load_kept(MODEL) as PackedScene).instantiate())
		return
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 0.6, 0.6)
	mi.mesh = box
	mi.position.y = 0.3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.42, 0.24)
	mi.material_override = mat
	add_child(mi)


func _process(_delta: float) -> void:
	if Hints.shown.has(&"chest") or Engine.get_process_frames() % 30 != 0:
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	# 아침에 깨는 문 앞(약 2.8m)에서는 뜨지 않도록 바짝 다가왔을 때만
	if player and player.global_position.distance_to(global_position) < 1.7:
		Hints.show(&"chest")


func interact(_player: Node3D) -> void:
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs:
		AudioDirector.play_sfx("sfx_chest_open")
		dialogs.call("open_chest", self)


func item_at(i: int) -> ItemData:
	return null if slots[i].is_empty() else ItemDB.item(slots[i]["id"])


func count_at(i: int) -> int:
	return 0 if slots[i].is_empty() else int(slots[i]["count"])


## 넣고 남은 개수를 돌려준다(같은 물건 칸부터 채우고 빈칸에 넣는다).
func add(id: StringName, count: int) -> int:
	var data := ItemDB.item(id)
	if data == null:
		return count
	var left := count
	if data.is_stackable():
		for s in slots:
			if left == 0:
				break
			if not s.is_empty() and s["id"] == id and int(s["count"]) < data.stack_max:
				var take := mini(left, data.stack_max - int(s["count"]))
				s["count"] = int(s["count"]) + take
				left -= take
	for i in SIZE:
		if left == 0:
			break
		if slots[i].is_empty():
			var take := mini(left, data.stack_max if data.is_stackable() else 1)
			slots[i] = {"id": id, "count": take}
			left -= take
	return left


## 가방 칸 하나를 통째로 상자에 넣는다. 다 못 넣으면 남은 만큼 가방에 그대로 둔다.
func put_from_bag(index: int) -> bool:
	var it := Inventory.item_at(index)
	if it == null:
		return false
	var count := Inventory.count_at(index)
	var left := add(it.id, count)
	if left == count:
		EventBus.toast.emit(tr("상자가 가득 찼어요"))
		return false
	Inventory.remove_at(index, count - left)
	return true


## 상자 칸 하나를 통째로 가방으로 꺼낸다.
func take_to_bag(i: int) -> bool:
	if slots[i].is_empty():
		return false
	var id: StringName = slots[i]["id"]
	var count := int(slots[i]["count"])
	var left := Inventory.add_item(id, count)
	if left == count:
		EventBus.toast.emit(tr("가방이 가득 찼습니다"))
		return false
	slots[i] = {} if left == 0 else {"id": id, "count": left}
	return true


## 가방에서 상자에 이미 있는 물건과 같은 것을 모두 넣는다(도구는 빼고).
func put_matching() -> int:
	var moved := 0
	for i in Inventory.SIZE:
		var it := Inventory.item_at(i)
		if it == null or it.kind == ItemData.Kind.TOOL:
			continue
		if slots.any(func(s: Dictionary) -> bool: return not s.is_empty() and s["id"] == it.id):
			if put_from_bag(i):
				moved += 1
	return moved


func to_dict() -> Dictionary:
	var out := []
	for s in slots:
		out.append({} if s.is_empty() else {"id": String(s["id"]), "count": int(s["count"])})
	return {"slots": out}


func from_dict(d: Dictionary) -> void:
	var src: Array = d.get("slots", [])
	for i in SIZE:
		var s: Dictionary = src[i] if i < src.size() else {}
		slots[i] = {} if s.is_empty() else {"id": StringName(s["id"]), "count": int(s["count"])}
