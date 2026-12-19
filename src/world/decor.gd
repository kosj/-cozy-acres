class_name Decor
extends Node3D
## 월드 꾸미기: 들꽃·덤불·가장자리 나무·작은 돌을 무리로 흩뿌린다.
## 종류마다 MultiMesh 하나라 그리기 한 번이다. 부딪힘은 없다(꽃·덤불은 밟고 지나가도 되는 곳에만,
## 덤불·나무는 걸어 다니는 범위 밖이나 벽에 붙여 둔다).
## 장소 스크립트가 avoid_*(피할 곳)와 무리를 정하고 build() 한다. 길·광장은 Location 에서 읽는다.

enum Kind { DAISY, BUTTERCUP, COSMOS, VIOLET, BUSH, TREE, ROCK }
const FLOWERS := [Kind.DAISY, Kind.BUTTERCUP, Kind.COSMOS, Kind.VIOLET]

const FLOWER_SHADER := preload("res://assets/shaders/decor_flower.gdshader")
const BUSH_SHADER := preload("res://assets/shaders/decor_bush.gdshader")
const FLOWER_ATLAS := preload("res://assets/textures/decor/wildflowers.png")
const LEAVES := preload("res://assets/textures/decor/leaves.png")
const TREE := preload("res://assets/models/trees/tree_oak.glb")
## 숲 가장자리용으로 줄인 같은 나무(삼각형 840개, tools/blender/make_far_tree.py). 재질은 원래 나무 것을 쓴다.
const TREE_FAR := preload("res://assets/models/trees/tree_oak_far.obj")
const ROCK := preload("res://assets/models/debris/rock_stone.glb")

## 피할 곳: 사각형(x, z, 너비, 깊이), 원(x, z, 반지름)
var avoid_rects: Array[Rect2] = []
var avoid_circles: Array[Vector3] = []
## 원·사각형이 아닌 곳(연못 등): (p: Vector2, margin: float) -> bool, 참이면 비운다
var avoid_fn: Callable
## 길 가장자리에서 이만큼 더 띄운다(m)
var path_margin := 0.35

var _paths: Array[Vector4] = []
var _path_width := 1.7
var _plazas: Array[Vector4] = []
## 이 사각형(걸어 다니는 범위) 안의 덤불에는 부딪힘 기둥을 세운다.
var solid_area := Rect2()
## 화면 밖 덩어리를 통째로 건너뛰도록 이 크기(m) 칸마다 MultiMesh 를 나눈다.
## 덤불·꽃처럼 많은 것은 칸을 작게, 나무는 크게 나눈다(그리기 횟수와 화면 밖 건너뛰기 사이 타협).
const CHUNK := 20.0

## 꽃 네 종류는 메시 하나를 같이 쓰고 인스턴스마다 아틀라스 칸(custom data)만 다르다 → 칸마다 그리기 한 번.
var _items := {}  # Vector3i(무리 종류, 칸 x, 칸 z) -> Array[[Transform3D, 아틀라스 칸]]
var _rng := RandomNumberGenerator.new()
var _thin: Array[MultiMeshInstance3D] = []  # 품질에 따라 개수를 줄이는 것(꽃·돌)
var _trees: Array[MultiMeshInstance3D] = []


func setup(location: Location) -> void:
	_paths = location.paths
	_plazas = location.plazas
	solid_area = location.bounds


func is_free(p: Vector2, margin := 0.0) -> bool:
	for r in avoid_rects:
		if r.grow(margin).has_point(p):
			return false
	for c in avoid_circles:
		if p.distance_to(Vector2(c.x, c.y)) < c.z + margin:
			return false
	if avoid_fn.is_valid() and avoid_fn.call(p, margin):
		return false
	for s in _paths:
		if _seg_dist(p, Vector2(s.x, s.y), Vector2(s.z, s.w)) < _path_width * 0.5 + path_margin + margin:
			return false
	for c in _plazas:
		if p.distance_to(Vector2(c.x, c.y)) < c.z + 0.3 + margin:
			return false
	return true


## 들꽃 무리: 가운데가 빽빽하고 가장자리로 갈수록 성기다. kinds 를 비우면 네 가지를 섞는다.
func flowers(center: Vector2, radius: float, count: int, seed: int, kinds: Array = []) -> void:
	_rng.seed = seed
	var pool: Array = kinds if not kinds.is_empty() else FLOWERS
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 6:
		tries += 1
		var a := _rng.randf() * TAU
		var r := radius * pow(_rng.randf(), 0.75)
		var p := center + Vector2(cos(a), sin(a)) * r
		if not is_free(p):
			continue
		var kind: int = pool[_rng.randi() % pool.size()]
		var s := _rng.randf_range(0.7, 1.1)
		_add(kind, Transform3D(Basis.from_scale(Vector3(s, s * _rng.randf_range(0.85, 1.15), s)), Vector3(p.x, 0.0, p.y)))
		placed += 1


