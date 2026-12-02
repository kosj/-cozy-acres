class_name FarmFx
extends Node3D
## 도구·수확 효과. EventBus 시그널을 듣고 짧은 파티클을 그 칸에 뿌린다.
## CPUParticles3D 를 써서 Compatibility(WebGL 2)에서도 똑같이 보이게 한다.

const PRESETS := {
	&"dirt": {"color": Color(0.5, 0.35, 0.22), "amount": 14, "speed": 1.8, "size": 0.07, "gravity": -9.0, "life": 0.5},
	&"water": {"color": Color(0.55, 0.78, 0.95), "amount": 18, "speed": 1.4, "size": 0.05, "gravity": -9.0, "life": 0.45},
	&"stone": {"color": Color(0.68, 0.68, 0.66), "amount": 12, "speed": 2.4, "size": 0.07, "gravity": -12.0, "life": 0.5},
	&"wood": {"color": Color(0.62, 0.44, 0.28), "amount": 12, "speed": 2.0, "size": 0.07, "gravity": -10.0, "life": 0.5},
	&"leaf": {"color": Color(0.46, 0.7, 0.32), "amount": 12, "speed": 1.4, "size": 0.06, "gravity": -3.0, "life": 0.7},
	&"sparkle": {"color": Color(1.0, 0.93, 0.6), "amount": 10, "speed": 1.0, "size": 0.05, "gravity": 1.5, "life": 0.6},
}

var _mesh_cache: Dictionary = {}


func _ready() -> void:
	EventBus.fx_requested.connect(burst)
	EventBus.crop_harvested.connect(_on_crop_harvested)


func _on_crop_harvested(crop_id: StringName, cell: Vector2i) -> void:
	var crop := ItemDB.crop(crop_id)
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if crop and player:
		pop_to(crop.model, Player.cell_center(cell), player)


func burst(kind: StringName, cell: Vector2i) -> void:
	var p: Dictionary = PRESETS.get(kind, PRESETS[&"dirt"])
	var fx := CPUParticles3D.new()
	fx.one_shot = true
	fx.emitting = false
	fx.amount = p["amount"]
	fx.lifetime = p["life"]
	fx.explosiveness = 0.95
	fx.direction = Vector3.UP
	fx.spread = 55.0
	fx.initial_velocity_min = p["speed"] * 0.6
	fx.initial_velocity_max = p["speed"]
	fx.gravity = Vector3(0, p["gravity"], 0)
	fx.scale_amount_min = 0.6
	fx.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	fx.scale_amount_curve = curve
	fx.mesh = _mesh(kind, p["color"], p["size"])
	fx.position = Player.cell_center(cell) + Vector3(0, 0.1, 0)
	add_child(fx)
	fx.emitting = true
	get_tree().create_timer(p["life"] + 0.3).timeout.connect(fx.queue_free)


## 수확한 작물이 튀어 올라 플레이어 쪽으로 날아가며 작아진다.
func pop_to(model: PackedScene, from: Vector3, to: Node3D) -> void:
	if model == null:
		return
	var n := model.instantiate() as Node3D
	add_child(n)
	n.global_position = from
	var t := create_tween()
	t.tween_property(n, "global_position", from + Vector3(0, 0.9, 0), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_method(_pop_step.bind(n, from + Vector3(0, 0.9, 0), to), 0.0, 1.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(n.queue_free)
	burst(&"sparkle", Vector2i(floori(from.x), floori(from.z)))


func _pop_step(k: float, n: Node3D, start: Vector3, to: Node3D) -> void:
	if is_instance_valid(to):
		n.global_position = start.lerp(to.global_position + Vector3(0, 1.2, 0), k)
	n.scale = Vector3.ONE * (1.0 - k * 0.8)


func _mesh(kind: StringName, color: Color, size: float) -> Mesh:
	if not _mesh_cache.has(kind):
		var m: PrimitiveMesh
		if kind in [&"stone", &"wood", &"dirt"]:
			var box := BoxMesh.new()
			box.size = Vector3.ONE * size
			m = box
		else:
			var sphere := SphereMesh.new()
			sphere.radius = size * 0.5
			sphere.height = size
			sphere.radial_segments = 6
			sphere.rings = 3
			m = sphere
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 1.0
		if kind == &"sparkle":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.material = mat
		_mesh_cache[kind] = m
	return _mesh_cache[kind]
