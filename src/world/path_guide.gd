class_name PathGuide
extends Node3D
## 바닥 길 안내: 지금 할 일이 있는 곳까지 걸어갈 길을 땅 위 꺾쇠 화살표로 보여 준다.
##   - 할 일은 빈 물뿌리개 채우기 → 튜토리얼 단계 → 건넬 물건이 있는 게시판 부탁 → 오늘 열린 축제(아직 참여 전) 순서로 고른다(current_goal).
##   - 튜토리얼 단계는 다른 장소에 있으면 그쪽으로 가는 출입구까지 안내한다. 부탁·축제는 마을 안에서만 안내한다.
##   - 길은 장소의 고정 충돌체(건물·울타리·나무·연못·덤불·경계 벽)를 0.5m 칸에 찍은 AStarGrid2D 로 찾는다.
##     밭의 돌·나뭇가지는 길을 찾을 때마다 다시 막는다(치우면 바로 열린다).
##   - 화살표는 목적지 쪽으로 천천히 흘러가고, 발밑과 멀리 끝은 흐려진다. 도착하면 사라진다.
##   - 메뉴의 "길 안내"로 끌 수 있다(기기 설정, Settings "guide").
## Location 이 장소마다 하나씩 붙인다.

const CHEVRON_SHADER := preload("res://assets/shaders/path_guide.gdshader")
const RING_SHADER := preload("res://assets/shaders/path_guide_ring.gdshader")

## 길 찾기 칸 크기(m)와 몸 반지름(m): 벽에서 이만큼 떨어진 칸만 걸을 수 있다고 본다.
const CELL := 0.5
const AGENT := 0.3
## 화살표 사이 거리, 크기, 땅에서 띄우는 높이(m)
const SPACING := 1.1
const SIZE := 0.7
const LIFT := 0.05
## 발밑에서 띄우는 거리, 한 번에 보여 주는 길이(m)
const GAP := 0.9
const SHOW := 9.0
## 화살표가 목적지 쪽으로 흘러가는 빠르기(m/s)
const FLOW := 0.8
## 길을 다시 찾는 간격(초)과, 이만큼 움직이면 바로 다시 찾는 거리(m)
const REPATH := 0.4
const REPATH_MOVE := 0.7
const MAX_CHEVRONS := 14
## 한 프레임에 찍어 보는 칸 수(웹에서 장소에 들어올 때 멈칫하지 않게 나눠서 찍는다)
const BUILD_PER_FRAME := 1200

static var _enabled_loaded := false
static var _enabled := true

var _loc: Node3D
var _player: Node3D
var _astar: AStarGrid2D
## 칸 찍기를 다시 시작하면 늘린다(앞서 돌던 찍기는 그만둔다).
var _grid_gen := 0
var _bounds := Rect2()
var _ready_grid := false
## 고정 충돌체로 막힌 칸(밭 돌·나뭇가지는 따로)
var _static_solid := {}
var _dynamic_solid: Array[Vector2i] = []

var _goal := {}
var _target := Vector3.ZERO
var _near := 1.2
var _path := PackedVector3Array()
var _lengths := PackedFloat32Array()
var _repath_t := 0.0
var _path_from := Vector3.INF
var _alpha := 0.0
var _time := 0.0

var _chevrons: MultiMeshInstance3D
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial


static func is_enabled() -> bool:
	if not _enabled_loaded:
		_enabled_loaded = true
		_enabled = bool(Settings.read("guide", true))
	return _enabled


static func set_enabled(on: bool) -> void:
	_enabled_loaded = true
	_enabled = on
	Settings.write("guide", on)


func _ready() -> void:
	name = "PathGuide"
	_loc = get_parent() as Node3D
	_player = _loc.get_node_or_null("Player") as Node3D
	_bounds = _loc.get("bounds") if _loc.get("bounds") != null else Rect2(-20, -15, 46, 42)
	_build_visuals()
	# 물리 공간에 몸들이 다 들어간 뒤(다음 프레임) 칸을 찍는다.
	_build_grid.call_deferred()


# ---------------------------------------------------------------- 목적지

