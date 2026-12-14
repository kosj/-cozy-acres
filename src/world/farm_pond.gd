class_name FarmPond
extends StaticBody3D
## 농장 연못(낚시터). 2026-12: 반지름 2.4m 동그란 웅덩이를 낚시터처럼 넓히고 잔교를 놓았다(넓이 약 3.5배).
##
## 모양은 원에 물결 세 개를 더한 극좌표 꼴 r(θ) = RADIUS·(1 + Σ 세기·cos(k·(θ − 각도))).
## 물 메시·물 셰이더(pond_water)·물 칸(water_cells)·부딪힘·풀과 꽃 비우기가 모두 이 식(radius_at)을 따른다.
## 남쪽 물가에서 북쪽(연못 가운데)으로 잔교가 뻗어 있다. 카메라가 남쪽 위에서 보므로 잔교 끝에 서면
## 플레이어 등 너머로 연못 전체가 보인다. 잔교 위는 데크 높이(DECK_Y)로 걷고, 물가 쪽은 완만한 오르막이다.
## 물가: 젖은 흙 띠(셰이더), 갈대·부들 무리, 연잎과 연꽃, 서쪽 물가의 벤치.
## 계절: 겨울엔 얼고(잔교 앞에 얼음 구멍), 연잎은 봄~가을, 연꽃은 봄·여름. 갈대 색은 계절 풀색을 따른다.

const CENTER := Vector3(-6.3, 0.0, 7.6)
const RADIUS := 4.25
## 가장자리 물결 [k, 세기, 각도(도)]. 각도는 +x 에서 +z(남쪽) 쪽으로 잰다.
const WAVES := [[2, 0.07, 95.0], [3, 0.065, 150.0], [4, 0.03, 10.0]]
## 물가 흙 띠 너비(m), 물 표면 높이
const BANK := 0.55
const WATER_Y := 0.03
## 부딪힘은 물가에서 이만큼 안쪽(몸 반지름 0.3 → 발끝이 물가에 닿는다)
const WALL_IN := 0.2
## 물 칸: 칸 가운데가 물가에서 이만큼 바깥까지(물가에 서면 바로 앞 칸이 물)
const CELL_MARGIN := 0.4
## 잔교: 남쪽 물가(θ = 90°)에서 연못 가운데 쪽으로. 머리(다 올라선 곳)는 물가에서 DOCK_OUT 바깥.
const DOCK_ANGLE := 90.0
const DOCK_LEN := 2.9
const DOCK_W := 1.3
const DOCK_OUT := 0.25
const DECK_Y := 0.12
const RAMP := 0.7
const SEGMENTS := 128
## 벤치: 서쪽 물가에서 연못을 보고 앉는 자리. 물가와 벤치 사이로 넉넉히 지나가게 물가에서 1.9m 물러나 있다
## (처음엔 1.15m 라 틈이 1m 남짓이었고, 따라오던 강아지와 함께 끼는 일이 있었다).
const BENCH := preload("res://assets/models/props/prop_bench.glb")
const BENCH_ANGLE := 200.0
const BENCH_OUT := 1.9
## 벤치 부딪힘 상자: 모델 크기(1.8 x 1.31 x 1.07)에 맞춘다
const BENCH_SIZE := Vector3(1.75, 0.8, 0.95)
const WATER_SHADER := preload("res://assets/shaders/pond_water.gdshader")
const REED_SHADER := preload("res://assets/shaders/pond_reeds.gdshader")
const WOOD_SHADER := preload("res://assets/shaders/pond_wood.gdshader")
## 갈대 무리 [각도(도), 갈대 수, 부들 수]
const REEDS := [[140.0, 7, 1], [176.0, 5, 0], [232.0, 9, 2], [262.0, 6, 1], [318.0, 8, 2], [20.0, 6, 1], [52.0, 5, 0], [116.0, 7, 2]]
## 연잎 무리 [각도(도), 물가에서 안쪽(m), 잎 수, 연꽃 수]
const PADS := [[30.0, 1.0, 4, 1], [160.0, 1.2, 5, 1], [240.0, 0.9, 3, 0], [300.0, 1.3, 4, 1]]

const WOOD := Color(0.6, 0.44, 0.28)
const WOOD_DARK := Color(0.38, 0.28, 0.19)

var _mat: ShaderMaterial
var _pads: MeshInstance3D
var _lilies: MeshInstance3D


