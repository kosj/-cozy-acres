class_name Greenhouse
extends Node3D
## 농장 북쪽(집 동쪽)의 온실. Buildings 상태에 따라 세 가지 모습이 된다.
##   - 낡은 터: 무너진 나무 기둥과 깨진 돌 테두리, 쓰러진 들보. 다가가 "살펴보기"를 하면 바우에게 맡기라고 알려 준다.
##   - 짓는 중: 낡은 터에 새 기둥 몇 개와 쌓아 둔 목재.
##   - 다 지음: 나무 뼈대와 유리 벽·지붕(문은 남쪽 가운데). 안의 8×6칸은 FarmGrid.greenhouse 가 되어
##     계절과 상관없이 심고 시들지 않으며 비를 맞지 않는다.
## 모델 파일 없이 상자와 판으로 만든다(재질 셋: 나무, 돌, 유리 → 그리기 세 번).

## 안의 밭 칸(x, z). 남쪽 가운데가 문이다.
const CELLS := Rect2i(5, -10, 8, 6)
const WALL_H := 2.2
const RIDGE_H := 3.1
const DOOR_HALF := 0.6
const WOOD := Color(0.56, 0.38, 0.24)
const WOOD_NEW := Color(0.74, 0.56, 0.36)
const STONE := Color(0.6, 0.58, 0.54)
const GLASS := Color(0.78, 0.93, 0.95, 0.16)
const FLOOR := Color(0.47, 0.35, 0.25)

var _grid: FarmGrid
var _parts: Node3D
var _state := ""


func setup(grid: FarmGrid) -> void:
	_grid = grid


func _ready() -> void:
	name = "Greenhouse"
	Buildings.changed.connect(_refresh)
	_refresh()


## 바깥 테두리(m): 칸 둘레에서 0.2m 바깥
static func outline() -> Rect2:
	return Rect2(Vector2(CELLS.position) - Vector2(0.2, 0.2), Vector2(CELLS.size) + Vector2(0.4, 0.4))


## 문 앞(바깥) 자리
static func door_position() -> Vector3:
	var o := outline()
	return Vector3(o.get_center().x, 0.0, o.end.y + 0.8)


func is_built() -> bool:
	return Buildings.is_built(Buildings.GREENHOUSE)


func _refresh() -> void:
	var state := "built" if is_built() else ("pending" if Buildings.is_pending(Buildings.GREENHOUSE) else "ruin")
	if _grid:
		_grid.greenhouse = CELLS if state == "built" else Rect2i()
	if state == _state:
		return
	# 다 지은 온실 안은 흙바닥(풀 포기를 비운다). 낡은 터는 풀이 자란 그대로.
	_clear_grass(state == "built")
	var first := _state.is_empty()
	_state = state
	if _parts:
		_parts.queue_free()
	_parts = Node3D.new()
	_parts.name = "Parts"
	add_child(_parts)
	match state:
		"built":
			_build_greenhouse()
		"pending":
			_build_ruin(true)
		_:
			_build_ruin(false)
	# 막힌 곳이 바뀌었으니 길 안내 칸을 다시 찍는다(처음 만들 때는 길 안내가 알아서 찍는다).
	if not first:
		var guide := get_parent().get_node_or_null("PathGuide")
		if guide and guide.has_method("rebuild"):
			guide.call("rebuild")


# ---------------------------------------------------------------- 다 지은 온실