## 지금 안내할 곳: {"at": 장소 id, "pos": 위치(그 장소에 있을 때만), "near": 이만큼 가까우면 도착, "why": 이유}
## 안내할 곳이 없으면 빈 사전.
func current_goal() -> Dictionary:
	var here: StringName = World.location
	# 빈 물뿌리개를 들고 있으면 무엇보다 먼저 물 뜨는 곳으로.
	var refill := _refill_goal(here)
	if not refill.is_empty():
		return refill
	var tut := get_tree().get_first_node_in_group(&"tutorial")
	if tut and tut.call("is_active"):
		var g := _tutorial_goal(tut.call("current_id"), here)
		if not g.is_empty():
			return g
	# 튜토리얼이 아닌 일은 마을 안에서만 안내한다(농장에서 일하는 동안 출입구 쪽 화살표가 계속 보이면 성가시다).
	if here != &"town":
		return {}
	for r: Dictionary in Requests.active:
		if Requests.can_deliver(r):
			return _town_goal(&"request", here, "Props/NoticeBoard", 1.4)
	if Requests.big_can_finish():
		return _town_goal(&"request", here, "Props/NoticeBoard", 1.4)
	if Festivals.is_on() and not Festivals.has_played():
		var host := _npc(&"sol")
		if host:
			return {"at": &"town", "pos": host.global_position, "near": 1.4, "why": &"festival"}
		return _town_goal(&"festival", here, "Markers/FountainSouth", 1.4)
	return {}


## 빈 물뿌리개를 들고 있을 때 물 뜨는 곳: 농장은 가장 가까운 연못 가, 마을은 광장 분수(겨울에 얼면 농장 연못으로).
## 물이 남아 있거나 다른 것을 들고 있으면 빈 사전.
func _refill_goal(here: StringName) -> Dictionary:
	var item := Inventory.selected_item()
	if item == null or item.tool != ItemData.Tool.WATERING_CAN or PlayerState.water > 0:
		return {}
	var grid := _loc.get_node_or_null("FarmGrid") as FarmGrid
	if grid:
		var p: Variant = _pond_target(grid)
		return {} if p == null else {"at": here, "pos": p, "near": 1.6, "why": &"refill"}
	for n in get_tree().get_nodes_in_group(FountainWater.GROUP):
		var f := n as FountainWater
		if f and f.is_flowing() and _loc.is_ancestor_of(f):
			return {"at": here, "pos": f.global_position, "near": FountainWater.REFILL_REACH - 0.3, "why": &"refill"}
	return {"at": &"farm", "why": &"refill"} if here != &"farm" else {}


func _tutorial_goal(step: StringName, here: StringName) -> Dictionary:
	match step:
		&"till", &"plant", &"water", &"plant_all", &"harvest":
			if here != &"farm":
				return {} if step == &"harvest" else {"at": &"farm", "why": step}
			var cell: Variant = _field_target(step)
			if cell == null:
				return {}
			if cell is Vector3:
				return {"at": &"farm", "pos": cell, "near": 1.5, "why": step}
			return {"at": &"farm", "pos": Player.cell_center(cell), "near": 1.25, "why": step}
		&"sleep", &"settle":
			return _farm_goal(step, here, "Props/Door", 1.3)
		&"ship":
			if not _has_produce():
				return {}
			return _farm_goal(step, here, "Props/ShippingBin", 1.5)
		&"go_town":
			return {"at": &"town", "why": step} if here != &"town" else {}
		&"talk":
			if here != &"town":
				return {"at": &"town", "why": step}
			var best: Node3D = null
			for id: StringName in Relationships.npcs:
				var n := _npc(id)
				if n and (best == null or _dist(n) < _dist(best)):
					best = n
			return {} if best == null else {"at": &"town", "pos": best.global_position, "near": 1.5, "why": step}
		&"buy":
			var mira := _npc(&"mira")
			if here == &"town" and mira:
				return {"at": &"town", "pos": mira.global_position, "near": 1.9, "why": step}
			return _town_goal(step, here, "Markers/StoreCounter", 1.9)
		&"mail":
			return _farm_goal(step, here, "Props/Mailbox", 1.4)
	return _news_goal(step, here)


