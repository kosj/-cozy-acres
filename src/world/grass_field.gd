class_name GrassField
extends MultiMeshInstance3D
## 땅 위에 풀 포기를 흩뿌린다. 한 번의 드로우콜로 그려지고, 품질 프리셋에 따라 개수가 줄어든다.
## 밭·집·연못·길처럼 비워야 할 곳은 exclude_rects(사각형)와 exclude_circles(원)로 뺀다.

@export var extent := Rect2(-24, -20, 52, 44)
## HIGH 프리셋 기준 포기 수. LOW는 foliage_density 비율만큼만 쓴다.
@export var max_tufts := 7000
@export var seed := 7
## 비울 사각형들 (x, z, 너비, 깊이)
@export var exclude_rects: Array[Rect2] = []
## 비울 원들 (x, z, 반지름)
@export var exclude_circles: Array[Vector3] = []

## 풀이 무리 지어 자라는 정도: 무리 안은 촘촘하고 키가 크고, 밖은 성기고 짧다.
const CLUMP_SCALE := 0.4
## 무리 모양을 정하는 난수판의 한 변(칸 하나 = 1 / CLUMP_SCALE m)
const CLUMP_CELLS := 32
const CLUMP_TALL := 1.5
## 무리 한가운데에 섞이는 강아지풀 수(HIGH 기준)
const FOXTAILS := 220

## 이 묶음의 노드가 clears_grass(Vector2) -> bool 로 원·사각형이 아닌 모양(연못 등)을 비운다.
const CLEAR_GROUP := &"grass_clear"
const SHADER := preload("res://assets/shaders/grass_blades.gdshader")
const BLADES := 6

var _clearers: Array[Node] = []
var _clumps := PackedFloat32Array()
var _foxtails: MultiMeshInstance3D


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	material_override = mat
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in CLUMP_CELLS * CLUMP_CELLS:
		_clumps.append(rng.randf())
	_foxtails = MultiMeshInstance3D.new()
	_foxtails.name = "Foxtails"
	_foxtails.material_override = mat
	_foxtails.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_foxtails)
	EventBus.quality_changed.connect(func(_p: int) -> void: rebuild())
	rebuild()


func rebuild() -> void:
	var count := int(max_tufts * float(Quality.value("foliage_density")))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var transforms: Array[Transform3D] = []
	var tries := 0
	_clearers = get_tree().get_nodes_in_group(CLEAR_GROUP) if is_inside_tree() else []
	while transforms.size() < count and tries < count * 4:
		tries += 1
		var p := Vector2(rng.randf_range(extent.position.x, extent.end.x), rng.randf_range(extent.position.y, extent.end.y))
		var clump := clump_at(p)
		# 무리 밖은 셋 중 하나꼴로만 남긴다
		if rng.randf() > lerpf(0.35, 1.0, clump) or _excluded(p):
			continue
		var s := rng.randf_range(0.7, 1.15) * lerpf(0.85, CLUMP_TALL, clump * clump)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.2), s))
		transforms.append(Transform3D(basis, Vector3(p.x, 0.0, p.y)))
	multimesh = _multi(_tuft_mesh(), transforms)
	# 강아지풀: 풀이 가장 우거진 곳에만
	var tails: Array[Transform3D] = []
	var want := int(FOXTAILS * float(Quality.value("foliage_density")))
	tries = 0
	while tails.size() < want and tries < want * 40:
		tries += 1
		var p := Vector2(rng.randf_range(extent.position.x, extent.end.x), rng.randf_range(extent.position.y, extent.end.y))
		if clump_at(p) < 0.72 or _excluded(p):
			continue
		tails.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.85, 1.2)), Vector3(p.x, 0.0, p.y)))
	_foxtails.multimesh = _multi(_foxtail_mesh(), tails)