func _ready() -> void:
	add_to_group(&"pond")
	add_to_group(GrassField.CLEAR_GROUP)
	position = CENTER
	_build_water()
	_build_collision()
	_build_dock()
	_build_reeds()
	_build_pads()
	_place_bench()
	_apply_season()
	EventBus.season_changed.connect(func(_s: int) -> void: _apply_season())


# ---------------------------------------------------------------- 모양

static func radius_at(theta: float) -> float:
	var s := 1.0
	for w: Array in WAVES:
		s += float(w[1]) * cos(float(w[0]) * (theta - deg_to_rad(float(w[2]))))
	return RADIUS * s


static func angle_of(p: Vector3) -> float:
	return atan2(p.z - CENTER.z, p.x - CENTER.x)


## 물가에서 바깥쪽으로 잰 거리(m, 물 안은 음수). 가운데에서 뻗는 방향으로 잰다.
static func edge_distance(p: Vector3) -> float:
	var d := Vector2(p.x - CENTER.x, p.z - CENTER.z)
	return d.length() - radius_at(d.angle())


static func contains(p: Vector3, margin := 0.0) -> bool:
	return edge_distance(p) <= margin


## θ 방향 물가에서 offset 만큼 바깥 점(y = 0)
static func edge_point(theta: float, offset := 0.0) -> Vector3:
	var r := radius_at(theta) + offset
	return Vector3(CENTER.x + cos(theta) * r, 0.0, CENTER.z + sin(theta) * r)


## 물가에서 margin 보다 안쪽이면 바깥으로 민다(y 는 그대로). 강아지가 물에 들어가지 않게 한다.
static func push_out(p: Vector3, margin: float) -> Vector3:
	if edge_distance(p) >= margin:
		return p
	var q := edge_point(angle_of(p), margin)
	return Vector3(q.x, p.y, q.z)


## 물가에서 inset 보다 바깥이면 안으로 당긴다(y 는 그대로).
static func clamp_in(p: Vector3, inset: float) -> Vector3:
	if edge_distance(p) <= -inset:
		return p
	var q := edge_point(angle_of(p), -inset)
	return Vector3(q.x, p.y, q.z)


## 잔교가 뻗는 방향(물가 → 연못 가운데)
static func dock_dir() -> Vector3:
	var a := deg_to_rad(DOCK_ANGLE)
	return Vector3(-cos(a), 0.0, -sin(a))


## 잔교 머리(물가 쪽, 오르막을 다 올라선 곳)와 끝
static func dock_start() -> Vector3:
	return edge_point(deg_to_rad(DOCK_ANGLE), DOCK_OUT)


static func dock_end() -> Vector3:
	return dock_start() + dock_dir() * DOCK_LEN


## 잔교(오르막 포함) 위이거나 margin 만큼 둘레인가
static func on_dock(p: Vector3, margin := 0.0) -> bool:
	var dir := dock_dir()
	var rel := p - dock_start()
	var along := rel.x * dir.x + rel.z * dir.z
	var across := absf(rel.x * dir.z - rel.z * dir.x)
	return along >= -RAMP - margin and along <= DOCK_LEN + margin and across <= DOCK_W * 0.5 + margin


## 낚시하기 좋은 자리(잔교 끝, 데크 높이). 바라볼 방향은 dock_dir().
static func fishing_spot() -> Vector3:
	var p := dock_end() - dock_dir() * 0.45
	return Vector3(p.x, DECK_Y, p.z)


## 겨울 기본 얼음 구멍: 잔교 끝 바로 앞
static func ice_hole() -> Vector3:
	return dock_end() + dock_dir() * 0.9


static func bench_position() -> Vector3:
	return edge_point(deg_to_rad(BENCH_ANGLE), BENCH_OUT)


## 물을 뜨고 낚시할 수 있는 칸(1m 격자)
static func water_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var n := ceili(RADIUS * 1.25 + CELL_MARGIN) + 1
	for x in range(-n, n + 1):
		for z in range(-n, n + 1):
			var cell := Vector2i(floori(CENTER.x) + x, floori(CENTER.z) + z)
			if contains(Player.cell_center(cell), CELL_MARGIN):
				out.append(cell)
	return out


