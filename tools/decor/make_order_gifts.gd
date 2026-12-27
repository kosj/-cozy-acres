extends Node3D
## 큰 주문(Requests.BIG)의 선물 네 가지 모델과 아이콘을 만든다: 바람개비, 연꽃 돌확, 국화 화분, 석등.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 256x256 res://tools/decor/make_order_gifts.tscn
## 결과: assets/models/decor/gift_*.scn, assets/ui/icons/deco_*.png (아이콘은 다시 --import 해야 게임에 보인다)
## 그림 파일 없이 버텍스 색만 쓴다(재질 하나, 그리기 한 번). 돌은 면마다 꺾이게, 꽃·항아리는 둥글게.
## 모델 공간: +Z 앞, +Y 위, 단위 m. "Spin" 으로 시작하는 노드는 게임에서 바람에 돈다(decor_piece.gd).

const OUT := "res://assets/models/decor/gift_%s.scn"
const ICON := "res://assets/ui/icons/deco_%s.png"

var _rng := RandomNumberGenerator.new()
var _st: SurfaceTool
var _mat: StandardMaterial3D


func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.resource_name = "gift"
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.roughness = 0.92
	_mat.metallic_specular = 0.25
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for id: String in ["pinwheels", "lotus", "mums", "stonelamp"]:
		_rng.seed = hash(id)
		var root: Node3D = call("_make_" + id)
		root.name = id.capitalize()
		for c in root.find_children("*", "", true, false):
			c.owner = root
		var scene := PackedScene.new()
		scene.pack(root)
		var err := ResourceSaver.save(scene, OUT % id, ResourceSaver.FLAG_COMPRESS)
		await _icon(root, ICON % id)
		print("%s: %s 삼각형 %d" % [id, error_string(err), _tris(root)])
		root.queue_free()
	get_tree().quit()


# ---------------------------------------------------------------- 네 가지

## 봄: 색종이 바람개비 셋. 높이와 색이 다르고, 흙을 채운 나무 상자에 꽂혀 있다.
func _make_pinwheels() -> Node3D:
	var root := Node3D.new()
	_begin()
	var wood := Color("#A8743F")
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0, 0.12, s * 0.2), Vector3(0.86, 0.22, 0.05), wood)
		_box(Vector3(s * 0.405, 0.12, 0), Vector3(0.05, 0.22, 0.36), wood.darkened(0.08))
	_box(Vector3(0, 0.1, 0), Vector3(0.78, 0.16, 0.36), Color("#6E4A30"))
	for k in 16:
		_blade(Vector3(_rng.randf_range(-0.36, 0.36), 0.17, _rng.randf_range(-0.14, 0.15)), _rng.randf_range(0.08, 0.16), Color("#79A640").lightened(_rng.randf() * 0.15))
	var spots := [[-0.27, 0.92, 0.02], [0.03, 1.28, -0.06], [0.29, 1.02, 0.05]]
	for p: Array in spots:
		_tube(Vector3(p[0], 0.15, p[2]), Vector3(p[0], p[1], p[2]), 0.017, 0.013, 6, Color("#E8D7AE"))
	_add(root, "Base")
	var papers := [[Color("#E0503F"), Color("#F6E3B4")], [Color("#F2B632"), Color("#4A7FC1")], [Color("#4E9A68"), Color("#F3A6B8")]]
	for i in 3:
		var p: Array = spots[i]
		_begin()
		var r: float = [0.25, 0.3, 0.24][i]
		for q in 4:
			_vane(q * TAU / 4.0, r, papers[i][0] if q % 2 == 0 else papers[i][1])
		_ball(Vector3(0, 0, 0.045), Vector3.ONE * 0.034, 8, 5, Color("#FFF4D6"))
		var mi := _add(root, "Spin%d" % i)
		# 위에서 내려다보는 카메라에 잘 보이도록 하늘 쪽으로 눕힌다
		mi.position = Vector3(p[0], p[1], p[2] + 0.05)
		mi.rotation_degrees = Vector3(-34, [-10, 4, 12][i], 0)
	return root


