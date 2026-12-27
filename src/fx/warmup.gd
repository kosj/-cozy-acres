class_name Warmup
extends Node3D
## 처음 보이는 그림의 셰이더를 장소에 들어올 때 미리 한 번 그려 둔다.
##
## 웹(WebGL)과 휴대폰은 재질(셰이더)을 처음 그릴 때 그 자리에서 컴파일해서, 처음 괭이질한 흙, 처음 튀는 물방울,
## 처음 든 도구, 처음 뜨는 길 안내 화살표, 밤에 처음 켜지는 가로등 불빛, 처음 내리는 비처럼
## "처음"마다 화면이 잠깐 멈춘다. 장소가 어두운 화면에서 밝아지는 동안 이것들을 카메라 바로 앞에 아주 작게
## 몇 프레임 그려 두면 그 뒤로는 멈추지 않는다.
##   - 정해 둔 것: 도구 4개, 흙(마른·젖은), 새싹·어린 작물, 효과 알갱이 6가지, 길 안내 화살표·고리, 튀어 오르는 물건 그림
##   - 장소에서 지금 숨겨져 있는 것: 숨긴 메시·파티클·멀티메시(비·눈·반딧불이, 낮의 가로등 불빛 등)
##   - 장소에 있지만 처음 화면 밖에 있는 것: sweep() 이 화면이 어두운 동안 장소 전체를 위에서 내려다보며 그린다
##     (마을 반대편 건물, 걸어 들어올 주민, 그림자 그리기용 셰이더까지).
## Location 이 장소마다 하나 붙이고, 몇 프레임 뒤 스스로 사라진다.

## 카메라 앞 거리(m), 그릴 때 크기, 그려 두는 프레임 수, 숨긴 것 중 최대 몇 개까지
const AHEAD := 3.0
const SCALE := 0.04
const FRAMES := 3
const MAX_HIDDEN := 160
## 장소 전체 훑기: 그리는 프레임 수, 내려다보는 높이(m). 그림자 거리(낮은 화질 24m) 안에 땅이 들어오게 낮게 둔다.
const SWEEP_FRAMES := 2
const SWEEP_HEIGHT := 16.0

var _loc: Node3D
var _count := 0


func _ready() -> void:
	name = "Warmup"
	_loc = get_parent() as Node3D
	top_level = true
	_run.call_deferred()


func _run() -> void:
	if not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		queue_free()
		return
	_place(cam)
	_add_known()
	_add_hidden(_loc)
	var tree := get_tree()
	for i in FRAMES:
		await tree.process_frame
		# 그사이 장소가 사라졌으면(첫 화면으로 돌아감 등) 그만둔다
		if not is_inside_tree():
			return
		if is_instance_valid(cam):
			_place(cam)
	queue_free()


## 화면이 완전히 어두운 동안 장소 전체를 위에서 내려다보는 카메라로 몇 프레임 그린 뒤 원래 카메라로 돌린다.
## 처음 카메라 밖에 있던 것까지 셰이더를 미리 컴파일해, 걸어가다 처음 보이는 순간 멈추지 않게 한다.
## World 가 장소를 바꾼 뒤 화면을 밝히기 전에 기다린다.
static func sweep(loc: Node) -> void:
	var place := loc as Location
	if place == null or not place.is_inside_tree():
		return
	var vp := place.get_viewport()
	var old := vp.get_camera_3d()
	var b: Rect2 = place.bounds
	var aspect := maxf(float(vp.get_visible_rect().size.x) / maxf(vp.get_visible_rect().size.y, 1.0), 0.1)
	var cam := Camera3D.new()
	cam.name = "WarmupSweep"
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	# 화면 세로 = 장소의 z 길이, 가로 = x 길이(가로세로 비율에 맞춰 넉넉히)
	cam.size = maxf(b.size.y, b.size.x / aspect) + 4.0
	cam.near = 0.05
	cam.far = SWEEP_HEIGHT + 8.0
	place.add_child(cam)
	var c := b.get_center()
	cam.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(c.x, SWEEP_HEIGHT, c.y))
	cam.current = true
	# 지금 프레임부터 SWEEP_FRAMES 프레임이 이 카메라로 그려진다.
	var tree := place.get_tree()
	for i in SWEEP_FRAMES:
		await tree.process_frame
	# 한 번 더: 밤에 켜질 주인공 초롱 빛을 장소 전체에 비춰, 등이 닿은 물체용 셰이더도 데운다.
	var lantern := tree.get_first_node_in_group(PlayerLantern.GROUP) as PlayerLantern
	if lantern and lantern.is_inside_tree() and Quality.value("lantern_light"):
		lantern.warm(true)
		await tree.process_frame
		await tree.process_frame
		if is_instance_valid(lantern):
			lantern.warm(false)
	if is_instance_valid(old):
		old.current = true
	if is_instance_valid(cam):
		cam.queue_free()