func _build_greenhouse() -> void:
	var o := outline()
	var x0 := o.position.x
	var x1 := o.end.x
	var z0 := o.position.y
	var z1 := o.end.y
	var cx := o.get_center().x
	var zc := o.get_center().y
	var wood := SurfaceTool.new()
	var stone := SurfaceTool.new()
	var glass := SurfaceTool.new()
	for st in [wood, stone, glass]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 돌 테두리(문 자리는 비운다)
	_box(stone, Vector3((x0 + x1) * 0.5, 0.15, z0), Vector3(x1 - x0, 0.3, 0.24))
	_box(stone, Vector3(x0, 0.15, zc), Vector3(0.24, 0.3, z1 - z0))
	_box(stone, Vector3(x1, 0.15, zc), Vector3(0.24, 0.3, z1 - z0))
	_box(stone, Vector3((x0 + cx - DOOR_HALF) * 0.5, 0.15, z1), Vector3(cx - DOOR_HALF - x0, 0.3, 0.24))
	_box(stone, Vector3((cx + DOOR_HALF + x1) * 0.5, 0.15, z1), Vector3(x1 - cx - DOOR_HALF, 0.3, 0.24))
	# 기둥: 네 모서리, 긴 벽은 2m마다, 문 양옆
	var posts: Array[Vector2] = [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1),
		Vector2(cx - DOOR_HALF, z1), Vector2(cx + DOOR_HALF, z1), Vector2(x0, zc), Vector2(x1, zc)]
	var x := x0 + 2.1
	while x < x1 - 1.0:
		posts.append(Vector2(x, z0))
		if absf(x - cx) > DOOR_HALF + 0.4:
			posts.append(Vector2(x, z1))
		x += 2.1
	for p in posts:
		_box(wood, Vector3(p.x, WALL_H * 0.5, p.y), Vector3(0.13, WALL_H, 0.13))
	# 처마 들보, 문틀 위
	_box(wood, Vector3(cx, WALL_H, z0), Vector3(x1 - x0 + 0.1, 0.12, 0.14))
	_box(wood, Vector3(cx, WALL_H, z1), Vector3(x1 - x0 + 0.1, 0.12, 0.14))
	_box(wood, Vector3(x0, WALL_H, zc), Vector3(0.14, 0.12, z1 - z0))
	_box(wood, Vector3(x1, WALL_H, zc), Vector3(0.14, 0.12, z1 - z0))
	_box(wood, Vector3(cx, 1.95, z1), Vector3(DOOR_HALF * 2.0 + 0.1, 0.1, 0.14))
	# 용마루와 서까래(2.1m마다)
	_box(wood, Vector3(cx, RIDGE_H, zc), Vector3(x1 - x0 + 0.2, 0.12, 0.12))
	var half_d := (z1 - z0) * 0.5
	var slope := atan2(RIDGE_H - WALL_H, half_d)
	var rafter_len := sqrt(half_d * half_d + pow(RIDGE_H - WALL_H, 2.0))
	x = x0
	while x <= x1 + 0.01:
		for side in [-1.0, 1.0]:
			var b := Basis(Vector3.RIGHT, slope * side)
			_box(wood, Vector3(x, (WALL_H + RIDGE_H) * 0.5, zc + side * half_d * 0.5), Vector3(0.1, 0.1, rafter_len), b)
		x += (x1 - x0) / 4.0
	# 유리 벽(테두리 위부터 처마 아래까지), 문 자리는 비운다
	var gh := WALL_H - 0.3
	var gy := 0.3 + gh * 0.5
	_box(glass, Vector3(cx, gy, z0), Vector3(x1 - x0, gh, 0.03))
	_box(glass, Vector3(x0, gy, zc), Vector3(0.03, gh, z1 - z0))
	_box(glass, Vector3(x1, gy, zc), Vector3(0.03, gh, z1 - z0))
	_box(glass, Vector3((x0 + cx - DOOR_HALF) * 0.5, gy, z1), Vector3(cx - DOOR_HALF - x0, gh, 0.03))
	_box(glass, Vector3((cx + DOOR_HALF + x1) * 0.5, gy, z1), Vector3(x1 - cx - DOOR_HALF, gh, 0.03))
	_box(glass, Vector3(cx, 2.08, z1), Vector3(DOOR_HALF * 2.0, 0.2, 0.03))
	# 유리 지붕 두 장과 양쪽 박공(세모)
	for side in [-1.0, 1.0]:
		var b := Basis(Vector3.RIGHT, slope * side)
		_box(glass, Vector3(cx, (WALL_H + RIDGE_H) * 0.5, zc + side * half_d * 0.5), Vector3(x1 - x0, 0.03, rafter_len), b)
	for gx in [x0, x1]:
		var prism := PrismMesh.new()
		prism.size = Vector3(z1 - z0, RIDGE_H - WALL_H, 0.03)
		glass.append_from(prism, 0, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(gx, (WALL_H + RIDGE_H) * 0.5, zc)))
	_add_mesh(wood, _mat(WOOD), true)
	_add_mesh(stone, _mat(STONE), true)
	# 흙바닥(눈 덮인 겨울에도 안은 흙)
	var floor_st := SurfaceTool.new()
	floor_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(floor_st, Vector3(cx, 0.006, zc), Vector3(x1 - x0 - 0.1, 0.01, z1 - z0 - 0.1))
	_box(floor_st, Vector3(cx, 0.006, z1 + 0.35), Vector3(DOOR_HALF * 2.0, 0.01, 0.6))
	_add_mesh(floor_st, _mat(FLOOR), false)
	var gm := _mat(GLASS)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.roughness = 0.08
	gm.metallic_specular = 0.9
	_add_mesh(glass, gm, false)
	# 벽에 몸(문 자리는 비운다)
	_wall(Vector3(cx, WALL_H * 0.5, z0), Vector3(x1 - x0, WALL_H, 0.3))
	_wall(Vector3(x0, WALL_H * 0.5, zc), Vector3(0.3, WALL_H, z1 - z0))
	_wall(Vector3(x1, WALL_H * 0.5, zc), Vector3(0.3, WALL_H, z1 - z0))
	_wall(Vector3((x0 + cx - DOOR_HALF) * 0.5, WALL_H * 0.5, z1), Vector3(cx - DOOR_HALF - x0, WALL_H, 0.3))
	_wall(Vector3((cx + DOOR_HALF + x1) * 0.5, WALL_H * 0.5, z1), Vector3(x1 - cx - DOOR_HALF, WALL_H, 0.3))