## 색종이 날개 하나: 가운데에서 뻗은 세모를 접어 앞면과 말린 면이 다르게 보이게 한다.
func _vane(a: float, r: float, c: Color) -> void:
	var at := func(ang: float, rad: float, z: float) -> Vector3:
		return Vector3(cos(a + ang) * rad, sin(a + ang) * rad, z)
	var o := Vector3(0, 0, 0.012)
	var tip: Vector3 = at.call(0.0, r, 0.0)
	var side: Vector3 = at.call(PI / 4.0, r * 0.74, 0.0)
	var fold: Vector3 = at.call(0.3, r * 0.42, 0.075)
	_st.set_smooth_group(-1)
	_tri(o, tip, side, c.darkened(0.16), c.darkened(0.05), c)
	_tri(o, side, fold, c.lightened(0.05), c.lightened(0.16), c.lightened(0.22))
	_tri(fold, side, tip, c.lightened(0.22), c.lightened(0.1), c)


## 여름: 물을 담은 돌확에 연잎과 연꽃
func _make_lotus() -> Node3D:
	var root := Node3D.new()
	_begin()
	var stone := Color("#96948A")
	_lathe([Vector2(0.27, 0.0), Vector2(0.31, 0.07), Vector2(0.27, 0.13), Vector2(0.4, 0.3), Vector2(0.475, 0.46), Vector2(0.475, 0.52),
		Vector2(0.4, 0.52), Vector2(0.385, 0.45)], 12, stone, true, 0.012, Color("#7F9A55"))
	_disc(Vector3(0, 0.462, 0), 0.4, 20, Color("#2F7FB8"), Color("#7CC6DF"))
	_add(root, "Bowl")
	_begin()
	var pads := [[-0.17, 0.1, 0.15, 0.4], [0.2, 0.14, 0.12, 2.6], [0.05, -0.23, 0.13, 4.4], [-0.24, -0.12, 0.09, 1.5]]
	for p: Array in pads:
		_pad(Vector3(p[0], 0.478, p[1]), p[2], p[3])
	_flower(Vector3(0.05, 0.485, 0.02), 0.155, Color("#F48FB0"), Color("#FFE3EC"))
	# 덜 핀 봉오리 하나
	_tube(Vector3(-0.18, 0.46, -0.14), Vector3(-0.2, 0.68, -0.16), 0.011, 0.01, 5, Color("#6E9A45"))
	_lathe([Vector2(0.0, 0.0), Vector2(0.045, 0.035), Vector2(0.048, 0.07), Vector2(0.0, 0.15)], 8, Color("#F2A0BC"), false, 0.0, Color("#E56E98"), Vector3(-0.2, 0.67, -0.16))
	_add(root, "Lotus")
	return root


func _pad(at: Vector3, r: float, cut: float) -> void:
	_st.set_smooth_group(-1)
	var n := 12
	for i in n - 1:
		var a := cut + TAU * (i + 0.5) / n
		var b := cut + TAU * (i + 1.5) / n
		var lift := 0.012
		_tri(at, at + Vector3(cos(b) * r, lift, sin(b) * r), at + Vector3(cos(a) * r, lift, sin(a) * r), Color("#A7CC63"), Color("#4F8F43"), Color("#5B9C48"))


## 겹꽃: 세 겹의 뾰족한 꽃잎과 노란 심
func _flower(at: Vector3, r: float, outer: Color, inner: Color) -> void:
	_st.set_smooth_group(-1)
	for ring in 3:
		var n := 9 - ring * 2
		var rad := r * (1.0 - ring * 0.2)
		var up := r * (0.42 + ring * 0.36)
		for i in n:
			var a := TAU * i / n + ring * 0.35
			var w := PI / n * 0.95
			var tip := at + Vector3(cos(a) * rad, up, sin(a) * rad)
			var l := at + Vector3(cos(a - w) * rad * 0.66, up * 0.42, sin(a - w) * rad * 0.66)
			var m := at + Vector3(cos(a + w) * rad * 0.66, up * 0.42, sin(a + w) * rad * 0.66)
			var mid := at + Vector3(cos(a) * rad * 0.62, up * 0.24, sin(a) * rad * 0.62)
			var base := at + Vector3(cos(a), 0, sin(a)) * rad * 0.12
			var c := inner.lerp(outer, 0.15 + ring * 0.12)
			_tri(base, l, mid, c, c, c.lightened(0.1))
			_tri(base, mid, m, c, c.lightened(0.1), c)
			_tri(mid, l, tip, c, c, outer)
			_tri(mid, tip, m, c, outer, c)
	_ball(at + Vector3(0, r * 0.5, 0), Vector3(r * 0.24, r * 0.2, r * 0.24), 8, 5, Color("#F7CF4A"))