## 꽃·덤불을 두지 않을 곳(물, 물가 흙, 잔교, 벤치 둘레)
static func keeps_clear(p: Vector2, margin := 0.0) -> bool:
	var q := Vector3(p.x, 0.0, p.y)
	if contains(q, BANK + 0.3 + margin) or on_dock(q, 0.4 + margin):
		return true
	return q.distance_to(bench_position()) < 1.3 + margin


## GrassField 가 부른다: 풀 포기를 비울 곳(물가 흙 띠 바깥 끝은 풀이 살짝 덮게 둔다)
func clears_grass(p: Vector2) -> bool:
	if absf(p.x - CENTER.x) > RADIUS * 1.6 + BANK or absf(p.y - CENTER.z) > RADIUS * 1.6 + BANK:
		return false
	var q := Vector3(p.x, 0.0, p.y)
	return contains(q, BANK * 0.45) or on_dock(q, 0.15) or q.distance_to(bench_position()) < 1.0


## 찌가 떨어질 자리: 물가에서 0.45m 안쪽, 잔교와 겹치면 잔교 끝 너머. 겨울에는 그 자리에 얼음 구멍을 낸다.
## FishingSession 이 부른다.
func cast_spot(at: Vector3) -> Vector3:
	var spot := clamp_in(at, 0.45)
	if on_dock(spot, 0.3):
		var e := dock_end() + dock_dir() * 0.7
		spot = Vector3(e.x, spot.y, e.z)
	if _mat and GameClock.season == GameClock.Season.WINTER:
		_mat.set_shader_parameter("hole", Vector3(spot.x, 0.0, spot.z))
	return spot


func _apply_season() -> void:
	var winter := GameClock.season == GameClock.Season.WINTER
	if _mat:
		_mat.set_shader_parameter("frozen", 1.0 if winter else 0.0)
		_mat.set_shader_parameter("hole", ice_hole())
	if _pads:
		_pads.visible = not winter
	if _lilies:
		_lilies.visible = GameClock.season == GameClock.Season.SPRING or GameClock.season == GameClock.Season.SUMMER


# ---------------------------------------------------------------- 물과 부딪힘

func _build_water() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = WATER_SHADER
	_mat.set_shader_parameter("center", CENTER)
	_mat.set_shader_parameter("radius", RADIUS)
	var k := Vector3.ZERO
	var a := Vector3.ZERO
	var ph := Vector3.ZERO
	for i in mini(3, WAVES.size()):
		k[i] = float(WAVES[i][0])
		a[i] = float(WAVES[i][1])
		ph[i] = deg_to_rad(float(WAVES[i][2]))
	_mat.set_shader_parameter("wave_k", k)
	_mat.set_shader_parameter("wave_a", a)
	_mat.set_shader_parameter("wave_p", ph)
	_mat.set_shader_parameter("bank", BANK)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var y := Vector3(0.0, WATER_Y, 0.0)
	var inner: Array[Vector3] = []
	var outer: Array[Vector3] = []
	for i in SEGMENTS:
		var t := TAU * i / SEGMENTS
		var dir := Vector3(cos(t), 0.0, sin(t))
		var r := radius_at(t)
		inner.append(dir * r * 0.55 + y)
		outer.append(dir * (r + BANK * 1.3) + y)
	# Godot 은 위에서 보아 시계 방향이 앞면이다(각도가 +x 에서 +z 로 커지는 순서).
	for i in SEGMENTS:
		var j := (i + 1) % SEGMENTS
		for v in [y, inner[i], inner[j], inner[i], outer[i], outer[j], inner[i], outer[j], inner[j]]:
			st.add_vertex(v)
	var water := get_node_or_null("Water") as MeshInstance3D
	if water == null:
		water = MeshInstance3D.new()
		water.name = "Water"
		add_child(water)
	water.mesh = st.commit()
	water.material_override = _mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 연못 테두리(물가에서 WALL_IN 안쪽)에서 잔교 자리를 파낸 모양을 볼록 조각으로 나눠 기둥처럼 세운다.
