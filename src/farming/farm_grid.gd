class_name FarmGrid
extends Node3D
## 농사 땅. 칸(1m)마다 상태를 들고 있고, 갈린 흙·작물·잔해의 모습을 만든다.
##
## 칸 상태: {"tilled": bool, "watered": bool, "crop": StringName, "age": int, "dead": bool}
##   age = 물을 받고 지난 밤의 수. CropData.stage_days 합을 채우면 수확할 수 있다.
##   dead = 계절이 바뀌어 시든 작물. 도구나 손으로 치운다.
## 잔해: 돌(곡괭이), 나뭇가지(도끼), 잡초(아무 도구나 손).
## 저장 대상.

signal cell_changed(cell: Vector2i)

## 농사지을 수 있는 칸 범위 (x, z).
@export var area := Rect2i(0, 0, 16, 12)
## 온실 안 밭(다 지었을 때만, Greenhouse 가 정한다). 계절과 상관없이 심고, 계절이 바뀌어도 시들지 않으며, 비를 맞지 않는다.
var greenhouse := Rect2i()
@export var initial_debris := 30
@export var weeds_per_night := 1
@export var debris_seed := 20261202

## 잔해. 기력은 도구면 Balance.data.tool_energy, 맨손(잡초)이면 weed_energy.
const DEBRIS := {
	&"stone": {"tool": ItemData.Tool.PICKAXE, "drop": &"stone", "name": "돌"},
	&"twig": {"tool": ItemData.Tool.AXE, "drop": &"wood", "name": "나뭇가지"},
	&"weed": {"tool": ItemData.Tool.NONE, "drop": &"fiber", "name": "잡초"},
}

const SOIL_SHADER := preload("res://assets/shaders/tilled_soil.gdshader")
## 모든 작물이 같이 쓰는 성장 단계 모습: 새싹(0단계)과 어린 잎(중간 단계).
const SPROUT := preload("res://assets/models/crops/crop_sprout.glb")
const DEAD_TINT := Color(0.55, 0.42, 0.28)
const YOUNG := preload("res://assets/models/crops/crop_young.glb")
const DEBRIS_MODELS := {
	&"stone": preload("res://assets/models/debris/rock_stone.glb"),
	&"twig": preload("res://assets/models/debris/prop_twig.glb"),
	&"weed": preload("res://assets/models/debris/prop_weed.glb"),
}

var save_key := "farm_grid"
var cells: Dictionary = {}  # Vector2i -> Dictionary
var debris: Dictionary = {}  # Vector2i -> StringName
## 스프링클러를 놓은 칸 → true. 놓인 칸에는 밭이 없다(갈 수도 심을 수도 없다).
var sprinklers: Dictionary = {}  # Vector2i -> true (스프링클러)
var _sprinkler_nodes: Dictionary = {}
var water_cells: Dictionary = {}  # Vector2i -> true (물을 뜰 수 있는 칸)

var _rng := RandomNumberGenerator.new()
var _soil_dry: MultiMeshInstance3D
var _soil_wet: MultiMeshInstance3D
## 작물 모습은 같은 모습(작물·단계·시듦)끼리 MultiMesh 하나로 묶어 그린다. 밭을 가득 채워도 드로우콜이 늘지 않는다.
var _crop_keys: Dictionary = {}  # Vector2i -> 모습 키("turnip:4", "carrot:2:dead")
var _batches: Dictionary = {}  # 모습 키 -> {"parts": [{"mmi", "local"}], "cells": {Vector2i: true}, "dirty": bool}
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
	# 마을에 다녀왔거나 저장을 불러왔으면 맡겨 둔 상태로 되돌린다.
	SaveGame.claim(self)


func _process(_delta: float) -> void:
	if _soil_dirty:
		_rebuild_soil()
	for key: String in _batches:
		if _batches[key]["dirty"]:
			_rebuild_batch(key)


# ---------------------------------------------------------------- 조회

func in_area(cell: Vector2i) -> bool:
	return area.has_point(cell) or in_greenhouse(cell)


func in_greenhouse(cell: Vector2i) -> bool:
	return greenhouse.has_area() and greenhouse.has_point(cell)


func is_water(cell: Vector2i) -> bool:
	return water_cells.has(cell)


func state(cell: Vector2i) -> Dictionary:
	return cells.get(cell, {})


func is_tilled(cell: Vector2i) -> bool:
	return cells.has(cell) and cells[cell]["tilled"]


func has_crop(cell: Vector2i) -> bool:
	return is_tilled(cell) and cells[cell]["crop"] != &""


func is_dead(cell: Vector2i) -> bool:
	return has_crop(cell) and cells[cell].get("dead", false)


func can_water(cell: Vector2i) -> bool:
	return is_tilled(cell) and not cells[cell]["watered"]


