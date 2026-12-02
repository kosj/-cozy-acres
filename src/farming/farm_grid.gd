class_name FarmGrid
extends Node3D
## 농사 땅. 칸(1m)마다 상태를 들고 있고, 갈린 흙·작물·잔해의 모습을 만든다.
##
## 칸 상태: {"tilled": bool, "watered": bool, "crop": StringName, "age": int}
##   age = 물을 받고 지난 밤의 수. CropData.stage_days 합을 채우면 수확할 수 있다.
## 잔해: 돌(곡괭이), 나뭇가지(도끼), 잡초(아무 도구나 손).
## 저장 대상.

signal cell_changed(cell: Vector2i)

## 농사지을 수 있는 칸 범위 (x, z).
@export var area := Rect2i(0, 0, 16, 12)
@export var initial_debris := 30
@export var weeds_per_night := 1
@export var debris_seed := 20261202

const DEBRIS := {
	&"stone": {"tool": ItemData.Tool.PICKAXE, "drop": &"stone", "energy": 3, "name": "돌"},
	&"twig": {"tool": ItemData.Tool.AXE, "drop": &"wood", "energy": 3, "name": "나뭇가지"},
	&"weed": {"tool": ItemData.Tool.NONE, "drop": &"fiber", "energy": 1, "name": "잡초"},
}
const TOOL_ENERGY := 2

const SOIL_SHADER := preload("res://assets/shaders/tilled_soil.gdshader")
## 모든 작물이 같이 쓰는 성장 단계 모습: 새싹(0단계)과 어린 잎(중간 단계).
const SPROUT := preload("res://assets/models/crops/crop_sprout.glb")
const YOUNG := preload("res://assets/models/crops/crop_young.glb")
const DEBRIS_MODELS := {
	&"stone": preload("res://assets/models/debris/rock_stone.glb"),
	&"twig": preload("res://assets/models/debris/prop_twig.glb"),
	&"weed": preload("res://assets/models/debris/prop_weed.glb"),
}

var save_key := "farm_grid"
var cells: Dictionary = {}  # Vector2i -> Dictionary
var debris: Dictionary = {}  # Vector2i -> StringName
var water_cells: Dictionary = {}  # Vector2i -> true (물을 뜰 수 있는 칸)

var _rng := RandomNumberGenerator.new()
var _soil_dry: MultiMeshInstance3D
var _soil_wet: MultiMeshInstance3D
var _crop_nodes: Dictionary = {}  # Vector2i -> Node3D
var _debris_nodes: Dictionary = {}  # Vector2i -> Node3D
var _placeholder_cache: Dictionary = {}
var _soil_dirty := true


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)
	_rng.seed = debris_seed
	_soil_dry = _make_soil_layer(0.0)
	_soil_wet = _make_soil_layer(1.0)
	EventBus.quality_changed.connect(func(_p: int) -> void: _refresh_shadows())
	for i in initial_debris:
		_spawn_random_debris(_rng.randi_range(0, 2))


func _process(_delta: float) -> void:
	if _soil_dirty:
		_rebuild_soil()


# ---------------------------------------------------------------- 조회

func in_area(cell: Vector2i) -> bool:
	return area.has_point(cell)


func is_water(cell: Vector2i) -> bool:
	return water_cells.has(cell)


func state(cell: Vector2i) -> Dictionary:
	return cells.get(cell, {})


func is_tilled(cell: Vector2i) -> bool:
	return cells.has(cell) and cells[cell]["tilled"]


func has_crop(cell: Vector2i) -> bool:
	return is_tilled(cell) and cells[cell]["crop"] != &""


func can_water(cell: Vector2i) -> bool:
	return is_tilled(cell) and not cells[cell]["watered"]


func can_plant(cell: Vector2i, crop_id: StringName) -> bool:
	var crop := ItemDB.crop(crop_id)
	return crop != null and is_tilled(cell) and not has_crop(cell) and crop.seasons.has(GameClock.season)


