extends Location
## 들꽃 마을. 분수 광장을 가운데 두고 잡화점(미라·하늘), 바우의 집, 솔의 집이 둘러싼다.
## 북쪽 길이 농장으로 이어진다.
## 건물·소품·일과 표식·마을 사람을 코드로 세운다. 모델 파일이 아직 없으면 색 상자로 대신한다.

const TREE := preload("res://assets/models/trees/tree_oak.glb")
## 표지판 글씨: 손으로 쓴 간판 느낌(UI 손글씨와 같은 글꼴).
const FONT := preload("res://assets/fonts/Gaegu-Bold.ttf")
const MODELS := "res://assets/models/"

## 건물: 모델, 위치, 방향(도), 충돌 상자, 모델이 없을 때 색
const BUILDINGS := [
	{"model": "buildings/bld_general_store.glb", "pos": Vector3(-9.5, 0, -7.0), "yaw": 0.0, "box": Vector3(7.0, 4.5, 6.4), "color": Color(0.42, 0.66, 0.62)},
	{"model": "buildings/bld_cottage_a.glb", "pos": Vector3(9.5, 0, -6.6), "yaw": 0.0, "box": Vector3(5.4, 4.0, 5.4), "color": Color(0.93, 0.84, 0.55)},
	# 솔의 집은 모델 문이 +X 쪽이라 -90° 돌려 문이 남쪽(화면 앞)을 보게 한다. 상자는 모델 기준 크기.
	{"model": "buildings/bld_cottage_b.glb", "pos": Vector3(13.5, 0, 5.2), "yaw": -90.0, "box": Vector3(5.2, 4.0, 6.6), "color": Color(0.72, 0.72, 0.7)},
	# 윤슬의 국숫집: 광장 남서쪽, 차양이 광장을 보게
	{"model": "buildings/bld_noodle_shop.glb", "pos": NOODLE_POS, "yaw": NOODLE_YAW, "box": Vector3(3.4, 3.0, 2.6), "color": Color(0.55, 0.7, 0.85)},
]
const NOODLE_POS := Vector3(-12.6, 0, 6.4)
const NOODLE_YAW := 30.0
## 소품: 모델, 위치, 방향(도), 충돌 상자(ZERO = 없음)
const PROPS := [
	{"model": "props/prop_fountain.glb", "pos": Vector3(0, 0, 0), "yaw": 0.0, "box": Vector3.ZERO, "radius": 1.75},
	# 벤치는 광장 북쪽에서 분수와 화면 쪽(남쪽)을 함께 보게 둔다. 앉은 사람 얼굴이 카메라에 보인다.
	{"model": "props/prop_bench.glb", "pos": Vector3(-4.8, 0, -4.4), "yaw": 47.0, "box": Vector3(1.8, 0.8, 0.7)},
	{"model": "props/prop_bench.glb", "pos": Vector3(4.8, 0, -4.4), "yaw": -47.0, "box": Vector3(1.8, 0.8, 0.7)},
	# 가로등: 광장 네 귀퉁이(건물 벽과 겹치지 않게)와 북쪽 길.
	{"model": "props/prop_lamp_post.glb", "pos": Vector3(-4.8, 0, -6.8), "yaw": 0.0, "box": Vector3(0.4, 2.5, 0.4)},
	{"model": "props/prop_lamp_post.glb", "pos": Vector3(5.6, 0, -6.4), "yaw": 0.0, "box": Vector3(0.4, 2.5, 0.4)},
	{"model": "props/prop_lamp_post.glb", "pos": Vector3(-6.8, 0, 5.8), "yaw": 0.0, "box": Vector3(0.4, 2.5, 0.4)},
	{"model": "props/prop_lamp_post.glb", "pos": Vector3(6.8, 0, 5.8), "yaw": 0.0, "box": Vector3(0.4, 2.5, 0.4)},
	{"model": "props/prop_lamp_post.glb", "pos": Vector3(-1.7, 0, -13.0), "yaw": 0.0, "box": Vector3(0.4, 2.5, 0.4)},
	{"model": "props/prop_notice_board.glb", "pos": Vector3(3.6, 0, -8.6), "yaw": 0.0, "box": Vector3(1.8, 2.0, 0.5)},
	{"model": "props/prop_signpost.glb", "pos": Vector3(2.2, 0, -18.5), "yaw": 0.0, "box": Vector3(0.4, 1.8, 0.4)},
	# 가게 앞 진열대. 진열창 앞(문 왼쪽)에 두고, 미라는 진열대 오른쪽(문 쪽)에 서서 카메라에 보이게 한다.
	{"model": "props/prop_seed_stand.glb", "pos": Vector3(-11.4, 0, -1.6), "yaw": 0.0, "box": Vector3(1.8, 0.9, 0.9)},
	# 빨간 우체통: 북쪽 길 들머리(도담이 아침마다 편지를 걷어 간다)
	{"model": "props/prop_postbox.glb", "pos": Vector3(-2.6, 0, -9.2), "yaw": 15.0, "box": Vector3(0.6, 1.3, 0.5)},
]
## 마을 사람이 피해 가는 둥근 장애물 (x, z, 반지름)
const OBSTACLES: Array[Vector3] = [
	Vector3(0, 0, 1.8), Vector3(3.6, -8.6, 1.0), Vector3(-4.8, -4.4, 1.0), Vector3(4.8, -4.4, 1.0), Vector3(-11.4, -1.6, 1.1),
	Vector3(-12.6, 6.4, 1.9), Vector3(-2.6, -9.2, 0.6),
]
## 일과 표식: 이름 → [위치, 바라보는 방향(도, 0 = 남쪽/화면 앞)]
## 오래 서 있는 자리는 얼굴이 카메라 쪽(0 ± 60°)이나 옆모습(±90°)이 보이게 둔다. 문 표식은 문 바로 앞.
const MARKERS := {
	&"StoreDoor": [Vector3(-7.6, 0, -2.9), 0.0],
	&"StoreCounter": [Vector3(-9.6, 0, -2.3), -15.0],
	&"StoreAwning": [Vector3(-6.3, 0, -3.0), 0.0],
	&"CottageADoor": [Vector3(8.7, 0, -3.0), 0.0],
	&"CottageAPorch": [Vector3(10.6, 0, -3.1), 0.0],
	&"Woodpile": [Vector3(12.9, 0, -2.4), 90.0],
	&"CottageBDoor": [Vector3(13.8, 0, 8.6), 0.0],
	&"FlowerBed": [Vector3(10.6, 0, 9.0), 20.0],
	&"FountainNorth": [Vector3(0, 0, -2.6), 0.0],
	&"FountainSouth": [Vector3(0.4, 0, 2.6), 15.0],
	&"PaintSpot": [Vector3(5.6, 0, -1.6), -90.0],
	&"TownGate": [Vector3(0.9, 0, -16.5), -90.0],
	&"NoticeBoard": [Vector3(2.3, 0, -8.1), 90.0],
	&"BenchWest": [Vector3(-4.2, 0, -3.8), 47.0],
	&"BenchEast": [Vector3(4.2, 0, -3.8), -47.0],
	# 국숫집: 윤슬은 차양 아래 계산대 안쪽, 손님(도담의 점심)은 계산대 앞
	&"NoodleCounter": [Vector3(-12.05, 0, 7.35), 30.0],
	&"NoodleDoor": [Vector3(-12.9, 0, 5.9), 30.0],
	&"NoodleGuest": [Vector3(-10.6, 0, 8.3), -150.0],
	&"PostboxFront": [Vector3(-1.8, 0, -8.5), 0.0],
	&"SquareWest": [Vector3(-3.2, 0, 2.4), 60.0],
	&"SquareEast": [Vector3(3.4, 0, 2.2), -60.0],
	# 정자(마을 가꾸기, TownProjects): 오후에 쉬러 오는 자리
	&"Pavilion": [Vector3(6.2, 0, 10.5), 10.0],
	&"PavilionB": [Vector3(7.6, 0, 10.9), -30.0],
}
## 정자 자리(다 지으면 보인다)
const PAVILION_POS := Vector3(6.9, 0, 10.6)
## 마을 가꾸기 소품: [모델, 자리, 방향]
const PROJECT_PROPS := {
	&"flowers": [["decor/prop_lantern.glb", Vector3(-7.6, 0, 0.8), 90.0], ["decor/prop_lantern.glb", Vector3(7.6, 0, 0.8), -90.0],
		["decor/prop_lantern.glb", Vector3(-2.4, 0, 7.8), 160.0], ["decor/prop_lantern.glb", Vector3(2.4, 0, 7.8), -160.0]],
	&"gate": [["decor/prop_sotdae.glb", Vector3(-1.3, 0, -14.6), 10.0], ["decor/prop_sotdae.glb", Vector3(3.2, 0, -14.6), -10.0],
		["decor/prop_cairn.glb", Vector3(-2.8, 0, -13.2), 0.0], ["decor/prop_jangdok.glb", Vector3(-15.2, 0, 3.6), 60.0]],
}
const TREE_SPOTS := [
	Vector3(-18, 0, -21), Vector3(-13, 0, -22), Vector3(-6, 0, -21), Vector3(6, 0, -21), Vector3(13, 0, -22), Vector3(18, 0, -20),
	Vector3(-19, 0, -13), Vector3(19, 0, -12), Vector3(-20, 0, -4), Vector3(20, 0, -3), Vector3(-19, 0, 6), Vector3(19, 0, 13),
	Vector3(-16, 0, 13), Vector3(-8, 0, 14), Vector3(7, 0, 14), Vector3(-15, 0, -14), Vector3(15, 0, -15),
]


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for b: Dictionary in BUILDINGS:
		_spawn_building(b)
	for p: Dictionary in PROPS:
		var scene := _model(p["model"])
		var body := spawn_prop($Props, scene, p["pos"], p["yaw"], p["box"])
		if p.has("radius"):
			var shape := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = p["radius"]
			cyl.height = 1.2
			shape.shape = cyl
			shape.position.y = 0.6
			body.add_child(shape)
		if scene == null:
			body.add_child(_placeholder_box(p["box"] if p["box"] != Vector3.ZERO else Vector3.ONE, Color(0.6, 0.52, 0.44)))
		elif String(p["model"]).contains("lamp_post"):
			_add_lamp_glow(body)
		elif String(p["model"]).contains("fountain"):
			# 흐르는 물(물낯·물줄기·물방울). 겨울에는 언다.
			body.add_child(FountainWater.new())
	for t: Vector3 in TREE_SPOTS:
		spawn_tree($Props, TREE, t, rng)
	_build_projects()
	_dress()
	# 축제 날: 광장 장식(Festivals). 혼례 날에는 혼례 장식(Romance).
	if Festivals.is_today():
		add_child(FestivalDecor.new(Festivals.today()["id"]))
	elif Romance.wedding_today():
		add_child(FestivalDecor.new(&"wedding"))
	# 진열대 차양 위 작은 간판, 갈림길 팻말. 카메라(위 52°)에서 읽히게 뒤로 눕힌다.
	_add_sign(tr("잡화점\n9시~17시"), Vector3(-11.4, 2.75, -1.25), 0.32)
	_add_sign(tr("국숫집\n9시 반~20시"), NOODLE_POS + Vector3(1.4, 3.3, 2.0), 0.3)
	_add_sign(tr("농장 가는 길"), Vector3(1.5, 2.4, -18.5), 0.36)  # 팻말(높이 1.8) 위에 띄워 판자와 겹치지 않게
	# 게시판 앞: 주민 부탁(Requests)
	var board := Node3D.new()
	board.name = "NoticeBoard"
	board.set_script(preload("res://src/world/notice_board.gd"))
	board.position = Vector3(3.6, 0, -7.8)
	$Props.add_child(board)
	for id: StringName in MARKERS:
		var m := Marker3D.new()
		m.name = String(id)
		m.position = MARKERS[id][0]
		m.rotation_degrees.y = MARKERS[id][1]
		$Markers.add_child(m)
	for data: NpcData in Relationships.npcs.values():
		var npc := Npc.new()
		npc.data = data
		npc.markers = $Markers
		npc.obstacles = OBSTACLES
		$Npcs.add_child(npc)
	if Romance.wedding_today() and not Festivals.is_today():
		_wedding.call_deferred()


