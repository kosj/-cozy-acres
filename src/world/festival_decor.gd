class_name FestivalDecor
extends Node3D
## 축제 날 마을 광장 장식: 가로등 네 개를 잇는 깃발 줄(겨울은 전구 줄)과 계절 소품.
## Town 이 축제 날에만 만든다(Festivals.today()).

## 광장 둘레 가로등(가로등 기둥 꼭대기 아래쯤에 줄을 건다)
const POSTS := [Vector3(-4.8, 0, -6.8), Vector3(5.6, 0, -6.4), Vector3(6.8, 0, 5.8), Vector3(-6.8, 0, 5.8)]
## 카메라 앞(남쪽) 줄: POSTS 에서 셋째~넷째 기둥 사이
const SOUTH_ROPE := 2
const HANG := 2.25
const SAG := 0.45
## 축제마다 깃발 색
const COLORS := {
	&"flower": [Color("#F2A7B8"), Color("#FFF1B8"), Color("#B9E0A5"), Color("#F7C6E0"), Color("#FFFFFF")],
	&"melon": [Color("#E8574A"), Color("#5FA34A"), Color("#FFF1B8"), Color("#F28C38")],
	&"harvest": [Color("#D9822B"), Color("#B8452E"), Color("#E8B23A"), Color("#7A5230")],
	&"stars": [],
	&"wedding": [Color("#E8574A"), Color("#3F7FD0"), Color("#F2C230"), Color("#FFFFFF"), Color("#5FA34A")],
}
## 계절 소품: [모델, 자리, 크기]
const PROPS := {
	&"melon": [["crops/crop_watermelon.glb", Vector3(-2.7, 0, -2.3), 1.35], ["crops/crop_watermelon.glb", Vector3(2.8, 0, -2.1), 1.2],
		["crops/crop_corn.glb", Vector3(-3.1, 0, 2.5), 1.1], ["crops/crop_tomato.glb", Vector3(3.1, 0, 2.5), 1.2]],
	&"harvest": [["crops/crop_pumpkin.glb", Vector3(-2.7, 0, -2.3), 1.35], ["crops/crop_pumpkin.glb", Vector3(2.8, 0, -2.1), 1.2],
		["crops/crop_corn.glb", Vector3(-3.1, 0, 2.5), 1.1], ["crops/crop_eggplant.glb", Vector3(3.1, 0, 2.5), 1.3]],
	&"flower": [["crops/crop_strawberry.glb", Vector3(-2.7, 0, -2.3), 1.4], ["crops/crop_cauliflower.glb", Vector3(2.8, 0, -2.1), 1.3]],
	&"stars": [],
	&"wedding": [["decor/prop_lantern.glb", Vector3(-2.7, 0, -2.3), 1.0], ["decor/prop_lantern.glb", Vector3(2.8, 0, -2.1), 1.0],
		["decor/prop_lantern.glb", Vector3(-3.1, 0, 2.5), 1.0], ["decor/prop_lantern.glb", Vector3(3.1, 0, 2.5), 1.0]],
}

var festival: StringName
var _front: Array[Node3D] = []


func _init(id: StringName = &"flower") -> void:
	festival = id
	name = "FestivalDecor"


func _ready() -> void:
	# 축제 놀이 동안은 카메라 앞을 가로지르는 남쪽 줄을 걷는다
	EventBus.stage_changed.connect(func(playing: bool) -> void:
		for n in _front:
			n.visible = not playing)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(festival))
	for i in POSTS.size():
		var a: Vector3 = POSTS[i] + Vector3(0, HANG, 0)
		var b: Vector3 = POSTS[(i + 1) % POSTS.size()] + Vector3(0, HANG, 0)
		var before := get_child_count()
		if festival == &"stars":
			_bulbs(a, b)
		else:
			_flags(a, b, rng)
		if i == SOUTH_ROPE:
			for k in range(before, get_child_count()):
				_front.append(get_child(k) as Node3D)
	for p: Array in PROPS.get(festival, []):
		var path: String = "res://assets/models/" + p[0]
		if not ResourceLoader.exists(path):
			continue
		var m := (ResKeep.load_kept(path) as PackedScene).instantiate() as Node3D
		m.position = p[1]
		m.scale = Vector3.ONE * float(p[2])
		m.rotation.y = rng.randf_range(0.0, TAU)
		add_child(m)
		# 걸어서 뚫고 지나가지 않게 작은 기둥 하나
		var body := StaticBody3D.new()
		body.position = p[1]
		var shape := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.42 * float(p[2])
		cyl.height = 1.0
		shape.shape = cyl
		shape.position.y = 0.5
		body.add_child(shape)
		add_child(body)
	if festival == &"flower":
		add_child(_petals())