func harvestable(cell: Vector2i) -> bool:
	if not has_crop(cell):
		return false
	var crop := ItemDB.crop(cells[cell]["crop"])
	return crop != null and crop.is_mature(cells[cell]["age"])


func debris_at(cell: Vector2i) -> StringName:
	return debris.get(cell, &"")


## 도구를 이 칸에 쓰면 무슨 일이 일어나는지. 빈 값이면 아무 일도 없다.
## 물뿌리개는 물 양이 걸려 있어 플레이어 쪽에서 따로 처리한다.
func tool_action(tool: ItemData.Tool, cell: Vector2i) -> StringName:
	var d := debris_at(cell)
	if d != &"":
		var need: ItemData.Tool = DEBRIS[d]["tool"]
		return &"clear" if need == ItemData.Tool.NONE or need == tool else &""
	match tool:
		ItemData.Tool.HOE:
			return &"till" if in_area(cell) and not is_tilled(cell) else &""
		ItemData.Tool.PICKAXE:
			return &"untill" if is_tilled(cell) and not has_crop(cell) else &""
	return &""


func energy_cost(action: StringName, cell: Vector2i) -> int:
	if action == &"clear":
		return DEBRIS[debris_at(cell)]["energy"]
	return TOOL_ENERGY


# ---------------------------------------------------------------- 변경

## tool_action 이 돌려준 일을 실제로 한다. 잔해를 치우면 떨어진 아이템 id를 돌려준다.
func do_tool_action(action: StringName, cell: Vector2i) -> StringName:
	match action:
		&"till":
			cells[cell] = {"tilled": true, "watered": false, "crop": &"", "age": 0}
		&"untill":
			cells.erase(cell)
		&"clear":
			var drop: StringName = DEBRIS[debris[cell]]["drop"]
			_remove_debris(cell)
			_changed(cell)
			return drop
		_:
			return &""
	_changed(cell)
	return &""


func water(cell: Vector2i) -> bool:
	if not can_water(cell):
		return false
	cells[cell]["watered"] = true
	_changed(cell)
	return true


func plant(cell: Vector2i, crop_id: StringName) -> bool:
	if not can_plant(cell, crop_id):
		return false
	cells[cell]["crop"] = crop_id
	cells[cell]["age"] = 0
	_changed(cell)
	return true


## 수확한 {"id", "count"} 를 돌려준다. 다시 열리는 작물은 그만큼 나이를 되돌린다.
func harvest(cell: Vector2i) -> Dictionary:
	if not harvestable(cell):
		return {}
	var crop := ItemDB.crop(cells[cell]["crop"])
	var result := {"id": crop.product_id, "count": crop.harvest_count}
	if crop.regrow_days > 0:
		cells[cell]["age"] = crop.total_days() - crop.regrow_days
	else:
		cells[cell]["crop"] = &""
		cells[cell]["age"] = 0
	_changed(cell)
	return result


## 밤사이 일어나는 일: 물 준 작물이 자라고, 흙이 마르고, 잡초가 조금 난다.
func advance_day() -> void:
	for cell: Vector2i in cells.keys():
		var c: Dictionary = cells[cell]
		if c["crop"] != &"" and c["watered"]:
			c["age"] += 1
		c["watered"] = false
		_update_crop_visual(cell)
	for i in weeds_per_night:
		_spawn_random_debris(2)
	_soil_dirty = true


# ---------------------------------------------------------------- 저장

func to_dict() -> Dictionary:
	var out_cells := {}
	for cell: Vector2i in cells:
		var c: Dictionary = cells[cell]
		out_cells["%d,%d" % [cell.x, cell.y]] = {"tilled": c["tilled"], "watered": c["watered"], "crop": String(c["crop"]), "age": c["age"]}
	var out_debris := {}
	for cell: Vector2i in debris:
		out_debris["%d,%d" % [cell.x, cell.y]] = String(debris[cell])
	return {"cells": out_cells, "debris": out_debris, "rng_state": _rng.state}