## 마을 가꾸기(TownProjects)로 생긴 것들. 다 모인 다음 날부터 보인다.
func _build_projects() -> void:
	for id: StringName in PROJECT_PROPS:
		if not TownProjects.is_built(id):
			continue
		for p: Array in PROJECT_PROPS[id]:
			var scene := _model(p[0])
			var body := spawn_prop($Props, scene, p[1], p[2], Vector3(0.5, 1.4, 0.5))
			if String(p[0]).contains("lantern"):
				body.add_child(LampGlow.new(1.35, 0.8, 3.6))
	if TownProjects.is_built(&"pavilion"):
		var scene := _model("buildings/bld_pavilion.glb")
		var body := spawn_prop($Props, scene, PAVILION_POS, 0.0, Vector3.ZERO)
		# 기둥 여섯 개만 막는다(안으로 들어가 앉을 수 있게)
		for i in 6:
			var a := TAU * i / 6.0 + PI / 6.0
			var shape := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.2
			cyl.height = 2.4
			shape.shape = cyl
			shape.position = Vector3(cos(a) * 1.95, 1.2, sin(a) * 1.95)
			body.add_child(shape)
		body.add_child(LampGlow.new(2.4, 1.2, 5.0))


# ---------------------------------------------------------------- 혼례

## 혼례 자리(광장 분수 남쪽)
const WEDDING_SPOT := Vector3(0.0, 0.0, 4.4)