func can_plant(cell: Vector2i, crop_id: StringName) -> bool:
	var crop := ItemDB.crop(crop_id)
	return crop != null and is_tilled(cell) and not has_crop(cell) and (crop.seasons.has(GameClock.season) or in_greenhouse(cell))


func harvestable(cell: Vector2i) -> bool:
	if not has_crop(cell) or is_dead(cell):
		return false
	var crop := ItemDB.crop(cells[cell]["crop"])
	return crop != null and crop.is_mature(cells[cell]["age"])


# ---------------------------------------------------------------- 스프링클러

## 스프링클러가 물을 주는 칸(둘레 네 칸).
const SPRINKLER_REACH: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const SPRINKLER_MODEL := "res://assets/models/props/prop_sprinkler.glb"


func has_sprinkler(cell: Vector2i) -> bool:
	return sprinklers.has(cell)


## 빈 땅(작물·잔해·물·다른 스프링클러가 없는 밭 안 칸)에만 놓는다.
func can_place_sprinkler(cell: Vector2i) -> bool:
	return in_area(cell) and not is_water(cell) and not has_crop(cell) and debris_at(cell) == &"" and not sprinklers.has(cell)


func place_sprinkler(cell: Vector2i) -> bool:
	if not can_place_sprinkler(cell):
		return false
	cells.erase(cell)
	sprinklers[cell] = true
	_add_sprinkler_visual(cell)
	_changed(cell)
	return true


## 아침: 스프링클러마다 둘레의 갈린 칸에 물을 준다.
func run_sprinklers() -> void:
	for s: Vector2i in sprinklers:
		for d in SPRINKLER_REACH:
			var c := s + d
			if is_tilled(c):
				cells[c]["watered"] = true
	_soil_dirty = true


func _add_sprinkler_visual(cell: Vector2i) -> void:
	if _sprinkler_nodes.has(cell):
		return
	var node: Node3D
	if ResourceLoader.exists(SPRINKLER_MODEL):
		node = (ResKeep.load_kept(SPRINKLER_MODEL) as PackedScene).instantiate()
	else:
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.08
		cyl.bottom_radius = 0.12
		cyl.height = 0.5
		mi.mesh = cyl
		mi.position.y = 0.25
		node = Node3D.new()
		node.add_child(mi)
	node.position = Player.cell_center(cell)
	add_child(node)
	_sprinkler_nodes[cell] = node


func _remove_sprinkler(cell: Vector2i) -> void:
	sprinklers.erase(cell)
	if _sprinkler_nodes.has(cell):
		(_sprinkler_nodes[cell] as Node).queue_free()
		_sprinkler_nodes.erase(cell)


func debris_at(cell: Vector2i) -> StringName:
	return debris.get(cell, &"")


## 도구를 이 칸에 쓰면 무슨 일이 일어나는지. 빈 값이면 아무 일도 없다.
## 물뿌리개는 물 양이 걸려 있어 플레이어 쪽에서 따로 처리한다.
func tool_action(tool: ItemData.Tool, cell: Vector2i) -> StringName:
	if sprinklers.has(cell):
		return &"pickup_sprinkler" if tool == ItemData.Tool.PICKAXE else &""
	var d := debris_at(cell)
	if d != &"":
		var need: ItemData.Tool = DEBRIS[d]["tool"]
		return &"clear" if need == ItemData.Tool.NONE or need == tool else &""
	if is_dead(cell) and tool in [ItemData.Tool.HOE, ItemData.Tool.AXE, ItemData.Tool.PICKAXE]:
		return &"clear_dead"
	match tool:
		ItemData.Tool.HOE:
			return &"till" if in_area(cell) and not is_tilled(cell) else &""
		ItemData.Tool.PICKAXE:
			return &"untill" if is_tilled(cell) and not has_crop(cell) else &""
	return &""


func energy_cost(action: StringName, cell: Vector2i) -> int:
	if action == &"clear" and DEBRIS[debris_at(cell)]["tool"] == ItemData.Tool.NONE:
		return Balance.data.weed_energy
	return Balance.data.tool_energy


# ---------------------------------------------------------------- 변경

