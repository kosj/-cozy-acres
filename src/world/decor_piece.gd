class_name DecorPiece
extends Interactable
## 농장 마당에 놓인 꾸미기 물건 하나(Decorations). 다가가 행동하면 돌리거나 가방으로 되찾는다.
## 모델은 차지하는 칸(footprint)에 맞게 크기를 맞춘다. 청사초롱은 밤에 빛난다.

var anchor := Vector2i.ZERO
var item_id: StringName
var rot := 0
var grid: FarmGrid
var _spins: Array[Node3D] = []


func setup(a: Vector2i, id: StringName, r: int, g: FarmGrid) -> void:
	anchor = a
	item_id = id
	rot = r
	grid = g


func _ready() -> void:
	super._ready()
	var it := ItemDB.item(item_id)
	prompt = it.display_name if it else "꾸미기"
	var cells := Decorations.cells_of(anchor, item_id, rot)
	var size := Vector2(1, 1)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in cells:
		lo = Vector2(minf(lo.x, c.x), minf(lo.y, c.y))
		hi = Vector2(maxf(hi.x, c.x + 1), maxf(hi.y, c.y + 1))
	size = hi - lo
	position = Vector3((lo.x + hi.x) * 0.5, 0.0, (lo.y + hi.y) * 0.5)
	radius = maxf(size.x, size.y) * 0.5 + 0.2
	var model: Node3D = null
	if it and it.model_path != "" and ResourceLoader.exists(it.model_path):
		model = (ResKeep.load_kept(it.model_path) as PackedScene).instantiate()
	else:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(size.x * 0.8, 0.8, size.y * 0.8)
		mi.mesh = b
		mi.position.y = 0.4
		model = mi
	var holder := Node3D.new()
	holder.rotation_degrees.y = -90.0 * rot
	holder.add_child(model)
	add_child(holder)
	_fit(holder, model, size)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x * 0.85, 1.2, size.y * 0.85)
	shape.shape = box
	shape.position.y = 0.6
	body.add_child(shape)
	add_child(body)
	if item_id == &"deco_lantern":
		add_child(LampGlow.new(1.35, 0.8, 3.4))
	elif item_id == &"deco_stonelamp":
		add_child(LampGlow.new(0.92, 0.75, 3.2))
	# 바람개비처럼 도는 조각("Spin…" 노드)
	for n in model.find_children("Spin*", "MeshInstance3D", true, false):
		_spins.append(n as Node3D)
	set_process(not _spins.is_empty())


## 바람은 셌다 약했다 한다. 비 오는 날은 더 빨리 돈다.
func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var gust := 2.2 + sin(t * 0.5 + position.x) * 1.4 + sin(t * 1.3 + position.z) * 0.6
	if World.is_raining():
		gust *= 1.7
	for i in _spins.size():
		_spins[i].rotate_object_local(Vector3.BACK, -delta * gust * (1.0 + i * 0.22))


## 모델의 가로·세로가 칸 크기 안에 들도록 같은 비율로 줄인다(키는 같이 준다).
func _fit(holder: Node3D, model: Node3D, size: Vector2) -> void:
	var aabb := _aabb(model)
	if aabb.size.x <= 0.0 or aabb.size.z <= 0.0:
		return
	var w := aabb.size.x
	var d := aabb.size.z
	if rot % 2 == 1:
		var t := w
		w = d
		d = t
	var s := minf(size.x * 0.96 / w, size.y * 0.96 / d)
	s = minf(s, 1.0)
	holder.scale = Vector3.ONE * s
	# 바닥 가운데 맞추기
	var center := aabb.get_center()
	model.position -= Vector3(center.x, aabb.position.y, center.z)


static func _aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var xf := (n as Node3D).global_transform.affine_inverse() * m.global_transform if n.is_inside_tree() else m.transform
		var b := xf * m.get_aabb()
		out = b if first else out.merge(b)
		first = false
	if n is MeshInstance3D:
		var b2 := (n as MeshInstance3D).get_aabb()
		out = b2 if first else out.merge(b2)
	return out


func get_prompt(_player: Node3D) -> String:
	return tr(prompt)


func interact(_player: Node3D) -> void:
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs == null:
		return
	var it := ItemDB.item(item_id)
	var pick: int = await dialogs.pick(tr(it.display_name) if it else "", PackedStringArray([tr("돌리기"), tr("가방에 넣기")]))
	match pick:
		0:
			if Decorations.rotate(anchor, grid):
				AudioDirector.play_sfx("sfx_item_drop", -4.0)
			else:
				EventBus.toast.emit(tr("그쪽으로는 돌릴 자리가 없어요"))
				AudioDirector.play_ui("ui_error")
		1:
			if Decorations.take(anchor) == &"":
				EventBus.toast.emit(tr("가방이 가득해요"))
				AudioDirector.play_ui("ui_error")
			else:
				AudioDirector.play_sfx("sfx_item_pickup")