## 가을: 옹기 화분 셋에 소복한 국화(2×1칸)
func _make_mums() -> Node3D:
	var root := Node3D.new()
	_begin()
	var pots := [[-0.62, 0.05, 1.0], [0.02, -0.06, 1.18], [0.64, 0.06, 0.95]]
	for p: Array in pots:
		var s: float = p[2]
		_lathe([Vector2(0.16, 0.0), Vector2(0.225, 0.13), Vector2(0.245, 0.24), Vector2(0.225, 0.3), Vector2(0.262, 0.315), Vector2(0.262, 0.35), Vector2(0.215, 0.35), Vector2(0.2, 0.31)].map(func(v: Vector2) -> Vector2: return v * s),
			14, Color("#8E5239"), false, 0.0, Color("#6B3A29"), Vector3(p[0], 0, p[1]))
	_add(root, "Pots")
	_begin()
	var tones := [[Color("#F3BE2C"), Color("#E0851F")], [Color("#FFF6E3"), Color("#F0CE7A")], [Color("#C65A8E"), Color("#8E3B78")]]
	for i in 3:
		var p: Array = pots[i]
		var s: float = p[2]
		var c := Vector3(p[0], 0.45 * s, p[1])
		_ball(c, Vector3(0.27, 0.2, 0.27) * s, 10, 6, Color("#55803A"))
		# 꽃송이를 반구에 고르게(황금각) 얹는다
		var n := 30
		for k in n:
			var y := 1.0 - (k + 0.5) / n * 1.02
			var rad := sqrt(maxf(1.0 - y * y, 0.0))
			var a := k * 2.39996
			var dir := Vector3(cos(a) * rad, y, sin(a) * rad)
			_mum(c + dir * Vector3(0.275, 0.215, 0.275) * s, dir, 0.088 * s, tones[i][0], tones[i][1])
	_add(root, "Mums")
	return root


## 국화 한 송이: 바깥쪽 꽃잎 고리와 도톰한 가운데
func _mum(at: Vector3, n: Vector3, r: float, c: Color, heart: Color) -> void:
	_st.set_smooth_group(-1)
	var x := n.cross(Vector3(0.31, 0.2, 0.93)).normalized()
	var y := n.cross(x)
	var tone := c.lightened(_rng.randf() * 0.1).darkened(_rng.randf() * 0.08)
	var k := 9
	for i in k:
		var a := TAU * i / k
		var b := TAU * (i + 0.5) / k
		var d := TAU * (i + 1.0) / k
		var tip := at + (x * cos(b) + y * sin(b)) * r
		var l := at + (x * cos(a) + y * sin(a)) * r * 0.62 + n * r * 0.3
		var m := at + (x * cos(d) + y * sin(d)) * r * 0.62 + n * r * 0.3
		_tri(l, tip, m, tone, tone.darkened(0.12), tone)
		_tri(at + n * r * 0.55, l, m, heart, tone, tone)


