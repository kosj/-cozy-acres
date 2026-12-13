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

## 이 묶음의 노드가 clears_grass(Vector2) -> bool 로 원·사각형이 아닌 모양(연못 등)을 비운다.
const CLEAR_GROUP := &"grass_clear"
const SHADER := preload("res://assets/shaders/grass_blades.gdshader")
const BLADES := 6

var _clearers: Array[Node] = []


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	material_override = mat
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
		if _excluded(p):
			continue
		var s := rng.randf_range(0.7, 1.25)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.2), s))
		transforms.append(Transform3D(basis, Vector3(p.x, 0.0, p.y)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tuft_mesh()
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	multimesh = mm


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