## tool_action 이 돌려준 일을 실제로 한다. 잔해를 치우면 떨어진 아이템 id를 돌려준다.
func do_tool_action(action: StringName, cell: Vector2i) -> StringName:
	match action:
		&"till":
			# 비 오는 날 간 땅은 바로 젖는다.
			cells[cell] = {"tilled": true, "watered": World.is_raining() and not in_greenhouse(cell), "crop": &"", "age": 0, "dead": false}
		&"clear_dead":
			cells[cell]["crop"] = &""
			cells[cell]["age"] = 0
			cells[cell]["dead"] = false
		&"untill":
			cells.erase(cell)
		&"clear":
			var drop: StringName = DEBRIS[debris[cell]]["drop"]
			_remove_debris(cell)
			_changed(cell)
			return drop
		&"pickup_sprinkler":
			_remove_sprinkler(cell)
			_changed(cell)
			return &"sprinkler"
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
	var count := crop.harvest_count
	if crop.extra_chance > 0.0 and _rng.randf() < crop.extra_chance:
		count += 1
	var result := {"id": crop.product_id, "count": count}
	if crop.regrow_days > 0:
		cells[cell]["age"] = crop.total_days() - crop.regrow_days
	else:
		cells[cell]["crop"] = &""
		cells[cell]["age"] = 0
	_changed(cell)
	return result


## 밤사이 일어나는 일: 물 준 작물이 자라고, 흙이 마르고, 잡초가 조금 난다.
## 새 계절(GameClock 은 이미 넘어가 있다)에 맞지 않는 작물은 시든다.
func advance_day() -> void:
	for cell: Vector2i in cells.keys():
		var c: Dictionary = cells[cell]
		if c["crop"] != &"" and not c.get("dead", false):
			var crop := ItemDB.crop(c["crop"])
			if crop == null or not (crop.seasons.has(GameClock.season) or in_greenhouse(cell)):
				c["dead"] = true
			elif c["watered"]:
				c["age"] += 1
		c["watered"] = false
		_update_crop_visual(cell)
	for i in weeds_per_night:
		_spawn_random_debris(2)
	run_sprinklers()
	_soil_dirty = true


## 비 오는 아침: 갈린 땅이 모두 젖는다(온실 안은 지붕이 있어 젖지 않는다).
## 물이 마른 작물 칸에 최대 n칸 물을 준다(배우자가 도울 때). 준 칸 수.
func water_dry_crops(n: int) -> int:
	var done := 0
	var keys := cells.keys()
	keys.sort()
	for cell: Vector2i in keys:
		if done >= n:
			break
		if has_crop(cell) and not is_dead(cell) and can_water(cell):
			cells[cell]["watered"] = true
			_changed(cell)
			done += 1
	return done


func water_all() -> void:
	for cell: Vector2i in cells:
		if cells[cell]["tilled"] and not in_greenhouse(cell):
			cells[cell]["watered"] = true
	_soil_dirty = true


# ---------------------------------------------------------------- 저장

func to_dict() -> Dictionary:
	var out_cells := {}
	for cell: Vector2i in cells:
		var c: Dictionary = cells[cell]
		out_cells["%d,%d" % [cell.x, cell.y]] = {"tilled": c["tilled"], "watered": c["watered"], "crop": String(c["crop"]), "age": c["age"], "dead": c.get("dead", false)}
	var out_debris := {}
	for cell: Vector2i in debris:
		out_debris["%d,%d" % [cell.x, cell.y]] = String(debris[cell])
	var out_spr := []
	for cell: Vector2i in sprinklers:
		out_spr.append("%d,%d" % [cell.x, cell.y])
	return {"cells": out_cells, "debris": out_debris, "sprinklers": out_spr, "rng_state": _rng.state}


func from_dict(d: Dictionary) -> void:
	for cell in _crop_keys.keys():
		_set_crop_key(cell, "")
	for cell in debris.keys():
		_remove_debris(cell)
	for cell in sprinklers.keys():
		_remove_sprinkler(cell)
	cells.clear()
	var src_cells: Dictionary = d.get("cells", {})
	for key: String in src_cells:
		var cell := _parse_cell(key)
		var c: Dictionary = src_cells[key]
		cells[cell] = {"tilled": bool(c.get("tilled", true)), "watered": bool(c.get("watered", false)), "crop": StringName(c.get("crop", "")), "age": int(c.get("age", 0)), "dead": bool(c.get("dead", false))}
		_update_crop_visual(cell)
	var src_debris: Dictionary = d.get("debris", {})
	for key: String in src_debris:
		_add_debris(_parse_cell(key), StringName(src_debris[key]))
	for key: String in d.get("sprinklers", []):
		var cell := _parse_cell(key)
		sprinklers[cell] = true
		_add_sprinkler_visual(cell)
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
	var dead: bool = c.get("dead", false)
	if crop_id != &"":
		var crop := ItemDB.crop(crop_id)
		want_key = "%s:%d%s" % [crop_id, crop.stage_for_age(c["age"]), ":dead" if dead else ""]
	if _crop_keys.get(cell, "") == want_key:
		return
	_set_crop_key(cell, want_key)