## 새 소식은 그 일을 하는 장소 안에서만 안내한다(다른 장소로 가는 출입구 화살표는 하루 내내 따라다니면 성가시다).
func _news_goal(id: StringName, here: StringName) -> Dictionary:
	match id:
		&"n_fish":
			var grid := _loc.get_node_or_null("FarmGrid") as FarmGrid
			if grid == null or not Fishing.rod_given:
				return {}
			var p: Variant = _pond_target(grid)
			return {} if p == null else {"at": here, "pos": p, "near": 1.6, "why": id}
		&"n_pet":
			if here != &"farm":
				return {}
			for d in get_tree().get_nodes_in_group(&"pet"):
				if d is Node3D and _loc.is_ancestor_of(d):
					return {"at": here, "pos": (d as Node3D).global_position, "near": 1.4, "why": id}
			return {}
		&"n_cook":
			return _farm_goal(id, here, "Props/Cauldron", 1.5) if here == &"farm" else {}
		&"n_board":
			return _town_goal(id, here, "Props/NoticeBoard", 1.4) if here == &"town" else {}
		&"n_bau", &"n_project", &"n_festival", &"n_gift", &"n_bouquet", &"n_propose":
			if here != &"town":
				return {}
			var who := _news_npc(id)
			var n := _npc(who) if who != &"" else null
			return {} if n == null else {"at": here, "pos": n.global_position, "near": 1.5, "why": id}
	return {}


## 새 소식에서 찾아갈 주민. 선물은 가장 가까운 주민.
func _news_npc(id: StringName) -> StringName:
	match id:
		&"n_bau":
			return &"bau"
		&"n_project", &"n_festival":
			return &"sol"
		&"n_gift":
			var best: Node3D = null
			var best_id: StringName = &""
			for nid: StringName in Relationships.npcs:
				var n := _npc(nid)
				if n and (best == null or _dist(n) < _dist(best)):
					best = n
					best_id = nid
			return best_id
		&"n_bouquet":
			if Inventory.count_of(Romance.BOUQUET) == 0:
				return &"mira"
			var top: StringName = &""
			for nid: StringName in Relationships.npcs:
				var d := Relationships.npc(nid)
				if d.marriageable and Relationships.hearts(nid) >= Romance.DATE_HEARTS and (top == &"" or Relationships.points_of(nid) > Relationships.points_of(top)):
					top = nid
			return top
		&"n_propose":
			return Romance.partner if Inventory.count_of(Romance.GEESE) > 0 else &"bau"
	return &""


## 밭에서 지금 단계에 맞는 칸(가장 가까운 것). 물이 떨어졌으면 연못 쪽 위치(Vector3). 없으면 null.
func _field_target(step: StringName) -> Variant:
	var grid := _loc.get_node_or_null("FarmGrid") as FarmGrid
	if grid == null:
		return null
	var seeds := Inventory.count_of(Tutorial.START_SEEDS)
	var crop_id: StringName = ItemDB.item(Tutorial.START_SEEDS).crop_id if ItemDB.item(Tutorial.START_SEEDS) else &""
	var plantable := func(c: Vector2i) -> bool: return grid.can_plant(c, crop_id)
	var tillable := func(c: Vector2i) -> bool: return grid.tool_action(ItemData.Tool.HOE, c) == &"till"
	var thirsty := func(c: Vector2i) -> bool: return grid.has_crop(c) and grid.can_water(c)
	match step:
		&"till":
			return _nearest_cell(grid, tillable)
		&"plant":
			var c: Variant = _nearest_cell(grid, plantable)
			return c if c != null else _nearest_cell(grid, tillable)
		&"water":
			if PlayerState.water <= 0:
				return _pond_target(grid)
			return _nearest_cell(grid, thirsty)
		&"plant_all":
			if seeds > 0:
				var c: Variant = _nearest_cell(grid, plantable)
				return c if c != null else _nearest_cell(grid, tillable)
			if _nearest_cell(grid, thirsty) != null and PlayerState.water <= 0:
				return _pond_target(grid)
			return _nearest_cell(grid, thirsty)
		&"harvest":
			return _nearest_cell(grid, func(c: Vector2i) -> bool: return grid.harvestable(c))
	return null


func _nearest_cell(grid: FarmGrid, test: Callable) -> Variant:
	var best: Variant = null
	var best_d := INF
	var me := _player.global_position if _player else Vector3.ZERO
	for x in range(grid.area.position.x, grid.area.end.x):
		for z in range(grid.area.position.y, grid.area.end.y):
			var c := Vector2i(x, z)
			if test.call(c):
				var d := Player.cell_center(c).distance_squared_to(Vector3(me.x, 0, me.z))
				if d < best_d:
					best_d = d
					best = c
	return best


## 연못 가장자리에서 플레이어에게 가장 가까운 물 칸 가운데
func _pond_target(grid: FarmGrid) -> Variant:
	var best: Variant = null
	var best_d := INF
	var me := _player.global_position if _player else Vector3.ZERO
	for c: Vector2i in grid.water_cells:
		var p := Player.cell_center(c)
		var d := p.distance_squared_to(Vector3(me.x, 0, me.z))
		if d < best_d:
			best_d = d
			best = p
	return best