## 속이 찬 모양이라 길찾기(PathGuide)도 연못 안을 막힌 곳으로 본다. 잔교 위는 데크 높이 바닥과 오르막.
func _build_collision() -> void:
	var ring := PackedVector2Array()
	for i in SEGMENTS:
		var t := TAU * i / SEGMENTS
		ring.append(Vector2(cos(t), sin(t)) * (radius_at(t) - WALL_IN))
	var dir := Vector2(dock_dir().x, dock_dir().z)
	var side := Vector2(-dir.y, dir.x) * DOCK_W * 0.5
	var s3 := dock_start() - CENTER
	var s := Vector2(s3.x, s3.z) - dir * 0.9
	var e := Vector2(s3.x, s3.z) + dir * DOCK_LEN
	var notch := PackedVector2Array([s + side, e + side, e - side, s - side])
	for poly: PackedVector2Array in Geometry2D.clip_polygons(ring, notch):
		if Geometry2D.is_polygon_clockwise(poly) != Geometry2D.is_polygon_clockwise(ring):
			continue  # 구멍(생기지 않지만 혹시 모를 때)
		var parts: Array[PackedVector2Array] = Geometry2D.decompose_polygon_in_convex(poly)
		if parts.is_empty():
			# 나누기에 실패하면 세모 조각으로
			var tri := Geometry2D.triangulate_polygon(poly)
			for i in range(0, tri.size(), 3):
				parts.append(PackedVector2Array([poly[tri[i]], poly[tri[i + 1]], poly[tri[i + 2]]]))
		for part: PackedVector2Array in parts:
			var pts := PackedVector3Array()
			for p in part:
				pts.append(Vector3(p.x, 0.0, p.y))
				pts.append(Vector3(p.x, 1.0, p.y))
			var shape := ConvexPolygonShape3D.new()
			shape.points = pts
			_add_shape(shape, Transform3D.IDENTITY)
	var xf := _dock_xf()
	var deck := BoxShape3D.new()
	deck.size = Vector3(DOCK_W, 0.2, DOCK_LEN)
	_add_shape(deck, xf * Transform3D(Basis(), Vector3(0.0, DECK_Y - 0.1, DOCK_LEN * 0.5)))
	var w := DOCK_W * 0.5
	var ramp := ConvexPolygonShape3D.new()
	ramp.points = PackedVector3Array([
		Vector3(-w, -0.05, -RAMP), Vector3(w, -0.05, -RAMP), Vector3(-w, 0.0, -RAMP), Vector3(w, 0.0, -RAMP),
		Vector3(-w, -0.05, 0.0), Vector3(w, -0.05, 0.0), Vector3(-w, DECK_Y, 0.0), Vector3(w, DECK_Y, 0.0)])
	_add_shape(ramp, xf)
	var bucket := CylinderShape3D.new()
	bucket.radius = 0.17
	bucket.height = 0.5
	_add_shape(bucket, xf * Transform3D(Basis(), _bucket_spot() + Vector3(0.0, 0.25, 0.0)))