## 칸의 모습을 바꾼다: 예전 묶음에서 빼고 새 묶음에 넣는다(다음 프레임에 묶음을 다시 그린다).
func _set_crop_key(cell: Vector2i, key: String) -> void:
	var old: String = _crop_keys.get(cell, "")
	if not old.is_empty() and _batches.has(old):
		_batches[old]["cells"].erase(cell)
		_batches[old]["dirty"] = true
	if key.is_empty():
		_crop_keys.erase(cell)
		return
	_crop_keys[cell] = key
	if not _batches.has(key):
		_batches[key] = _make_batch(key)
	_batches[key]["cells"][cell] = true
	_batches[key]["dirty"] = true


## 모습 키 하나의 묶음을 만든다. 기존 방식대로 한 포기 모습을 만들어 그 안의 메시마다 MultiMeshInstance3D 를 둔다.
func _make_batch(key: String) -> Dictionary:
	var parts_key := key.split(":")
	var crop := ItemDB.crop(StringName(parts_key[0]))
	var stage := int(parts_key[1])
	var dead := parts_key.size() > 2
	var template := _make_dead_visual(crop, stage) if dead else _make_crop_visual(crop, stage)
	var parts: Array[Dictionary] = []
	for mi: MeshInstance3D in WindMaterial._meshes(template):
		if mi.mesh == null:
			continue
		# 덧씌운 재질(바람·시듦 색)을 메시 복사본의 면 재질로 옮긴다. MultiMesh 는 면별 덧씌우기가 없다.
		var mesh: Mesh = mi.mesh.duplicate()
		for i in mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if mat:
				mesh.surface_set_material(i, mat)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Crops_%s" % key.replace(":", "_")
		mmi.multimesh = mm
		add_child(mmi)
		_apply_shadow(mmi)
		parts.append({"mmi": mmi, "local": _relative_transform(template, mi)})
	template.free()
	return {"parts": parts, "cells": {}, "dirty": true}


func _rebuild_batch(key: String) -> void:
	var b: Dictionary = _batches[key]
	b["dirty"] = false
	var list: Array = b["cells"].keys()
	for part: Dictionary in b["parts"]:
		var mm: MultiMesh = (part["mmi"] as MultiMeshInstance3D).multimesh
		mm.instance_count = list.size()
		for i in list.size():
			var cell: Vector2i = list[i]
			# 같은 작물이라도 칸마다 방향을 조금씩 달리해 줄 맞춘 느낌을 줄인다.
			var yaw := float(hash(cell) % 360) * PI / 180.0
			var t := Transform3D(Basis(Vector3.UP, yaw), Player.cell_center(cell) + Vector3(0, 0.04, 0))
			mm.set_instance_transform(i, t * (part["local"] as Transform3D))


## node 에서 root 까지 거슬러 올라가며 지역 변환을 곱한다(트리에 넣지 않은 노드도 된다).
static func _relative_transform(root: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## 지금 밭에 그려진 작물 포기 수(테스트용).
func crop_instance_count() -> int:
	var n := 0
	for key: String in _batches:
		n += (_batches[key]["cells"] as Dictionary).size()
	return n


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


## 시든 작물: 자라던 모습을 갈색으로 물들이고 납작하게 눕힌다. 바람에 흔들리지 않는다.
func _make_dead_visual(_crop: CropData, stage: int) -> Node3D:
	var root := Node3D.new()
	var m: Node3D = (SPROUT if stage == 0 else YOUNG).instantiate()
	m.scale = Vector3(1.0, 0.55, 1.0) * (0.8 if stage == 0 else 0.9)
	m.rotation_degrees.x = 14.0
	root.add_child(m)
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i) as BaseMaterial3D
			if src == null:
				continue
			var mat := src.duplicate() as BaseMaterial3D
			mat.albedo_color = DEAD_TINT
			mat.roughness = 1.0
			mi.set_surface_override_material(i, mat)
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
		if not debris.has(cell) and not cells.has(cell) and not sprinklers.has(cell):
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
	# 돌과 나뭇가지는 길을 막는다. 잡초는 밟고 지나갈 수 있다. 둥글게 막아 조금 비켜 닿으면 돌아서 지나간다.
	if kind != &"weed":
		var body := StaticBody3D.new()
		body.position = Player.cell_center(cell)
		var shape := CollisionShape3D.new()
		var round := CylinderShape3D.new()
		round.radius = 0.36
		round.height = 0.6
		shape.shape = round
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
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = mode
	for gi: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
		gi.cast_shadow = mode


func _refresh_shadows() -> void:
	for key: String in _batches:
		for part: Dictionary in _batches[key]["parts"]:
			_apply_shadow(part["mmi"])
	for n in _debris_nodes.values():
		_apply_shadow(n)


func _remove_debris(cell: Vector2i) -> void:
	debris.erase(cell)
	if _debris_nodes.has(cell):
		_debris_nodes[cell].queue_free()
		_debris_nodes.erase(cell)