## 그 자리의 풀이 우거진 정도(0 성김 ~ 1 무리 한가운데). 난수판의 네 칸을 부드럽게 섞는다.
## FastNoiseLite 는 쓰지 않는다: 배포용으로 줄인 웹 엔진에 없어 농장이 열리지 않는다(tests/web/engine_classes.py).
func clump_at(p: Vector2) -> float:
	p = (p * CLUMP_SCALE).rotated(0.6)  # 무리가 가로세로로 줄 서지 않게 판을 기울인다
	var cell := p.floor()
	var w := p - cell
	w = w * w * (Vector2(3, 3) - 2.0 * w)
	var x := posmod(int(cell.x), CLUMP_CELLS)
	var z := posmod(int(cell.y), CLUMP_CELLS) * CLUMP_CELLS
	var x1 := (x + 1) % CLUMP_CELLS
	var z1 := (z + CLUMP_CELLS) % (CLUMP_CELLS * CLUMP_CELLS)
	var v := lerpf(lerpf(_clumps[z + x], _clumps[z + x1], w.x), lerpf(_clumps[z1 + x], _clumps[z1 + x1], w.x), w.y)
	return smoothstep(0.41, 0.89, v)


func _multi(mesh: Mesh, transforms: Array[Transform3D]) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	return mm


func _excluded(p: Vector2) -> bool:
	for r in exclude_rects:
		if r.has_point(p):
			return true
	for c in exclude_circles:
		if p.distance_to(Vector2(c.x, c.y)) < c.z:
			return true
	for n in _clearers:
		if n.call(&"clears_grass", p):
			return true
	return false


## 풀잎 여러 장으로 된 포기 하나. 버텍스 색 알파에 뿌리(0)~끝(1)을 넣어 셰이더가 색과 흔들림에 쓴다.
func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in BLADES:
		var angle := TAU * i / BLADES + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(angle), 0, sin(angle))
		var side := dir.cross(Vector3.UP).normalized() * rng.randf_range(0.018, 0.028)
		var base := dir * rng.randf_range(0.0, 0.06)
		var h := rng.randf_range(0.18, 0.34)
		var lean := dir * rng.randf_range(0.04, 0.1)
		var tip := base + lean + Vector3(0, h, 0)
		for v in [[base - side, 0.0], [base + side, 0.0], [tip, 1.0]]:
			st.set_color(Color(1, 1, 1, v[1]))
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	return st.commit()


## 강아지풀 한 포기: 가는 줄기 셋과 통통한 이삭(네모뿔 둘을 맞붙인 모양). 버텍스 색 r = 0 이 이삭이다.
func _foxtail_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var add := func(p: Vector3, tip: float, head: bool) -> void:
		st.set_color(Color(0.0 if head else 1.0, 1, 1, tip))
		st.set_normal(Vector3.UP)
		st.add_vertex(p)
	for i in 3:
		var angle := TAU * i / 3.0 + rng.randf_range(-0.4, 0.4)
		var dir := Vector3(cos(angle), 0, sin(angle))
		var side := dir.cross(Vector3.UP) * 0.012
		var base := dir * 0.05
		var top := base + dir * rng.randf_range(0.05, 0.12) + Vector3(0, rng.randf_range(0.4, 0.55), 0)
		add.call(base - side, 0.0, false)
		add.call(base + side, 0.0, false)
		add.call(top, 0.8, false)
		# 이삭은 바깥으로 고개를 숙인다
		var axis := (dir * 0.55 + Vector3.UP).normalized()
		var a := axis.cross(dir.cross(Vector3.UP)).normalized() * 0.034
		var b := dir.cross(Vector3.UP).normalized() * 0.034
		var mid := top + axis * 0.07
		var end := top + axis * 0.17
		var ring := [mid + a, mid + b, mid - a, mid - b]
		for k in 4:
			var n: Vector3 = ring[(k + 1) % 4]
			add.call(top, 0.8, true)
			add.call(ring[k], 0.9, true)
			add.call(n, 0.9, true)
			add.call(ring[k], 0.9, true)
			add.call(end, 1.0, true)
			add.call(n, 0.9, true)
	return st.commit()