func _add_shape(shape: Shape3D, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = xf
	add_child(cs)


# ---------------------------------------------------------------- 잔교

## 잔교 좌표계(이 노드 기준): 원점 = 잔교 머리 땅높이, +z = 연못 쪽, +x = 가로
func _dock_xf() -> Transform3D:
	var dir := dock_dir()
	var across := Vector3.UP.cross(dir).normalized()
	return Transform3D(Basis(across, Vector3.UP, dir), dock_start() - CENTER)


func _bucket_spot() -> Vector3:
	return Vector3(DOCK_W * 0.5 - 0.2, DECK_Y, DOCK_LEN - 1.0)


func _build_dock() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xf := _dock_xf()
	var gap := 0.035
	var n_plank := roundi((DOCK_LEN + gap) / 0.255)
	var pitch := (DOCK_LEN + gap) / n_plank
	var plank := pitch - gap
	# 데크 판자(가로로 놓인다). 길이·높이·색이 조금씩 다르다.
	for k in n_plank:
		var z := k * pitch
		var c := WOOD * rng.randf_range(0.82, 1.1)
		if rng.randf() < 0.2:
			c = c.lerp(Color(0.55, 0.52, 0.48), 0.4)  # 볕에 바랜 판자
		var len_x := DOCK_W + rng.randf_range(-0.07, 0.05)
		var center := Vector3(rng.randf_range(-0.03, 0.03), DECK_Y - 0.025 + rng.randf_range(-0.006, 0.006), z + plank * 0.5)
		_box(st, xf * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.03, 0.03)), center), Vector3(len_x, 0.05, plank), c)
	# 오르막 판자 셋(물가 흙에서 데크까지)
	var slope := atan2(DECK_Y, RAMP)
	var step := RAMP / 3.0
	for i in 3:
		var t := (float(i) + 0.5) / 3.0
		var center := Vector3(0.0, DECK_Y * t - 0.022, -RAMP + RAMP * t)
		_box(st, xf * Transform3D(Basis(Vector3.RIGHT, -slope), center),
			Vector3(DOCK_W - 0.12, 0.045, step / cos(slope) - gap), WOOD * rng.randf_range(0.8, 0.95))
	# 판자 밑 멍에 두 줄
	for sx in [-1.0, 1.0]:
		_box(st, xf * Transform3D(Basis(), Vector3(sx * (DOCK_W * 0.5 - 0.16), DECK_Y - 0.1, DOCK_LEN * 0.5)),
			Vector3(0.1, 0.1, DOCK_LEN), WOOD_DARK)
	# 말뚝: 머리·가운데·끝. 끝 말뚝은 데크 위로 조금 솟는다.
	for along: float in [0.12, DOCK_LEN * 0.52, DOCK_LEN - 0.07]:
		var top := DECK_Y + (0.2 if along > DOCK_LEN * 0.8 else 0.03)
		for sx in [-1.0, 1.0]:
			var h := top + 0.4
			_box(st, xf * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)), Vector3(sx * (DOCK_W * 0.5 + 0.03), top - h * 0.5, along)),
				Vector3(0.12, h, 0.12), WOOD_DARK * rng.randf_range(0.9, 1.1))
	# 끝 말뚝에 감아 둔 밧줄
	var rope := Color(0.78, 0.7, 0.52)
	for k in 3:
		_box(st, xf * Transform3D(Basis(), Vector3(-(DOCK_W * 0.5 + 0.03), DECK_Y + 0.06 + k * 0.035, DOCK_LEN - 0.07)), Vector3(0.15, 0.025, 0.15), rope)
	# 나무 양동이(낚은 물고기 담는 통)
	var b := _bucket_spot()
	_cyl(st, xf * Transform3D(Basis(), b + Vector3(0.0, 0.14, 0.0)), 0.13, 0.15, 0.28, 10, WOOD * 1.05)
	_cyl(st, xf * Transform3D(Basis(), b + Vector3(0.0, 0.07, 0.0)), 0.145, 0.15, 0.035, 10, WOOD_DARK)
	_cyl(st, xf * Transform3D(Basis(), b + Vector3(0.0, 0.22, 0.0)), 0.155, 0.16, 0.035, 10, WOOD_DARK)
	_cyl(st, xf * Transform3D(Basis(), b + Vector3(0.0, 0.25, 0.0)), 0.12, 0.12, 0.01, 10, Color(0.24, 0.36, 0.46))
	var mat := ShaderMaterial.new()
	mat.shader = WOOD_SHADER
	var mi := MeshInstance3D.new()
	mi.name = "Dock"
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)


## 버텍스 색 상자(면마다 노멀)
func _box(st: SurfaceTool, xf: Transform3D, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3.UP, [Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]],
		[Vector3.DOWN, [Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z)]],
		[Vector3.RIGHT, [Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z)]],
		[Vector3.LEFT, [Vector3(-h.x, h.y, -h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, -h.y, -h.z)]],
		[Vector3.BACK, [Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z)]],
		[Vector3.FORWARD, [Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z)]],
	]
	st.set_color(color)
	for f: Array in faces:
		st.set_normal((xf.basis * (f[0] as Vector3)).normalized())
		var q: Array = f[1]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(xf * (q[idx] as Vector3))


## 버텍스 색 원기둥(옆면과 윗면). xf 원점이 가운데.
func _cyl(st: SurfaceTool, xf: Transform3D, r_top: float, r_bottom: float, h: float, sides: int, color: Color) -> void:
	st.set_color(color)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var t0 := d0 * r_top + Vector3(0, h * 0.5, 0)
		var t1 := d1 * r_top + Vector3(0, h * 0.5, 0)
		var b0 := d0 * r_bottom - Vector3(0, h * 0.5, 0)
		var b1 := d1 * r_bottom - Vector3(0, h * 0.5, 0)
		st.set_normal((xf.basis * ((d0 + d1) * 0.5)).normalized())
		for v in [t0, b0, b1, t0, b1, t1]:
			st.add_vertex(xf * v)
		st.set_normal((xf.basis * Vector3.UP).normalized())
		for v in [Vector3(0, h * 0.5, 0), t0, t1]:
			st.add_vertex(xf * v)