## 혼례 날 마을에 오면: 주민들이 분수 둘레에 모이고, 솔이 혼례를 열고, 두 사람이 맞절하고, 모두 축하한다.
func _wedding() -> void:
	await get_tree().create_timer(0.8).timeout
	if not is_inside_tree() or not Romance.wedding_today() or GameClock.minutes >= 21 * 60:
		return
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs == null:
		return
	var partner := Relationships.npc(Romance.partner)
	var host := Relationships.npc(&"sol")
	# 분수 남쪽에 모인다(바로 옮겨 세운다): 솔이 분수를 등지고 서고, 두 사람이 솔을 마주 보고,
	# 이웃들은 양옆에 반원으로 선다(카메라가 남쪽에서 보므로 앞을 가리지 않게).
	var center := WEDDING_SPOT
	var guests: Array = $Npcs.get_children()
	var others: Array = guests.filter(func(n: Npc) -> bool: return n.data.id != Romance.partner and n.data.id != &"sol")
	for n: Npc in guests:
		n.visible = true
		var pos := center + Vector3(0, 0, -1.5)
		var look := Vector3.BACK
		if n.data.id == Romance.partner:
			pos = center + Vector3(0.55, 0, 0.0)
			look = Vector3.FORWARD
		elif n.data.id != &"sol":
			var k := others.find(n)
			var side := -1.0 if k % 2 == 0 else 1.0
			var row := float(k / 2)
			pos = center + Vector3(side * (2.3 + row * 0.35), 0, -0.9 + row * 1.0)
			look = center - pos
		n.call("stand_at", pos, look)
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player:
		player.global_position = center + Vector3(-0.55, 0, 0.0)
		player.call("face_direction", Vector3.FORWARD)
		# 대화 중에는 게임이 멈춰 카메라가 따라오지 않으니 바로 옮겨 둔다
		var rig := get_node_or_null("CameraRig") as Node3D
		if rig:
			rig.global_position = player.global_position
	AudioDirector.play_ui("ui_quest_done")
	for line in Dialogue.lines(&"sol", "wedding_open"):
		await dialogs.show_dialogue(host, line.replace("{npc}", tr(partner.display_name)))
	for line in Dialogue.lines(partner.id, "wedding_vow"):
		await dialogs.show_dialogue(partner, line)
	for line in Dialogue.lines(&"sol", "wedding_close"):
		await dialogs.show_dialogue(host, line.replace("{npc}", tr(partner.display_name)))
	_confetti()
	AudioDirector.play_ui("ui_quest_done")
	Romance.finish_wedding()
	EventBus.toast.emit(tr("%s와(과) 혼례를 올렸어요! 내일부터 농장에서 함께 살아요") % tr(partner.display_name))
	for n: Npc in guests:
		n.call("resume_day")


