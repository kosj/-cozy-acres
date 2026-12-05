extends Interactable
## 집 앞 눈더미 → 눈사람(WinterDays). 겨울 2일부터 보이고 봄이 오면 사라진다.
## 다가가 행동을 누를 때마다 몸통 → 머리 → 팔(나무 2개) 순서로 자란다. 모델 파일 없이 구·원기둥으로 만든다.
## StaticBody3D 에 붙여 쓴다(farm.gd).

const SNOW := Color(0.95, 0.97, 1.0)
const COAL := Color(0.12, 0.11, 0.12)
const CARROT := Color(0.95, 0.5, 0.15)
const STICK := Color(0.45, 0.3, 0.18)
const SCARF := Color(0.8, 0.22, 0.2)
## 모양은 1m 남짓으로 짜고 키워서 놓는다(사람 키에 조금 못 미치게).
const SCALE := 1.2

var _parts: Node3D
var _shape: CollisionShape3D
var _shown := -1
var _out := false


func _ready() -> void:
	super()
	radius = 0.8
	_shape = CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.42 * SCALE
	cyl.height = 1.2 * SCALE
	_shape.shape = cyl
	_shape.position.y = 0.6 * SCALE
	add_child(_shape)
	WinterDays.changed.connect(_refresh)
	EventBus.day_started.connect(func(_d: int) -> void: _refresh())
	_refresh(true)


func get_prompt(_player: Node3D) -> String:
	return tr(WinterDays.snowman_prompt())


func can_interact(_player: Node3D) -> bool:
	return WinterDays.snow_out()


func interact(_player: Node3D) -> void:
	var before := WinterDays.snowman
	var msg := WinterDays.build_step()
	if msg == "":
		return
	if WinterDays.snowman != before:
		AudioDirector.play_sfx("sfx_item_pickup", -4.0, 0.0)
		if WinterDays.snowman == WinterDays.SNOWMAN_DONE:
			AudioDirector.play_ui("ui_quest_done")
	EventBus.toast.emit(msg)


func _refresh(first := false) -> void:
	var out := WinterDays.snow_out()
	var stage := WinterDays.snowman if out else -1
	visible = out
	_shape.disabled = not out
	if stage == _shown:
		return
	_shown = stage
	if _parts:
		_parts.queue_free()
		_parts = null
	if out:
		_parts = Node3D.new()
		_parts.scale = Vector3.ONE * SCALE
		add_child(_parts)
		_build(stage)
	# 막힌 곳이 바뀌었으면 길 안내 칸을 다시 찍는다.
	if out != _out and not first:
		var guide := get_parent().get_parent().get_node_or_null("PathGuide") if get_parent() else null
		if guide and guide.has_method("rebuild"):
			guide.call("rebuild")
	_out = out


func _build(stage: int) -> void:
	if stage == 0:
		# 낮게 쌓인 눈더미 두어 개
		_ball(Vector3(0, 0.0, 0), 0.5, SNOW, Vector3(1.0, 0.45, 0.9))
		_ball(Vector3(0.35, 0.0, 0.25), 0.3, SNOW, Vector3(1.0, 0.5, 1.0))
		return
	# 몸통 옆에 굴리고 남은 눈 조금
	_ball(Vector3(0.45, 0.0, 0.3), 0.22, SNOW, Vector3(1.0, 0.45, 1.0))
	_ball(Vector3(0, 0.36, 0), 0.4, SNOW)
	if stage < 2:
		return
	_ball(Vector3(0, 0.95, 0), 0.27, SNOW)
	# 눈·단추(숯)와 당근 코
	for x in [-0.09, 0.09]:
		_ball(Vector3(x, 1.0, 0.24), 0.035, COAL)
	for y in [0.3, 0.45, 0.6]:
		_ball(Vector3(0, y, 0.39 - absf(y - 0.42) * 0.25), 0.04, COAL)
	var nose := CylinderMesh.new()
	nose.top_radius = 0.0
	nose.bottom_radius = 0.045
	nose.height = 0.22
	nose.radial_segments = 8
	nose.rings = 1
	_mesh(nose, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)), Vector3(0, 0.93, 0.36)), CARROT)
	if stage < 3:
		return
	# 나뭇가지 팔과 빨간 목도리
	for side in [-1.0, 1.0]:
		var arm := CylinderMesh.new()
		arm.top_radius = 0.02
		arm.bottom_radius = 0.03
		arm.height = 0.6
		arm.radial_segments = 5
		arm.rings = 1
		var b := Basis(Vector3.BACK, deg_to_rad(-side * 60.0))
		_mesh(arm, Transform3D(b, Vector3(side * 0.55, 0.58, 0)), STICK)
	var scarf := TorusMesh.new()
	scarf.inner_radius = 0.17
	scarf.outer_radius = 0.27
	scarf.rings = 12
	scarf.ring_segments = 6
	_mesh(scarf, Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.6, 1.0)), Vector3(0, 0.72, 0)), SCARF)
	var tail := BoxMesh.new()
	tail.size = Vector3(0.1, 0.3, 0.04)
	_mesh(tail, Transform3D(Basis(Vector3.BACK, deg_to_rad(10.0)), Vector3(0.12, 0.6, 0.27)), SCARF)


func _ball(pos: Vector3, r: float, color: Color, squash := Vector3.ONE) -> void:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 16 if r > 0.1 else 6
	m.rings = 8 if r > 0.1 else 3
	_mesh(m, Transform3D(Basis.IDENTITY.scaled(squash), pos), color)


func _mesh(mesh: Mesh, xf: Transform3D, color: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9 if color == SNOW else 0.7
	mi.material_override = mat
	_parts.add_child(mi)