## 겨울: 여섯모 석등. 불창 안이 노랗고, 지붕에 눈이 조금 쌓여 있다(밤에는 LampGlow 가 켜진다).
func _make_stonelamp() -> Node3D:
	var root := Node3D.new()
	_begin()
	var stone := Color("#9C988C")
	var moss := Color("#8FA06A")
	_lathe([Vector2(0.0, 0.0), Vector2(0.4, 0.0), Vector2(0.4, 0.1), Vector2(0.33, 0.15), Vector2(0.2, 0.22), Vector2(0.0, 0.22)], 6, stone.darkened(0.06), true, 0.01, moss)
	_lathe([Vector2(0.13, 0.2), Vector2(0.105, 0.42), Vector2(0.13, 0.62)], 6, stone, true, 0.006, stone.darkened(0.12))
	_lathe([Vector2(0.13, 0.6), Vector2(0.3, 0.7), Vector2(0.3, 0.77), Vector2(0.0, 0.77)], 6, stone, true, 0.008, stone.darkened(0.14))
	# 불집: 기둥 여섯과 그 안의 불빛
	for i in 6:
		var a := TAU * i / 6.0
		var at := Vector3(cos(a) * 0.2, 0.92, sin(a) * 0.2)
		_box(at, Vector3(0.075, 0.32, 0.075), stone.lightened(0.04), -a)
	_lathe([Vector2(0.155, 0.77), Vector2(0.155, 1.07)], 6, Color("#FFD27A"), true, 0.0, Color("#F7A63C"))
	# 지붕: 처마가 살짝 들린 여섯모
	_lathe([Vector2(0.0, 1.06), Vector2(0.27, 1.06), Vector2(0.42, 1.12), Vector2(0.4, 1.16), Vector2(0.2, 1.27), Vector2(0.09, 1.36), Vector2(0.0, 1.36)], 6, stone.lightened(0.05), true, 0.006, stone.darkened(0.1))
	_lathe([Vector2(0.37, 1.18), Vector2(0.2, 1.285), Vector2(0.1, 1.375), Vector2(0.0, 1.385)], 6, Color("#F4F8FC"), true, 0.004, Color("#D7E4F0"))
	_ball(Vector3(0, 1.43, 0), Vector3(0.07, 0.085, 0.07), 8, 6, stone)
	_add(root, "Lamp")
	return root


# ---------------------------------------------------------------- 모양 만들기

func _begin() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)


func _add(root: Node3D, id: String) -> MeshInstance3D:
	_st.generate_normals()
	_st.index()
	var mesh := _st.commit()
	mesh.surface_set_material(0, _mat)
	var mi := MeshInstance3D.new()
	mi.name = id
	mi.mesh = mesh
	root.add_child(mi)
	return mi


func _tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	for v: Array in [[a, ca], [b, cb], [c, cc]]:
		_st.set_color(v[1])
		_st.add_vertex(v[0])


## 바깥에서 볼 때 시계 방향인 네모(Godot 앞면)
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color) -> void:
	_tri(a, b, c, ca, ca, cb)
	_tri(a, c, d, ca, cb, cb)


func _box(at: Vector3, size: Vector3, c: Color, turn := 0.0) -> void:
	_st.set_smooth_group(-1)
	var basis := Basis(Vector3.UP, turn)
	for axis in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := n.cross(u)
			var h := size * 0.5
			var p := func(x: float, y: float) -> Vector3:
				return at + basis * ((n + u * x + v * y) * h)
			var shade := c.lightened(0.1) if n.y > 0.5 else c.darkened(0.04 + 0.05 * axis)
			_quad(p.call(-1, -1), p.call(-1, 1), p.call(1, 1), p.call(1, -1), shade, shade.lightened(0.04))


## 돌려 깎기: profile 은 (반지름, 높이). flat 이면 면이 꺾여 보이고 rough 만큼 우둘투둘하다. low 는 아래쪽 색.
func _lathe(profile: Array, sides: int, c: Color, flat: bool, rough: float, low: Color, at := Vector3.ZERO) -> void:
	var rings: Array = []
	var top: float = profile.map(func(v: Vector2) -> float: return v.y).max()
	var bottom: float = profile.map(func(v: Vector2) -> float: return v.y).min()
	for p: Vector2 in profile:
		var ring: Array = []
		for i in sides:
			var a := TAU * i / sides
			var r := p.x + (_rng.randf_range(-rough, rough) if p.x > 0.0 else 0.0)
			ring.append(at + Vector3(cos(a) * r, p.y + (_rng.randf_range(-rough, rough) * 0.5 if p.y > 0.0 else 0.0), sin(a) * r))
		rings.append(ring)
	for k in rings.size() - 1:
		# 위로 크게 꺾이는 곳(테두리 등)은 다른 묶음으로 나눠 모서리를 살린다
		_st.set_smooth_group(-1 if flat else k)
		for i in sides:
			var j := (i + 1) % sides
			var h0: float = (profile[k].y - bottom) / maxf(top - bottom, 0.001)
			var h1: float = (profile[k + 1].y - bottom) / maxf(top - bottom, 0.001)
			var tint := _rng.randf_range(-0.035, 0.035) if flat else 0.0
			var c0 := _shift(low.lerp(c, smoothstep(0.0, 0.45, h0)), tint)
			var c1 := _shift(low.lerp(c, smoothstep(0.0, 0.45, h1)), tint)
			_quad(rings[k][j], rings[k][i], rings[k + 1][i], rings[k + 1][j], c0, c1)