func from_dict(d: Dictionary) -> void:
	for cell in _crop_nodes.keys():
		_crop_nodes[cell].queue_free()
	_crop_nodes.clear()
	for cell in debris.keys():
		_remove_debris(cell)
	cells.clear()
	var src_cells: Dictionary = d.get("cells", {})
	for key: String in src_cells:
		var cell := _parse_cell(key)
		var c: Dictionary = src_cells[key]
		cells[cell] = {"tilled": bool(c.get("tilled", true)), "watered": bool(c.get("watered", false)), "crop": StringName(c.get("crop", "")), "age": int(c.get("age", 0))}
		_update_crop_visual(cell)
	var src_debris: Dictionary = d.get("debris", {})
	for key: String in src_debris:
		_add_debris(_parse_cell(key), StringName(src_debris[key]))
	if d.has("rng_state"):
		_rng.state = int(d["rng_state"])
	_soil_dirty = true


func _parse_cell(key: String) -> Vector2i:
	var parts := key.split(",")
	return Vector2i(int(parts[0]), int(parts[1]))


# ---------------------------------------------------------------- 모습

func _changed(cell: Vector2i) -> void:
	_soil_dirty = true
	_update_crop_visual(cell)
	cell_changed.emit(cell)
	EventBus.tile_changed.emit(cell)


func _make_soil_layer(wet: float) -> MultiMeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.96, 0.05, 0.96)
	var mat := ShaderMaterial.new()
	mat.shader = SOIL_SHADER
	mat.set_shader_parameter("wet", wet)
	mesh.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst


func _rebuild_soil() -> void:
	_soil_dirty = false
	var dry: Array[Vector2i] = []
	var wet: Array[Vector2i] = []
	for cell: Vector2i in cells:
		if cells[cell]["tilled"]:
			(wet if cells[cell]["watered"] else dry).append(cell)
	for pair in [[_soil_dry, dry], [_soil_wet, wet]]:
		var mm: MultiMesh = pair[0].multimesh
		var list: Array[Vector2i] = pair[1]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, Transform3D(Basis(), Player.cell_center(list[i]) + Vector3(0, 0.02, 0)))


func _update_crop_visual(cell: Vector2i) -> void:
	var c: Dictionary = cells.get(cell, {})
	var crop_id: StringName = c.get("crop", &"")
	var want_key := ""
	if crop_id != &"":
		var crop := ItemDB.crop(crop_id)
		want_key = "%s:%d" % [crop_id, crop.stage_for_age(c["age"])]
	var node: Node3D = _crop_nodes.get(cell)
	if node and node.get_meta("key", "") == want_key:
		return
	if node:
		node.queue_free()
		_crop_nodes.erase(cell)
	if want_key.is_empty():
		return
	var crop := ItemDB.crop(crop_id)
	var stage := crop.stage_for_age(c["age"])
	node = _make_crop_visual(crop, stage)
	node.set_meta("key", want_key)
	node.position = Player.cell_center(cell) + Vector3(0, 0.04, 0)
	# 같은 작물이라도 칸마다 방향을 조금씩 달리해 줄 맞춘 느낌을 줄인다.
	node.rotation.y = float(hash(cell) % 360) * PI / 180.0
	add_child(node)
	_crop_nodes[cell] = node
	_apply_shadow(node)