## 처진 줄 위의 점(t: 0~1).
static func _rope(a: Vector3, b: Vector3, t: float) -> Vector3:
	var p := a.lerp(b, t)
	p.y -= SAG * 4.0 * t * (1.0 - t)
	return p


func _flags(a: Vector3, b: Vector3, rng: RandomNumberGenerator) -> void:
	var colors: Array = COLORS.get(festival, [Color.WHITE])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := a.distance_to(b)
	var n := int(length / 0.55)
	var side := (b - a).normalized()
	# 줄: 가는 띠
	for k in 24:
		var p0 := _rope(a, b, k / 24.0)
		var p1 := _rope(a, b, (k + 1) / 24.0)
		var up := Vector3(0, 0.018, 0)
		st.set_color(Color("#5A4634"))
		for v in [p0 - up, p1 - up, p1 + up, p0 - up, p1 + up, p0 + up]:
			st.add_vertex(v)
	# 깃발: 줄에 매달린 세모(양면)
	for k in n:
		var t := (k + 0.5) / n
		var c: Color = colors[k % colors.size()]
		c = c.darkened(rng.randf_range(0.0, 0.08))
		var top := _rope(a, b, t)
		var half := side * 0.24
		var tip := top + Vector3(0, -0.5, 0) + side * rng.randf_range(-0.04, 0.04)
		st.set_color(c)
		for v in [top - half, top + half, tip]:
			st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.9
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## 별빛 축제: 따뜻한 전구 줄. 밤에 빛나 보이도록 스스로 빛나는 작은 공.
func _bulbs(a: Vector3, b: Vector3) -> void:
	var line := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 24:
		var p0 := _rope(a, b, k / 24.0)
		var p1 := _rope(a, b, (k + 1) / 24.0)
		var up := Vector3(0, 0.015, 0)
		for v in [p0 - up, p1 - up, p1 + up, p0 - up, p1 + up, p0 + up]:
			st.add_vertex(v)
	line.mesh = st.commit()
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color("#3B3328")
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	line.material_override = lm
	add_child(line)
	var bulb := SphereMesh.new()
	bulb.radius = 0.07
	bulb.height = 0.14
	bulb.radial_segments = 8
	bulb.rings = 4
	var warm := StandardMaterial3D.new()
	warm.albedo_color = Color(1.0, 0.85, 0.55)
	warm.emission_enabled = true
	warm.emission = Color(1.0, 0.72, 0.38)
	warm.emission_energy_multiplier = 2.2
	bulb.material = warm
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bulb
	var n := int(a.distance_to(b) / 0.4)
	mm.instance_count = n
	for k in n:
		var p := _rope(a, b, (k + 0.5) / n) + Vector3(0, -0.09, 0)
		mm.set_instance_transform(k, Transform3D(Basis(), p))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


## 꽃 축제: 광장에 꽃잎이 흩날린다.
func _petals() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.06)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = mat
	p.mesh = quad
	p.amount = 60
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.position = Vector3(0, 4.0, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(7, 0.5, 7)
	p.direction = Vector3(0.3, -1, 0.1)
	p.spread = 30.0
	p.gravity = Vector3(0, -0.2, 0)
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 0.8
	p.angular_velocity_min = -120.0
	p.angular_velocity_max = 120.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color("#F7C6E0"), Color("#FFFFFF"), Color("#F2A7B8")])
	p.color_initial_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