func _farm_goal(why: StringName, here: StringName, path: String, near: float) -> Dictionary:
	if here != &"farm":
		return {"at": &"farm", "why": why}
	var n := _loc.get_node_or_null(path) as Node3D
	return {} if n == null else {"at": &"farm", "pos": n.global_position, "near": near, "why": why}


func _town_goal(why: StringName, here: StringName, path: String, near: float) -> Dictionary:
	if here != &"town":
		return {"at": &"town", "why": why}
	var n := _loc.get_node_or_null(path) as Node3D
	return {} if n == null else {"at": &"town", "pos": n.global_position, "near": near, "why": why}


## 밖에 나와 있는 마을 사람(집 안에 있으면 null)
func _npc(id: StringName) -> Node3D:
	var n := _loc.get_node_or_null("Npcs/" + String(id)) as Node3D
	return n if n and n.visible else null


func _dist(n: Node3D) -> float:
	return n.global_position.distance_to(_player.global_position) if _player else 0.0


func _has_produce() -> bool:
	for i in Inventory.slots.size():
		var item := Inventory.item_at(i)
		if item and item.kind == ItemData.Kind.PRODUCE:
			return true
	return false


## 다른 장소로 가는 출입구 위치
func _exit_to(at: StringName) -> Variant:
	for c in _loc.get_children():
		if c is LocationExit and c.to == at:
			return (c as Node3D).global_position
	return null


# ---------------------------------------------------------------- 길 찾기 칸

## 장소의 막힌 곳이 바뀌었을 때(온실을 다 지었을 때 등) 칸을 다시 찍는다.
func rebuild() -> void:
	_build_grid.call_deferred()


func _build_grid() -> void:
	if not is_inside_tree():
		return
	_grid_gen += 1
	var gen := _grid_gen
	await get_tree().physics_frame
	if not is_inside_tree() or gen != _grid_gen:
		return
	# 새 칸은 따로 찍고 다 찍은 뒤 바꿔 끼운다(다시 찍는 동안에도 앞의 칸으로 길을 찾는다).
	var solid := {}
	var w := ceili(_bounds.size.x / CELL)
	var h := ceili(_bounds.size.y / CELL)
	var astar := AStarGrid2D.new()
	astar.region = Rect2i(0, 0, w, h)
	astar.cell_size = Vector2(CELL, CELL)
	astar.offset = _bounds.position + Vector2(CELL, CELL) * 0.5
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	# 마을 사람(움직이는 몸)과 밭의 돌·나뭇가지(날마다 바뀜)는 빼고 찍는다.
	var exclude: Array[RID] = []
	for holder in ["FarmGrid", "Npcs", "Player"]:
		var n := _loc.get_node_or_null(holder)
		if n:
			_collect_bodies(n, exclude)
	var shape := SphereShape3D.new()
	shape.radius = AGENT
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collide_with_areas = false
	q.exclude = exclude
	var space := get_world_3d().direct_space_state
	var done := 0
	for y in h:
		for x in w:
			var p := astar.get_point_position(Vector2i(x, y))
			q.transform = Transform3D(Basis(), Vector3(p.x, 0.5, p.y))
			if not space.intersect_shape(q, 1).is_empty():
				astar.set_point_solid(Vector2i(x, y), true)
				solid[Vector2i(x, y)] = true
			done += 1
			if done % BUILD_PER_FRAME == 0:
				await get_tree().physics_frame
				if not is_inside_tree() or gen != _grid_gen:
					return
				space = get_world_3d().direct_space_state
	_astar = astar
	_static_solid = solid
	_dynamic_solid.clear()
	_update_dynamic_solid()
	_ready_grid = true
	_repath_t = 0.0


func _collect_bodies(n: Node, out: Array[RID]) -> void:
	if n is CollisionObject3D:
		out.append((n as CollisionObject3D).get_rid())
	for c in n.get_children():
		_collect_bodies(c, out)