func _place(cam: Camera3D) -> void:
	global_transform = Transform3D(cam.global_basis, cam.global_position - cam.global_basis.z * AHEAD)


## 늘어놓을 자리: 카메라 앞 작은 격자
func _slot() -> Vector3:
	var i := _count
	_count += 1
	return Vector3((i % 12 - 5.5) * 0.05, (i / 12 % 8 - 3.5) * 0.05, 0.0)


## 크기와 상관없이 한 변이 SCALE(m) 쯤 되게 줄여 카메라 앞에 놓는다(큰 땅 판도 점처럼 작게).
func _add(n: Node3D) -> void:
	n.position = _slot()
	var size := _size_of(n)
	n.scale = Vector3.ONE * (SCALE / maxf(size, 0.001))
	# 그림자도 드리워 그림자 그리기용 셰이더까지 컴파일한다(몇 픽셀짜리라 보이지 않는다).
	for g in [n] + n.find_children("*", "GeometryInstance3D", true, false):
		if g is GeometryInstance3D:
			(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			(g as GeometryInstance3D).extra_cull_margin = 16.0
	add_child(n)


func _add_known() -> void:
	for tool: int in ToolRig.TOOLS:
		var model: Variant = ToolRig.TOOLS[tool]["model"]
		_add(ToolRig.build_rod() if model == null else (model as PackedScene).instantiate() as Node3D)
	for crop in [FarmGrid.SPROUT, FarmGrid.YOUNG]:
		_add(crop.instantiate() as Node3D)
	# 밭의 작물은 바람 셰이더로 그린다(다 자란 모델은 작물마다). 처음 심거나 처음 다 자랄 때 멈추지 않게.
	var young := FarmGrid.YOUNG.instantiate() as Node3D
	WindMaterial.apply(young, 0.025, 0.2)
	_add(young)
	for c: CropData in ItemDB.crops.values():
		if c.model:
			var m := c.model.instantiate() as Node3D
			WindMaterial.apply(m, 0.025, 0.4)
			_add(m)
	# 나중에 놓는 것: 스프링클러, 보관 상자
	for path in [FarmGrid.SPRINKLER_MODEL, "res://assets/models/props/prop_storage_chest.glb"]:
		if ResourceLoader.exists(path):
			_add((ResKeep.load_kept(path) as PackedScene).instantiate() as Node3D)
	# 흙(마른·젖은) — 밭 칸은 멀티메시로 그린다
	for wet in [0.0, 1.0]:
		var box := BoxMesh.new()
		box.size = Vector3.ONE
		var soil := ShaderMaterial.new()
		soil.shader = FarmGrid.SOIL_SHADER
		soil.set_shader_parameter("wet", wet)
		box.material = soil
		_add(_multi(box))
	# 효과 알갱이(괭이질 흙, 물방울, 돌, 나무, 잎, 반짝임)
	var fx := FarmFx.new()
	for kind: StringName in FarmFx.PRESETS:
		var p := CPUParticles3D.new()
		p.mesh = fx._mesh(kind, FarmFx.PRESETS[kind]["color"], 1.0)
		p.amount = 1
		p.lifetime = 10.0
		p.gravity = Vector3.ZERO
		p.initial_velocity_min = 0.0
		p.initial_velocity_max = 0.0
		p.emitting = true
		_add(p)
	fx.free()
	# 길 안내 화살표(멀티메시 + 사용자 값)와 도착 고리
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var chev := ShaderMaterial.new()
	chev.shader = PathGuide.CHEVRON_SHADER
	plane.material = chev
	_add(_multi(plane, false, true))
	var ring := MeshInstance3D.new()
	var ring_mesh := PlaneMesh.new()
	var ring_mat := ShaderMaterial.new()
	ring_mat.shader = PathGuide.RING_SHADER
	ring_mesh.material = ring_mat
	ring.mesh = ring_mesh
	_add(ring)
	# 수확할 때 손에서 튀어 오르는 물건 그림
	var pop := Sprite3D.new()
	pop.texture = load("res://icon.svg") as Texture2D
	pop.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pop.no_depth_test = true
	pop.render_priority = 10
	pop.pixel_size = 0.01
	_add(pop)


## 인스턴스 하나짜리 멀티메시. 색·사용자 값 칸은 인스턴스 수를 정하기 전에 켜야 한다.
func _size_of(n: Node) -> float:
	var best := 0.0
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		best = (n as MeshInstance3D).mesh.get_aabb().get_longest_axis_size()
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh and (n as MultiMeshInstance3D).multimesh.mesh:
		best = (n as MultiMeshInstance3D).multimesh.mesh.get_aabb().get_longest_axis_size()
	elif n is CPUParticles3D and (n as CPUParticles3D).mesh:
		best = (n as CPUParticles3D).mesh.get_aabb().get_longest_axis_size()
	elif n is SpriteBase3D or n is Label3D:
		best = 1.0
	for c in n.get_children():
		best = maxf(best, _size_of(c))
	return best


func _multi(mesh: Mesh, colors := false, custom := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	if colors:
		mm.set_instance_color(0, Color.WHITE)
	if custom:
		mm.set_instance_custom_data(0, Color(1, 0, 0, 0))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	return inst


## 장소 안에서 지금 숨겨져 있는(또는 아무것도 내보내지 않는) 그림을 하나씩 본떠 그린다. 뼈대가 있는 모델은 뺀다.
func _add_hidden(n: Node) -> void:
	if _count >= MAX_HIDDEN or n == self:
		return
	if n is GeometryInstance3D and not (n as Node3D).is_visible_in_tree():
		var copy := _copy(n as GeometryInstance3D)
		if copy:
			_add(copy)
	elif n is CPUParticles3D and not (n as CPUParticles3D).emitting:
		var copy2 := _copy(n as GeometryInstance3D)
		if copy2:
			_add(copy2)
	for c in n.get_children():
		_add_hidden(c)


func _copy(g: GeometryInstance3D) -> GeometryInstance3D:
	if g is MeshInstance3D:
		var mi := g as MeshInstance3D
		if mi.mesh == null or mi.skin != null or not mi.skeleton.is_empty() and mi.get_node_or_null(mi.skeleton) is Skeleton3D:
			return null
		var c := MeshInstance3D.new()
		c.mesh = mi.mesh
		c.material_override = mi.material_override
		for s in mi.get_surface_override_material_count():
			c.set_surface_override_material(s, mi.get_surface_override_material(s))
		return c
	if g is CPUParticles3D:
		var p := g as CPUParticles3D
		if p.mesh == null:
			return null
		var cp := CPUParticles3D.new()
		cp.mesh = p.mesh
		cp.material_override = p.material_override
		cp.amount = 1
		cp.lifetime = 10.0
		cp.gravity = Vector3.ZERO
		cp.initial_velocity_min = 0.0
		cp.initial_velocity_max = 0.0
		cp.emitting = true
		return cp
	if g is MultiMeshInstance3D:
		var m := g as MultiMeshInstance3D
		if m.multimesh == null or m.multimesh.mesh == null:
			return null
		var one := _multi(m.multimesh.mesh, m.multimesh.use_colors, m.multimesh.use_custom_data)
		one.material_override = m.material_override
		return one
	if g is SpriteBase3D or g is Label3D:
		return g.duplicate(0) as GeometryInstance3D
	return null