# ---------------------------------------------------------------- 갈대·연잎·벤치

func _build_reeds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for g: Array in REEDS:
		var theta := deg_to_rad(float(g[0]))
		var tangent := Vector3(-sin(theta), 0.0, cos(theta))
		var outward := Vector3(cos(theta), 0.0, sin(theta))
		var base := edge_point(theta, -0.1) - CENTER
		var n_reed: int = g[1]
		var n_tail: int = g[2]
		for i in n_reed + n_tail:
			var p := base + tangent * rng.randf_range(-0.55, 0.55) + outward * rng.randf_range(-0.25, 0.15)
			if i < n_reed:
				var lean := (outward * rng.randf_range(0.0, 0.25) + tangent * rng.randf_range(-0.2, 0.2))
				_blade(st, p, rng.randf_range(0.5, 1.0), 0.07, rng.randf() * TAU, lean,
					Color(0.36, 0.52, 0.22) * rng.randf_range(0.85, 1.12))
			else:
				_cattail(st, p, rng.randf_range(0.85, 1.2), rng)
	var mat := ShaderMaterial.new()
	mat.shader = REED_SHADER
	var mi := MeshInstance3D.new()
	mi.name = "Reeds"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## 갈대 잎 한 장: 뿌리에서 끝으로 좁아지는 띠(3마디). 버텍스 알파 = 높이 비율.
func _blade(st: SurfaceTool, p: Vector3, h: float, w: float, yaw: float, lean: Vector3, color: Color, head := 0.0) -> void:
	var side := Vector3(cos(yaw), 0.0, sin(yaw)) * w * 0.5
	var ts := [0.0, 0.4, 0.75, 1.0]
	var ws := [1.0, 0.8, 0.5, 0.0]
	var pts: Array[Vector3] = []
	for k in ts.size():
		var t: float = ts[k]
		var c := p + Vector3(0.0, h * t, 0.0) + lean * t * t
		pts.append(c - side * float(ws[k]))
		pts.append(c + side * float(ws[k]))
	st.set_uv(Vector2(head, 0.0))
	for k in ts.size() - 1:
		var a0 := pts[k * 2]
		var a1 := pts[k * 2 + 1]
		var b0 := pts[k * 2 + 2]
		var b1 := pts[k * 2 + 3]
		var t0: float = ts[k]
		var t1: float = ts[k + 1]
		for v: Array in [[a0, t0], [b0, t1], [a1, t0], [a1, t0], [b0, t1], [b1, t1]]:
			st.set_color(Color(color.r, color.g, color.b, v[1]))
			st.add_vertex(v[0])


## 부들: 곧은 줄기(엇갈린 띠 둘), 갈색 이삭(육각기둥), 이삭 위 짧은 심
func _cattail(st: SurfaceTool, p: Vector3, h: float, rng: RandomNumberGenerator) -> void:
	var stem := Color(0.4, 0.5, 0.24)
	var lean := Vector3(rng.randf_range(-0.08, 0.08), 0.0, rng.randf_range(-0.08, 0.08))
	var yaw := rng.randf() * TAU
	_blade(st, p, h, 0.03, yaw, lean, stem)
	_blade(st, p, h, 0.03, yaw + PI * 0.5, lean, stem)
	var top := p + Vector3(0.0, h, 0.0) + lean
	var h0 := h - 0.26
	var h1 := h - 0.05
	var c0 := p + Vector3(0.0, h0, 0.0) + lean * (h0 / h) * (h0 / h)
	var c1 := p + Vector3(0.0, h1, 0.0) + lean * (h1 / h) * (h1 / h)
	var r := 0.038
	st.set_uv(Vector2(1.0, 0.0))
	for i in 6:
		var a0 := TAU * i / 6.0
		var a1 := TAU * (i + 1) / 6.0
		var d0 := Vector3(cos(a0), 0.0, sin(a0)) * r
		var d1 := Vector3(cos(a1), 0.0, sin(a1)) * r
		for v: Array in [[c0 + d0, h0], [c1 + d1, h1], [c1 + d0, h1], [c0 + d0, h0], [c0 + d1, h0], [c1 + d1, h1],
				[c1 + d0, h1], [c1 + d1, h1], [c1, h1]]:
			st.set_color(Color(0.4, 0.25, 0.13, float(v[1]) / h))
			st.add_vertex(v[0])
	_blade(st, c1, top.y - c1.y + 0.1, 0.012, yaw, Vector3.ZERO, stem)