# ---------------------------------------------------------------- 낡은 터(짓는 중이면 새 기둥과 목재 더미)

func _build_ruin(building: bool) -> void:
	var o := outline()
	var x0 := o.position.x
	var x1 := o.end.x
	var z0 := o.position.y
	var z1 := o.end.y
	var cx := o.get_center().x
	var zc := o.get_center().y
	var wood := SurfaceTool.new()
	var fresh := SurfaceTool.new()
	var stone := SurfaceTool.new()
	for st in [wood, fresh, stone]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 군데군데 끊긴 돌 테두리
	for seg: Array in [[x0, x0 + 2.4, z0], [x0 + 3.6, x1 - 1.5, z0], [x0, x0 + 1.4, z1], [cx + 1.2, x1, z1]]:
		_box(stone, Vector3((float(seg[0]) + float(seg[1])) * 0.5, 0.1, seg[2]), Vector3(float(seg[1]) - float(seg[0]), 0.2, 0.24))
	_box(stone, Vector3(x0, 0.1, zc - 0.8), Vector3(0.24, 0.2, 3.0))
	_box(stone, Vector3(x1, 0.1, zc + 0.6), Vector3(0.24, 0.2, 3.4))
	# 기울어진 기둥과 부러진 기둥
	var posts := [[Vector2(x0, z0), 1.7, 6.0], [Vector2(x1, z0), 2.1, -4.0], [Vector2(x0, z1), 0.9, 0.0], [Vector2(x1, z1), 1.4, 9.0],
		[Vector2(cx, z0), 1.2, -8.0], [Vector2(x0, zc), 0.6, 0.0]]
	for p: Array in posts:
		var at: Vector2 = p[0]
		var h: float = p[1]
		var b := Basis(Vector3.FORWARD, deg_to_rad(float(p[2])))
		_box(wood, Vector3(at.x, 0.0, at.y) + b * Vector3(0.0, h * 0.5, 0.0), Vector3(0.13, h, 0.13), b)
	# 땅에 쓰러진 들보 둘
	_box(wood, Vector3(cx - 1.2, 0.07, zc + 0.9), Vector3(3.2, 0.12, 0.14), Basis(Vector3.UP, deg_to_rad(18.0)))
	_box(wood, Vector3(cx + 2.0, 0.07, zc - 1.4), Vector3(2.4, 0.12, 0.14), Basis(Vector3.UP, deg_to_rad(-32.0)))
	# 비스듬히 기대 선 창틀 하나(깨진 유리가 조금 남았다): 온실 터인 걸 알아보게
	var lean := Basis(Vector3.RIGHT, deg_to_rad(-24.0))
	var frame_at := Vector3(x0 + 1.4, 0.0, z0 + 0.6)
	for e: Array in [[Vector3(0.0, 0.7, 0.0), Vector3(1.2, 0.08, 0.08)], [Vector3(0.0, -0.7, 0.0), Vector3(1.2, 0.08, 0.08)],
			[Vector3(-0.6, 0.0, 0.0), Vector3(0.08, 1.48, 0.08)], [Vector3(0.6, 0.0, 0.0), Vector3(0.08, 1.48, 0.08)]]:
		_box(wood, frame_at + lean * (Vector3(0.0, 0.72, 0.0) + e[0]), e[1], lean)
	var shards := SurfaceTool.new()
	shards.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(shards, frame_at + lean * Vector3(-0.15, 1.0, 0.0), Vector3(0.85, 0.7, 0.02), lean)
	for k in 5:
		var at := Vector3(x0 + 1.0 + k * 1.3, 0.02, z0 + 1.2 + float(k % 2) * 0.7)
		_box(shards, at, Vector3(0.25, 0.01, 0.18), Basis(Vector3.UP, deg_to_rad(k * 37.0)))
	if building:
		# 새 기둥 넷과 쌓아 둔 목재
		for at in [Vector2(x0 + 0.3, z1 - 0.3), Vector2(x1 - 0.3, z1 - 0.3), Vector2(x0 + 0.3, z0 + 0.3), Vector2(x1 - 0.3, z0 + 0.3)]:
			_box(fresh, Vector3(at.x, WALL_H * 0.5, at.y), Vector3(0.13, WALL_H, 0.13))
		for i in 4:
			_box(fresh, Vector3(cx + 1.6, 0.06 + i * 0.12, z1 + 0.9), Vector3(2.2, 0.11, 0.16 + i * 0.0), Basis(Vector3.UP, deg_to_rad(4.0 * i)))
	_add_mesh(wood, _mat(WOOD.darkened(0.15)), true)
	_add_mesh(stone, _mat(STONE.darkened(0.1)), true)
	if building:
		_add_mesh(fresh, _mat(WOOD_NEW), true)
	var sm := _mat(GLASS * Color(1, 1, 1, 2.2))
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.roughness = 0.08
	_add_mesh(shards, sm, false)
	# 살펴보기(문 자리)
	var sign := StaticBody3D.new()
	sign.name = "Look"
	sign.set_script(_RuinLook)
	sign.position = Vector3(cx, 0.0, z1)
	sign.set("radius", 1.4)
	_parts.add_child(sign)
	# 기둥에만 몸이 있다(터 안은 지나다닐 수 있다)
	for p: Array in posts:
		var at: Vector2 = p[0]
		_wall(Vector3(at.x, 0.6, at.y), Vector3(0.3, 1.2, 0.3))