func _confetti() -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 80
	p.lifetime = 3.0
	p.explosiveness = 0.8
	p.position = WEDDING_SPOT + Vector3(0, 3.0, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.5
	p.direction = Vector3.UP
	p.spread = 60.0
	p.gravity = Vector3(0, -1.2, 0)
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.5
	var q := QuadMesh.new()
	q.size = Vector2(0.12, 0.08)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	q.material = m
	p.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color("#E8574A"))
	g.add_point(0.25, Color("#F2C230"))
	g.add_point(0.5, Color("#3F7FD0"))
	g.add_point(0.75, Color("#FFFFFF"))
	g.set_color(1, Color("#5FA34A"))
	p.color_initial_ramp = g
	p.angular_velocity_min = -300.0
	p.angular_velocity_max = 300.0
	add_child(p)
	p.emitting = true


## 가로등 불빛: 밤에만 켜진다. 실제 조명은 웹(Compatibility)에서 물체마다 패스가 늘어 비싸서 쓰지 않고,
## 등불 자리의 빛무리(카메라를 보는 사각형)와 땅에 비친 빛 웅덩이를 더하기 섞기(ADD)로 그린다.
## 낮에는 숨겨서 드로우콜을 쓰지 않는다.
const LAMP_HEIGHT := 2.2
const LAMP_COLOR := Color(1.0, 0.72, 0.38)
var _lamp_halo_mat: StandardMaterial3D
var _lamp_pool_mat: StandardMaterial3D
var _lamp_nodes: Array[Node3D] = []