func _build_pads() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 37
	var pads := SurfaceTool.new()
	var lilies := SurfaceTool.new()
	pads.begin(Mesh.PRIMITIVE_TRIANGLES)
	lilies.begin(Mesh.PRIMITIVE_TRIANGLES)
	for g: Array in PADS:
		var theta := deg_to_rad(float(g[0]))
		var center := edge_point(theta, -float(g[1])) - CENTER
		var n_pad: int = g[2]
		var n_lily: int = g[3]
		var spots: Array[Vector3] = []
		for i in n_pad:
			var p := center
			for tries in 12:
				p = center + Vector3(rng.randf_range(-0.7, 0.7), 0.0, rng.randf_range(-0.7, 0.7))
				var ok := true
				for q in spots:
					if p.distance_to(q) < 0.45:
						ok = false
				if ok:
					break
			spots.append(p)
			var r := rng.randf_range(0.17, 0.28)
			_pad(pads, p + Vector3(0.0, WATER_Y + 0.006 + i * 0.001, 0.0), r, rng.randf() * TAU,
				Color(0.3, 0.5, 0.2) * rng.randf_range(0.85, 1.15))
			if i < n_lily:
				_lily(lilies, p + Vector3(r * 0.2, WATER_Y + 0.01, 0.0), Color(0.97, 0.66, 0.78) if i % 2 == 0 else Color(0.98, 0.95, 0.9))
	_pads = _flat_mesh(pads, "LilyPads", 0.55)
	_lilies = _flat_mesh(lilies, "Lilies", 0.7)


## 연잎: 한쪽이 갈라진 둥근 잎(가장자리는 조금 밝다)
func _pad(st: SurfaceTool, p: Vector3, r: float, yaw: float, color: Color) -> void:
	var n := 14
	var notch := 0.55
	st.set_normal(Vector3.UP)
	for i in n:
		var a0 := yaw + notch * 0.5 + (TAU - notch) * i / n
		var a1 := yaw + notch * 0.5 + (TAU - notch) * (i + 1) / n
		st.set_color(color)
		st.add_vertex(p)
		st.set_color(color.lightened(0.12))
		st.add_vertex(p + Vector3(cos(a0), 0.0, sin(a0)) * r)
		st.add_vertex(p + Vector3(cos(a1), 0.0, sin(a1)) * r)


## 연꽃: 꽃잎 여섯 장(바깥으로 벌어진 세모)과 노란 가운데
func _lily(st: SurfaceTool, p: Vector3, color: Color) -> void:
	for ring in 2:
		var r := 0.1 if ring == 0 else 0.065
		var lift := 0.05 if ring == 0 else 0.08
		for i in 6:
			var a := TAU * (i + ring * 0.5) / 6.0
			var d := Vector3(cos(a), 0.0, sin(a))
			var s := Vector3(-d.z, 0.0, d.x) * 0.045
			var tip := p + d * r + Vector3(0.0, lift, 0.0)
			st.set_normal(Vector3.UP)
			st.set_color(color.darkened(0.08) if ring == 0 else color)
			for v in [p - s + Vector3(0, 0.01, 0), tip, p + s + Vector3(0, 0.01, 0)]:
				st.add_vertex(v)
	st.set_color(Color(1.0, 0.85, 0.3))
	var c := p + Vector3(0.0, 0.04, 0.0)
	for i in 5:
		var a0 := TAU * i / 5.0
		var a1 := TAU * (i + 1) / 5.0
		for v in [c, c + Vector3(cos(a0), 0.0, sin(a0)) * 0.025, c + Vector3(cos(a1), 0.0, sin(a1)) * 0.025]:
			st.add_vertex(v)


func _flat_mesh(st: SurfaceTool, node_name: String, roughness: float) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = roughness
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _place_bench() -> void:
	var pos := bench_position()
	var to := CENTER - pos
	var body := StaticBody3D.new()
	body.name = "Bench"
	body.position = pos - CENTER
	body.rotation.y = atan2(to.x, to.z)
	add_child(body)
	body.add_child(BENCH.instantiate())
	var shape := BoxShape3D.new()
	shape.size = BENCH_SIZE
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0.0, BENCH_SIZE.y * 0.5, 0.0)
	body.add_child(cs)