## 낡은 터를 살펴보면: 무엇인지, 어떻게 되살리는지
class _RuinLook extends Interactable:
	func _ready() -> void:
		super()
		prompt = "살펴보기"

	func interact(_player: Node3D) -> void:
		var id := Buildings.GREENHOUSE
		if Buildings.is_pending(id):
			EventBus.toast.emit(tr("바우가 온실을 짓고 있어요. %d밤 뒤면 다 지어요") % Buildings.days_left(id))
			return
		var b: Dictionary = Buildings.LIST[id]
		EventBus.toast.emit(tr("유리가 다 깨진 낡은 온실이에요. 목수 바우에게 %sG와 나무·돌을 맡기면 다시 세워 줄 거예요") % Look.number(int(b["cost"])))


func _clear_grass(clear: bool) -> void:
	var grass := get_parent().get_node_or_null("GrassField")
	if grass == null or not grass.has_method("rebuild"):
		return
	var r := outline().grow(0.1)
	var rects: Array[Rect2] = grass.get("exclude_rects")
	if rects.has(r) == clear:
		return
	if clear:
		rects.append(r)
	else:
		rects.erase(r)
	grass.set("exclude_rects", rects)
	grass.call("rebuild")


# ---------------------------------------------------------------- 만들기 도우미

func _box(st: SurfaceTool, center: Vector3, size: Vector3, basis := Basis()) -> void:
	var m := BoxMesh.new()
	m.size = size
	st.append_from(m, 0, Transform3D(basis, center))


func _add_mesh(st: SurfaceTool, mat: Material, shadow: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_parts.add_child(mi)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m


func _wall(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.position = center
	body.add_child(shape)
	_parts.add_child(body)