func _glow_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.35))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex


func _glow_material(billboard: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = _glow_texture()
	m.disable_receive_shadows = true
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.no_depth_test = true
	return m


func _add_lamp_glow(body: Node3D) -> void:
	if _lamp_halo_mat == null:
		_lamp_halo_mat = _glow_material(true)
		_lamp_pool_mat = _glow_material(false)
	var root := Node3D.new()
	var halo := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.1)
	halo.mesh = quad
	halo.material_override = _lamp_halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.position.y = LAMP_HEIGHT
	root.add_child(halo)
	var pool := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(5.5, 5.5)
	pool.mesh = plane
	pool.material_override = _lamp_pool_mat
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.position.y = 0.03
	root.add_child(pool)
	root.visible = false
	body.add_child(root)
	_lamp_nodes.append(root)


func _process(_delta: float) -> void:
	if _lamp_halo_mat == null:
		return
	# 해 질 녘(18:00 무렵)부터 켜지고, 비 오는 날은 낮에도 은은하게 켠다.
	var night := DayLighting.night_amount(GameClock.get_day_fraction(), 1.0 if World.is_raining() else 0.0)
	var on := night > 0.01
	for n in _lamp_nodes:
		n.visible = on
	if on:
		_lamp_halo_mat.albedo_color = Color(LAMP_COLOR, 0.9 * night)
		_lamp_pool_mat.albedo_color = Color(LAMP_COLOR, 0.6 * night)


func _model(path: String) -> PackedScene:
	var full := MODELS + path
	return ResKeep.load_kept(full) as PackedScene if ResourceLoader.exists(full) else null


func _spawn_building(b: Dictionary) -> void:
	var scene := _model(b["model"])
	var box: Vector3 = b["box"]
	var body := spawn_prop($Props, scene, b["pos"], b["yaw"], box)
	if scene:
		return
	# 모델이 아직 없을 때: 벽(상자) + 지붕(삼각기둥)
	body.add_child(_placeholder_box(Vector3(box.x, box.y * 0.62, box.z), b["color"]))
	var roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(box.x + 0.6, box.y * 0.42, box.z + 0.6)
	roof.mesh = prism
	roof.position.y = box.y * 0.62 + box.y * 0.21
	roof.rotation_degrees.y = 90.0
	roof.scale = Vector3(box.z / box.x, 1.0, box.x / box.z) if box.x > box.z else Vector3.ONE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.66, 0.32, 0.26)
	roof.material_override = mat
	body.add_child(roof)