## 선을 따라 덤불을 놓는다(울타리 밑, 건물 벽, 맵 가장자리).
## 줄 맞춘 공처럼 보이지 않게 자리마다 1~3개를 뭉치고, 가끔 건너뛴다.
func bush_line(a: Vector2, b: Vector2, spacing: float, seed: int, jitter := 0.35, size := Vector2(0.8, 1.25)) -> void:
	_rng.seed = seed
	var n := maxi(1, int(a.distance_to(b) / spacing))
	var side := (b - a).orthogonal().normalized()
	for i in n + 1:
		if n > 3 and _rng.randf() < 0.2:
			continue
		var center := a.lerp(b, (float(i) + _rng.randf_range(-0.3, 0.3)) / n)
		var clump := 1 if spacing < 1.4 else _rng.randi_range(1, 3)
		for k in clump:
			var p := center + Vector2(_rng.randf_range(-jitter, jitter), _rng.randf_range(-jitter, jitter))
			if k > 0:
				p += (b - a).normalized() * _rng.randf_range(-0.6, 0.6) + side * _rng.randf_range(-0.5, 0.5)
			if not is_free(p, 0.3):
				continue
			var s := _rng.randf_range(size.x, size.y) * (1.0 if k == 0 else 0.75)
			_add(Kind.BUSH, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.75, 1.0), s)), Vector3(p.x, 0.0, p.y)))


## 걸어 다니는 범위 바깥 둘레에 나무를 몇 줄 심어 숲 가장자리를 만든다.
## 카메라가 남쪽 위에서 보므로 남쪽 줄은 south_gap 만큼 더 떨어뜨려 플레이어를 가리지 않게 한다.
func tree_ring(inner: Rect2, depth: float, spacing: float, seed: int, skip: Array[Rect2] = [], south_gap := 4.0) -> void:
	_rng.seed = seed
	var outer := inner.grow(depth)
	outer.size.y += south_gap
	var keep_out := inner.grow_individual(0.8, 0.8, 0.8, south_gap)
	var x := outer.position.x
	while x <= outer.end.x:
		var y := outer.position.y
		while y <= outer.end.y:
			var p := Vector2(x, y) + Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * spacing * 0.4
			y += spacing
			if keep_out.has_point(p):
				continue
			var blocked := false
			for r in skip:
				if r.has_point(p):
					blocked = true
			if blocked or not is_free(p, 0.8):
				continue
			# 안쪽 줄은 조금 작게, 바깥으로 갈수록 크게 해서 숲이 깊어 보이게 한다.
			var depth_t := clampf(-_inside(inner, p) / depth, 0.0, 1.0)
			var s := _rng.randf_range(0.8, 1.05) + depth_t * 0.3
			_add(Kind.TREE, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(p.x, 0.0, p.y)))
		x += spacing


## 작은 돌 몇 개(길가, 연못가).
func rocks(center: Vector2, radius: float, count: int, seed: int) -> void:
	_rng.seed = seed
	for i in count:
		var a := _rng.randf() * TAU
		var p := center + Vector2(cos(a), sin(a)) * radius * sqrt(_rng.randf())
		if not is_free(p, 0.1):
			continue
		var s := _rng.randf_range(0.35, 0.7)
		_add(Kind.ROCK, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.6, 1.0), s)), Vector3(p.x, -0.02, p.y)))


func build() -> void:
	var solid := StaticBody3D.new()
	solid.name = "BushCollision"
	for key: Vector3i in _items:
		var kind := key.x
		var list: Array = _items[key]
		# 같은 씨앗이면 늘 같은 순서로 섞는다: 품질이 낮을 때 앞쪽 일부만 그려도 고르게 성겨진다.
		_rng.seed = key.x * 7919 + key.y * 131 + key.z
		for i in range(list.size() - 1, 0, -1):
			var j := _rng.randi() % (i + 1)
			var tmp: Array = list[i]
			list[i] = list[j]
			list[j] = tmp
		var flower := kind == Kind.DAISY
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = flower
		mm.mesh = _mesh_for(kind)
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			if flower:
				mm.set_instance_custom_data(i, Color(float(list[i][1]) / FLOWERS.size(), 0.0, 0.0, 0.0))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d_%d" % ["FLOWER" if flower else Kind.keys()[kind], key.y, key.z]
		mmi.multimesh = mm
		# 꽃·돌은 그림자를 드리우지 않는다(작고 많아서 그림자 그리기가 아깝다).
		# 숲 가장자리 나무도 그림자를 끈다: 빽빽한 숲은 서로 그림자를 드리워 검은 덩어리가 되고, 그림자 패스도 무겁다.
		# 대신 땅 셰이더가 숲 바닥을 어둡게 칠한다.
		var shadow := kind == Kind.BUSH
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if flower:
			mmi.material_override = _flower_material()
		if flower or kind == Kind.ROCK:
			_thin.append(mmi)
		if kind == Kind.TREE:
			_trees.append(mmi)
		if kind == Kind.BUSH:
			for item: Array in list:
				var xf: Transform3D = item[0]
				if solid_area.has_area() and solid_area.has_point(Vector2(xf.origin.x, xf.origin.z)):
					var shape := CollisionShape3D.new()
					var cyl := CylinderShape3D.new()
					cyl.radius = 0.42 * xf.basis.get_scale().x
					cyl.height = 1.0
					shape.shape = cyl
					shape.position = xf.origin + Vector3(0, 0.5, 0)
					solid.add_child(shape)
		add_child(mmi)
	if solid.get_child_count() > 0:
		add_child(solid)
	else:
		solid.free()
	EventBus.quality_changed.connect(_apply_quality)
	_apply_quality()