## 밭의 돌·나뭇가지 칸을 막는다(잡초는 밟고 지나갈 수 있다).
func _update_dynamic_solid() -> void:
	for id in _dynamic_solid:
		_astar.set_point_solid(id, _static_solid.has(id))
	_dynamic_solid.clear()
	var grid := _loc.get_node_or_null("FarmGrid") as FarmGrid
	if grid == null:
		return
	for cell: Vector2i in grid.cells:
		var d := grid.debris_at(cell)
		if d == &"" or d == &"weed":
			continue
		var c := Player.cell_center(cell)
		for ox in [-0.25, 0.25]:
			for oz in [-0.25, 0.25]:
				var id := _id_of(Vector3(c.x + ox, 0, c.z + oz))
				if _astar.is_in_boundsv(id) and not _astar.is_point_solid(id):
					_astar.set_point_solid(id, true)
					_dynamic_solid.append(id)


func _id_of(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x - _bounds.position.x) / CELL), floori((p.z - _bounds.position.y) / CELL))


func _walkable(id: Vector2i) -> bool:
	return _astar.is_in_boundsv(id) and not _astar.is_point_solid(id)


## 막힌 칸이면 가장 가까운 걸을 수 있는 칸(둘레를 넓혀 가며 찾는다)
func _nearest_open(id: Vector2i) -> Variant:
	if _walkable(id):
		return id
	for r in range(1, 9):
		var best: Variant = null
		var best_d := INF
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := id + Vector2i(dx, dy)
				if _walkable(c) and Vector2(dx, dy).length_squared() < best_d:
					best_d = Vector2(dx, dy).length_squared()
					best = c
		if best != null:
			return best
	return null


func _find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	_update_dynamic_solid()
	var a: Variant = _nearest_open(_id_of(from))
	var b: Variant = _nearest_open(_id_of(to))
	if a == null or b == null:
		return PackedVector3Array()
	var ids := _astar.get_id_path(a, b, true)
	var pts := PackedVector2Array()
	pts.append(Vector2(from.x, from.z))
	for id in ids:
		pts.append(_astar.get_point_position(id))
	# 목적지가 걸을 수 있는 칸이면 정확히 그 자리까지
	if _walkable(_id_of(to)):
		pts.append(Vector2(to.x, to.z))
	pts = _smooth(pts)
	var out := PackedVector3Array()
	for p in pts:
		out.append(Vector3(p.x, 0.0, p.y))
	return out


## 칸 사이로 곧게 보이는 점은 건너뛰어 길을 펴 준다.
func _smooth(pts: PackedVector2Array) -> PackedVector2Array:
	if pts.size() <= 2:
		return pts
	var out := PackedVector2Array([pts[0]])
	var i := 0
	while i < pts.size() - 1:
		var j := i + 1
		while j + 1 < pts.size() and _clear(pts[i], pts[j + 1]):
			j += 1
		out.append(pts[j])
		i = j
	return out


func _clear(a: Vector2, b: Vector2) -> bool:
	var n := maxi(1, ceili(a.distance_to(b) / (CELL * 0.4)))
	for k in range(1, n):
		var p := a.lerp(b, float(k) / n)
		if not _walkable(_id_of(Vector3(p.x, 0, p.y))):
			return false
	return true


# ---------------------------------------------------------------- 모습

func _build_visuals() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = CHEVRON_SHADER
	plane.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = plane
	mm.instance_count = MAX_CHEVRONS
	mm.visible_instance_count = 0
	_chevrons = MultiMeshInstance3D.new()
	_chevrons.name = "Chevrons"
	_chevrons.multimesh = mm
	_chevrons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chevrons.top_level = true
	# 화살표가 화면 밖에 있어도 늘 그린다(몇 개뿐이라 싸다).
	_chevrons.custom_aabb = AABB(Vector3(-200, -1, -200), Vector3(400, 2, 400))
	add_child(_chevrons)

	var ring_mesh := PlaneMesh.new()
	ring_mesh.size = Vector2(1.5, 1.5)
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = RING_SHADER
	ring_mesh.material = _ring_mat
	_ring = MeshInstance3D.new()
	_ring.name = "Ring"
	_ring.mesh = ring_mesh
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.top_level = true
	_ring.visible = false
	add_child(_ring)


func _process(delta: float) -> void:
	_time += delta
	var want := _ready_grid and is_enabled() and _player != null and _player.get("playing") == null and not World.is_busy()
	if want:
		_repath_t -= delta
		var moved := _path_from.distance_to(_player.global_position) if _path_from != Vector3.INF else INF
		if _repath_t <= 0.0 or moved > REPATH_MOVE:
			_repath_t = REPATH
			_refresh_path()
		want = not _path.is_empty() and not _arrived()
	_alpha = move_toward(_alpha, 1.0 if want else 0.0, delta / 0.3)
	_draw()