func _shift(c: Color, by: float) -> Color:
	return Color(clampf(c.r + by, 0, 1), clampf(c.g + by, 0, 1), clampf(c.b + by, 0, 1))


func _disc(at: Vector3, r: float, sides: int, mid: Color, rim: Color) -> void:
	_st.set_smooth_group(-1)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		_tri(at, at + Vector3(cos(a), 0, sin(a)) * r, at + Vector3(cos(b), 0, sin(b)) * r, mid, rim, rim)


func _ball(at: Vector3, r: Vector3, sides: int, rings: int, c: Color) -> void:
	_st.set_smooth_group(100)
	var p := func(i: int, k: int) -> Vector3:
		var v := PI * k / rings
		var u := TAU * i / sides
		return at + Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u)) * r
	for k in rings:
		var c0 := c.lightened(0.12 * (1.0 - float(k) / rings)).darkened(0.2 * k / rings)
		var c1 := c.lightened(0.12 * (1.0 - float(k + 1) / rings)).darkened(0.2 * (k + 1) / rings)
		for i in sides:
			_quad(p.call(i, k), p.call(i + 1, k), p.call(i + 1, k + 1), p.call(i, k + 1), c0, c1)


func _tube(a: Vector3, b: Vector3, r0: float, r1: float, sides: int, c: Color) -> void:
	_st.set_smooth_group(101)
	for i in sides:
		var u := TAU * i / sides
		var v := TAU * (i + 1) / sides
		var d0 := Vector3(cos(u), 0, sin(u))
		var d1 := Vector3(cos(v), 0, sin(v))
		_quad(a + d1 * r0, a + d0 * r0, b + d0 * r1, b + d1 * r1, c.darkened(0.12), c)


func _blade(at: Vector3, h: float, c: Color) -> void:
	_st.set_smooth_group(-1)
	var a := _rng.randf() * TAU
	var s := Vector3(cos(a), 0, sin(a)) * 0.014
	_tri(at - s, at + Vector3(s.z, 0, -s.x) * 2.0 + Vector3(0, h, 0), at + s, c.darkened(0.2), c.lightened(0.15), c.darkened(0.2))


# ---------------------------------------------------------------- 아이콘

func _icon(model: Node3D, path: String) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.86, 0.87, 0.95)
	env.environment.ambient_light_energy = 0.75
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 32, 0)
	sun.light_energy = 0.95
	vp.add_child(sun)
	vp.add_child(model)
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = box.size.length() * 0.92
	vp.add_child(cam)
	cam.look_at_from_position(box.get_center() + Vector3(0.62, 0.55, 0.78) * 4.0, box.get_center())
	cam.current = true
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	# 그림 둘레 빈 곳을 잘라 정사각으로 맞춘 뒤 줄인다
	var used := img.get_used_rect()
	var side := int(maxi(used.size.x, used.size.y) * 1.08)
	var sq := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	sq.blit_rect(img, used, (Vector2i(side, side) - used.size) / 2)
	sq.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	sq.save_png(path)
	vp.remove_child(model)
	vp.queue_free()


func _tris(n: Node) -> int:
	var t := 0
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		t += mi.mesh.surface_get_array_index_len(0) / 3
	return t