func _apply_quality(_preset: int = 0) -> void:
	var density := float(Quality.value("foliage_density"))
	for mmi in _thin:
		mmi.multimesh.visible_instance_count = ceili(mmi.multimesh.instance_count * clampf(density * 1.25, 0.5, 1.0))
	for mmi in _trees:
		mmi.multimesh.visible_instance_count = ceili(mmi.multimesh.instance_count * clampf(density * 1.5, 0.75, 1.0))


## 놓인 자리 전부: [무리 이름("FLOWER"/"BUSH"/"TREE"/"ROCK"), 변환]. 테스트용(헤드리스에서는 MultiMesh 에서 다시 읽을 수 없다).
func placements() -> Array:
	var out := []
	for key: Vector3i in _items:
		var group: String = "FLOWER" if key.x == Kind.DAISY else Kind.keys()[key.x]
		for item: Array in _items[key]:
			out.append([group, item[0]])
	return out


## 놓인 개수. 꽃은 종류별로 센다.
func count(kind: Kind) -> int:
	var n := 0
	var group := Kind.DAISY if kind in FLOWERS else kind
	for key: Vector3i in _items:
		if key.x == group:
			for item: Array in _items[key]:
				if group != Kind.DAISY or FLOWERS[item[1]] == kind:
					n += 1
	return n


func _add(kind: int, xf: Transform3D) -> void:
	var cell := FLOWERS.find(kind)
	var group := Kind.DAISY if cell >= 0 else kind
	var key := Vector3i(group, floori(xf.origin.x / CHUNK), floori(xf.origin.z / CHUNK))
	if not _items.has(key):
		_items[key] = []
	_items[key].append([xf, maxi(cell, 0)])


# ---------------------------------------------------------------- 메시

static var _mesh_cache := {}
static var _flower_mat: ShaderMaterial


func _mesh_for(kind: int) -> Mesh:
	if _mesh_cache.has(kind):
		return _mesh_cache[kind]
	var m: Mesh
	match kind:
		Kind.BUSH:
			m = _bush_mesh()
		Kind.TREE:
			m = _far_tree_mesh()
		Kind.ROCK:
			m = _model_mesh(ROCK, false)
		_:
			m = _flower_mesh()
	_mesh_cache[kind] = m
	return m


## 사각형 한 장(셰이더가 카메라 쪽으로 돌려 세우고, 인스턴스 custom data 로 아틀라스 칸을 고른다).
const FLOWER_W := 0.9
const FLOWER_H := 0.85


func _flower_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var u0 := 0.0
	var u1 := 1.0
	var corners := [Vector3(-FLOWER_W * 0.5, 0, 0), Vector3(FLOWER_W * 0.5, 0, 0), Vector3(FLOWER_W * 0.5, FLOWER_H, 0), Vector3(-FLOWER_W * 0.5, FLOWER_H, 0)]
	var uvs := [Vector2(u0, 1), Vector2(u1, 1), Vector2(u1, 0), Vector2(u0, 0)]
	for idx in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3.UP)
		st.set_uv(uvs[idx])
		st.add_vertex(corners[idx])
	var m := st.commit()
	# 어느 쪽으로 돌아서든 잘리지 않게 넉넉한 상자
	m.custom_aabb = AABB(Vector3(-0.6, 0, -0.6), Vector3(1.2, FLOWER_H + 0.1, 1.2))
	return m