func _refresh_path() -> void:
	_path_from = _player.global_position
	_goal = current_goal()
	_path = PackedVector3Array()
	if _goal.is_empty():
		return
	var to: Variant = _goal.get("pos") if _goal["at"] == World.location else _exit_to(_goal["at"])
	if to == null:
		return
	_target = to
	_near = float(_goal.get("near", 1.2)) if _goal["at"] == World.location else 0.0
	_path = _find_path(_player.global_position, _target)
	_lengths = PackedFloat32Array([0.0])
	for i in range(1, _path.size()):
		_lengths.append(_lengths[i - 1] + _path[i - 1].distance_to(_path[i]))


func _arrived() -> bool:
	if _near <= 0.0:
		return false
	var d := Vector2(_player.global_position.x - _target.x, _player.global_position.z - _target.z).length()
	return d <= _near


func total_length() -> float:
	return _lengths[_lengths.size() - 1] if _lengths.size() > 0 else 0.0


## 길 위 s(m) 자리와 그곳의 방향
func _at(s: float) -> Array:
	s = clampf(s, 0.0, total_length())
	for i in range(1, _path.size()):
		if s <= _lengths[i] or i == _path.size() - 1:
			var seg := _lengths[i] - _lengths[i - 1]
			var u := 0.0 if seg <= 0.0 else (s - _lengths[i - 1]) / seg
			return [_path[i - 1].lerp(_path[i], clampf(u, 0.0, 1.0)), (_path[i] - _path[i - 1]).normalized()]
	return [_path[0], Vector3.BACK]


## 플레이어가 길 위 어디쯤 있는지(가장 가까운 점까지 길이)
func _progress() -> float:
	var me := Vector3(_player.global_position.x, 0, _player.global_position.z)
	var best := 0.0
	var best_d := INF
	for i in range(1, _path.size()):
		var p := Geometry3D.get_closest_point_to_segment(me, _path[i - 1], _path[i])
		var d := p.distance_squared_to(me)
		if d < best_d:
			best_d = d
			best = _lengths[i - 1] + _path[i - 1].distance_to(p)
	return best


func _draw() -> void:
	var mm := _chevrons.multimesh
	if _alpha <= 0.0 or _path.size() < 2:
		mm.visible_instance_count = 0
		_ring.visible = false
		return
	var total := total_length()
	var s0 := _progress() + GAP
	var s1 := minf(s0 + SHOW, total - (0.75 if _near > 0.0 else 0.0))
	# 목적지에서 거꾸로 잰 거리에 맞춰 놓아야 길을 다시 찾아도 화살표가 튀지 않는다.
	var phase := fmod(_time * FLOW, SPACING)
	var n := 0
	var k := 0
	while n < MAX_CHEVRONS:
		var from_end := (k + 1) * SPACING - phase
		k += 1
		var s := total - from_end
		if s < s0:
			break
		if s > s1:
			continue
		var a := clampf((s - s0) / 0.8, 0.0, 1.0)
		if s0 + SHOW < total:
			a *= clampf((s0 + SHOW - s) / 2.0, 0.0, 1.0)
		var at := _at(s)
		var dir: Vector3 = (_at(s + 0.3)[0] - _at(s - 0.3)[0])
		dir.y = 0.0
		if dir.length() < 0.01:
			dir = at[1]
		var basis := Basis.looking_at(-dir.normalized(), Vector3.UP).scaled(Vector3.ONE * SIZE)
		mm.set_instance_transform(n, Transform3D(basis, (at[0] as Vector3) + Vector3(0, LIFT, 0)))
		mm.set_instance_custom_data(n, Color(a * _alpha, 0, 0, 0))
		n += 1
	mm.visible_instance_count = n
	# 도착 표시: 목적지가 보여 주는 길이 안에 있을 때
	_ring.visible = _near > 0.0 and total - s0 <= SHOW + 1.0
	if _ring.visible:
		_ring.global_position = _path[_path.size() - 1] + Vector3(0, LIFT + 0.01, 0)
		_ring_mat.set_shader_parameter("alpha", _alpha)


## 검사용: 지금 그리는 화살표 수, 길 길이, 목적지
func debug_state() -> Dictionary:
	return {
		"ready": _ready_grid, "chevrons": _chevrons.multimesh.visible_instance_count, "length": total_length(),
		"target": _target, "goal": _goal, "ring": _ring.visible, "alpha": _alpha,
	}