func _make_crop_visual(crop: CropData, stage: int) -> Node3D:
	var stages := crop.stage_days.size()
	var frac := float(stage + 1) / float(stages + 1)  # 새싹 0.2 … 다 자람 1.0
	var root := Node3D.new()
	if crop.model:
		var m: Node3D
		var height := 0.4
		if stage >= stages:
			m = crop.model.instantiate()
			m.position.y = crop.mature_offset_y
		elif stage == 0:
			m = SPROUT.instantiate()
			height = 0.14
		else:
			# 중간 단계는 어린 잎을 조금씩 키운다.
			m = YOUNG.instantiate()
			var k := float(stage - 1) / maxf(float(stages - 2), 1.0)
			m.scale = Vector3.ONE * lerpf(0.6, 1.05, k)
			height = 0.2
		root.add_child(m)
		WindMaterial.apply(m, 0.025, height)
		return root
	# 모델이 없는 작물: 잎(원뿔 3개) + 다 자라면 뿌리 윗부분
	var leaf := _placeholder_mesh("leaf", Color(0.36, 0.62, 0.28), _leaf_mesh)
	for i in 3:
		var li := MeshInstance3D.new()
		li.mesh = leaf
		li.scale = Vector3.ONE * lerpf(0.4, 1.0, frac)
		li.rotation = Vector3(deg_to_rad(18.0), TAU * i / 3.0, 0.0)
		li.position.y = 0.15 * li.scale.y
		root.add_child(li)
	if stage >= stages:
		var bulb := _placeholder_mesh("bulb_%s" % crop.id, crop.placeholder_color, _bulb_mesh)
		var bi := MeshInstance3D.new()
		bi.mesh = bulb
		bi.position.y = 0.02
		root.add_child(bi)
	return root


func _leaf_mesh() -> PrimitiveMesh:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.05
	cone.height = 0.3
	cone.radial_segments = 6
	cone.rings = 1
	return cone


func _bulb_mesh() -> PrimitiveMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.1
	sphere.height = 0.16
	sphere.radial_segments = 10
	sphere.rings = 5
	return sphere


func _placeholder_mesh(key: String, color: Color, make: Callable) -> Mesh:
	if not _placeholder_cache.has(key):
		var mesh: PrimitiveMesh = make.call()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.9
		mesh.material = mat
		_placeholder_cache[key] = mesh
	return _placeholder_cache[key]


func _spawn_random_debris(kind_index: int) -> void:
	var kinds := [&"stone", &"twig", &"weed"]
	for attempt in 20:
		var cell := Vector2i(_rng.randi_range(area.position.x, area.end.x - 1), _rng.randi_range(area.position.y, area.end.y - 1))
		if not debris.has(cell) and not cells.has(cell):
			_add_debris(cell, kinds[kind_index])
			return


func _add_debris(cell: Vector2i, kind: StringName) -> void:
	if not DEBRIS_MODELS.has(kind):
		return
	debris[cell] = kind
	var model := (DEBRIS_MODELS[kind] as PackedScene).instantiate() as Node3D
	var h := hash(cell)
	model.rotation.y = float(h % 360) * PI / 180.0
	model.scale = Vector3.ONE * (0.85 + float(h % 30) / 100.0)
	if kind == &"weed":
		WindMaterial.apply(model, 0.03, 0.3)
	var node: Node3D = model
	model.position = Player.cell_center(cell)
	# 돌과 나뭇가지는 길을 막는다. 잡초는 밟고 지나갈 수 있다.
	if kind != &"weed":
		var body := StaticBody3D.new()
		body.position = Player.cell_center(cell)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.7, 0.6, 0.7)
		shape.shape = box
		shape.position.y = 0.3
		body.add_child(shape)
		model.position = Vector3.ZERO
		body.add_child(model)
		node = body
	add_child(node)
	_debris_nodes[cell] = node
	_apply_shadow(node)


## LOW 품질에서는 작물·잔해가 그림자를 그리지 않게 해서 드로우콜을 아낀다(위에서 보면 거의 티가 나지 않는다).
func _apply_shadow(node: Node) -> void:
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if Quality.preset == Quality.Preset.LOW else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for gi: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
		gi.cast_shadow = mode


func _refresh_shadows() -> void:
	for n in _crop_nodes.values():
		_apply_shadow(n)
	for n in _debris_nodes.values():
		_apply_shadow(n)


func _remove_debris(cell: Vector2i) -> void:
	debris.erase(cell)
	if _debris_nodes.has(cell):
		_debris_nodes[cell].queue_free()
		_debris_nodes.erase(cell)