func _flower_material() -> ShaderMaterial:
	if _flower_mat == null:
		_flower_mat = ShaderMaterial.new()
		_flower_mat.shader = FLOWER_SHADER
		_flower_mat.set_shader_parameter("atlas", FLOWER_ATLAS)
		_flower_mat.set_shader_parameter("card_height", FLOWER_H)
		_flower_mat.set_shader_parameter("cells", float(FLOWERS.size()))
	return _flower_mat


## 덩어리 여러 개를 합친 덤불. 꼭짓점 색 알파에 높이(0 바닥~1 꼭대기)를 넣어 셰이더가 그늘과 흔들림에 쓴다.
## 보이지 않는 세모는 버린다(2026-12, 덤불 하나 576 → 약 300개): 땅에 눌린 바닥면(세 점 모두 높이 0)과
## 다른 덩어리 속에 통째로 묻힌 면. 덤불은 밭·마을 둘레에 수십 개라 한 프레임 삼각형의 3할을 차지했다(그림자 두 장 포함).
func _bush_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lumps := [[Vector3(0, 0.32, 0), 0.38], [Vector3(0.28, 0.24, 0.1), 0.28], [Vector3(-0.26, 0.22, -0.08), 0.3], [Vector3(0.05, 0.22, 0.27), 0.26], [Vector3(-0.08, 0.2, -0.28), 0.25], [Vector3(0.12, 0.48, -0.05), 0.24]]
	var sphere := SphereMesh.new()
	sphere.radial_segments = 8
	sphere.rings = 5
	var arr := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for li in lumps.size():
		var c: Vector3 = lumps[li][0]
		var r: float = lumps[li][1]
		for t in range(0, idx.size(), 3):
			var tri: Array[Vector3] = []
			var dirs: Array[Vector3] = []
			for k in 3:
				var v: Vector3 = verts[idx[t + k]]
				var dir := v.normalized()
				var bump := 1.0 + 0.12 * sin(dir.x * 7.0 + dir.z * 5.0 + c.x * 9.0) * cos(dir.y * 6.0 + c.z * 7.0)
				var p := c + dir * r * bump
				p.y = maxf(p.y, 0.0)
				tri.append(p)
				dirs.append(dir)
			if tri[0].y <= 0.0 and tri[1].y <= 0.0 and tri[2].y <= 0.0:
				continue  # 땅에 눌린 바닥면
			if _buried(tri, li, lumps):
				continue
			for k in 3:
				var p := tri[k]
				# 덤불 전체 가운데에서 바깥쪽 법선 + 덩어리 법선을 섞어 둥글고 부드럽게 보이게 한다.
				var n := ((p - Vector3(0, 0.15, 0)).normalized() * 0.6 + dirs[k] * 0.4).normalized()
				st.set_normal(n)
				st.set_color(Color(1, 1, 1, clampf(p.y / 0.75, 0.0, 1.0)))
				st.add_vertex(p)
	var m := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = BUSH_SHADER
	mat.set_shader_parameter("leaves", LEAVES)
	m.surface_set_material(0, mat)
	return m


## 세모의 세 점이 모두 다른 덩어리 속 깊이(그 덩어리 겉면의 가장 안쪽 0.88r 보다 더 안)에 있으면 묻힌 면이다.
static func _buried(tri: Array[Vector3], own: int, lumps: Array) -> bool:
	for li in lumps.size():
		if li == own:
			continue
		var c: Vector3 = lumps[li][0]
		var r: float = lumps[li][1] * 0.86
		if tri[0].distance_to(c) < r and tri[1].distance_to(c) < r and tri[2].distance_to(c) < r:
			return true
	return false


func _far_tree_mesh() -> Mesh:
	var mesh := TREE_FAR.duplicate() as Mesh
	var source := _model_mesh(TREE, true)
	mesh.surface_set_material(0, source.surface_get_material(0))
	return mesh


## glb 모델의 첫 메시(재질 포함). 나무는 바람 셰이더로 바꾼다.
func _model_mesh(scene: PackedScene, wind: bool) -> Mesh:
	var root := scene.instantiate() as Node3D
	if wind:
		WindMaterial.apply(root, 0.08, 4.2, 0.9, true)
	var mi := root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mesh := mi.mesh.duplicate() as Mesh
	for s in mesh.get_surface_count():
		mesh.surface_set_material(s, mi.get_active_material(s))
	# glb 안 메시 노드의 자리·크기(가져오기 때 붙은 변환)를 메시에 굽지 않았으므로 노드 변환은 1이어야 한다.
	root.free()
	return mesh


## 사각형 안쪽이면 양수(가장 가까운 변까지 거리), 바깥이면 음수.
static func _inside(r: Rect2, p: Vector2) -> float:
	return minf(minf(p.x - r.position.x, p.y - r.position.y), minf(r.end.x - p.x, r.end.y - p.y))


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.dot(ab), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)