func _placeholder_box(size: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position.y = size.y * 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mi.material_override = mat
	return mi


func _add_sign(text: String, pos: Vector3, size: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = FONT
	label.font_size = 64
	label.pixel_size = size / 64.0
	label.position = pos
	label.modulate = Color(0.98, 0.94, 0.84)
	label.outline_modulate = Color(0.28, 0.18, 0.12)
	label.outline_size = 14
	label.double_sided = false
	# 조명을 받게 해서 밤에는 간판도 같이 어두워진다(혼자 빛나 보이지 않게).
	label.shaded = true
	label.rotation_degrees.x = -35.0
	$Props.add_child(label)


## 꽃·덤불·숲 가장자리. 마을 사람이 다니는 길과 일과 자리, 건물 앞은 비운다.
## 덤불은 사람이 지나가지 않는 건물 옆·뒤와 맵 가장자리에만 둔다(부딪힘이 있다).
func _dress() -> void:
	var d := Decor.new()
	d.name = "Decor"
	d.setup(self)
	for o: Vector3 in OBSTACLES:
		d.avoid_circles.append(Vector3(o.x, o.y, o.z + 0.2))
	for t: Vector3 in TREE_SPOTS:
		d.avoid_circles.append(Vector3(t.x, t.z, 0.9))
	for id: StringName in MARKERS:
		if id != &"FlowerBed":
			var m: Vector3 = MARKERS[id][0]
			d.avoid_circles.append(Vector3(m.x, m.z, 0.7))
	for b: Dictionary in BUILDINGS:
		var size: Vector3 = b["box"]
		if absf(b["yaw"]) > 45.0:
			size = Vector3(size.z, size.y, size.x)
		var pos: Vector3 = b["pos"]
		d.avoid_rects.append(Rect2(pos.x - size.x * 0.5, pos.z - size.z * 0.5, size.x, size.z))

	# 솔의 꽃밭(솔이 물 주러 오는 자리)
	d.flowers(Vector2(10.4, 10.2), 1.4, 30, 101, [Decor.Kind.COSMOS, Decor.Kind.BUTTERCUP, Decor.Kind.DAISY])
	d.flowers(Vector2(12.2, 10.6), 0.8, 10, 102, [Decor.Kind.VIOLET, Decor.Kind.COSMOS])
	# 광장 둘레 꽃무리(길 사이사이)
	for c: Vector3 in [Vector3(-8.4, 2.6, 1.2), Vector3(-5.2, 7.4, 1.1), Vector3(4.4, 7.8, 1.0), Vector3(8.6, 1.2, 1.0),
			Vector3(-3.6, -8.4, 0.9), Vector3(-8.2, -1.4, 0.6)]:
		d.flowers(Vector2(c.x, c.y), c.z, int(c.z * 13.0), int(c.x * 17.0 + c.y * 5.0))
	# 가게 모퉁이와 집 옆
	d.flowers(Vector2(-13.8, -3.2), 0.9, 10, 111, [Decor.Kind.DAISY, Decor.Kind.BUTTERCUP])
	d.bush_line(Vector2(-13.8, -9.4), Vector2(-13.8, -5.0), 1.5, 112, 0.15)
	d.bush_line(Vector2(12.9, -8.8), Vector2(12.9, -5.2), 1.6, 113, 0.15)
	d.bush_line(Vector2(17.3, 3.0), Vector2(17.3, 7.4), 1.5, 114, 0.15)
	# 들판 군데군데
	for c: Vector3 in [Vector3(-16, -6, 2.0), Vector3(-15, 10, 2.0), Vector3(16, -12, 1.8), Vector3(-10, -17, 1.8),
			Vector3(10, -18, 1.8), Vector3(-6, 12, 1.4), Vector3(17, 0, 1.4), Vector3(5, 13, 1.3)]:
		d.flowers(Vector2(c.x, c.y), c.z, int(c.z * 11.0), int(c.x * 23.0 + c.y * 3.0))
	# 북쪽 문 양옆 덤불과 맵 가장자리
	var r := bounds
	d.bush_line(Vector2(r.position.x + 2.0, r.position.y + 0.7), Vector2(-2.2, r.position.y + 0.7), 2.2, 121)
	d.bush_line(Vector2(2.2, r.position.y + 0.7), Vector2(r.end.x - 2.0, r.position.y + 0.7), 2.2, 122)
	d.bush_line(Vector2(r.position.x + 0.7, r.position.y + 2.0), Vector2(r.position.x + 0.7, r.end.y - 1.0), 2.4, 123)
	d.bush_line(Vector2(r.end.x - 0.7, r.position.y + 2.0), Vector2(r.end.x - 0.7, r.end.y - 1.0), 2.4, 124)
	d.tree_ring(r, 7.5, 3.7, 131, [Rect2(-3.0, r.position.y - 20.0, 6.0, 21.0), Rect2(-2.5, r.end.y - 1.0, 5.0, 20.0)])
	d.build()
	add_child(d)
