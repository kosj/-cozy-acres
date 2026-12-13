class_name HandGrip
## 쥔 손. 플레이어 모델에는 손가락 뼈가 없어 도구를 들어도 손이 쫙 펴져 있었다(2026-12 피드백).
## 모델 메시에 블렌드 셰이프 둘(grip_r 오른손, grip_l 왼손)을 더해 손가락을 말아 쥔 손을 만든다.
## 블렌드 셰이프는 스키닝보다 먼저 입혀지므로 손 뼈가 어디로 가든 쥔 손이 따라간다.
##
## 손 뼈 공간(+y = 손목 → 손끝, 손바닥은 -z 쪽, 엄지는 오른손 -x / 왼손 +x)에서:
##   - 손가락: 마디(KNUCKLE)보다 손끝 쪽 정점을 반지름 RADIUS 원을 따라 손바닥 쪽으로 감는다(굽힘 변형).
##     감는 각도는 마디에서 잰 길이에 비례하고 CURL_MAX 까지. 노멀·탄젠트도 같은 각도로 돌린다.
##   - 엄지: 손가락 축과 나란한 축으로 THUMB_TURN 만큼 돌려 손바닥 앞(말린 손가락 위)으로 가져온다.
## 만든 메시는 원래 메시마다 한 번만 만들어 둔다(정점 1만 개, 처음 한 번 수십 ms).

const KNUCKLE := 0.112
const RADIUS := 0.021
const MID_Z := -0.006
const CURL_MAX := 3.7
const THUMB_X := Vector2(0.056, 0.078)
const THUMB_Y := Vector2(0.045, 0.08)
const THUMB_AXIS := Vector2(0.045, -0.012)  # 엄지를 돌리는 축 자리 (|x|, z)
const THUMB_TURN := 0.95
const SHAPES := {&"grip_r": "RightHand", &"grip_l": "LeftHand"}

static var _cache := {}
## 검사·비교 화면용: 참이면 손을 쥐지 않는다(tests/screenshot.gd --open_hand)
static var disabled := false


## 메시인스턴스의 메시를 쥔 손 블렌드 셰이프가 있는 메시로 바꾼다. 바꿨으면 true.
static func apply(mi: MeshInstance3D) -> bool:
	var src := mi.mesh as ArrayMesh
	if disabled or src == null or mi.skin == null:
		return false
	if src.get_blend_shape_count() > 0:
		return src.get_blend_shape_name(0) == &"grip_r"
	var key: String = src.resource_path if not src.resource_path.is_empty() else str(src.get_instance_id())
	var mesh: ArrayMesh = _cache.get(key)
	if mesh == null:
		mesh = _build(src, mi.skin)
		if mesh == null:
			return false
		_cache[key] = mesh
	mi.mesh = mesh
	return true


static func _build(src: ArrayMesh, skin: Skin) -> ArrayMesh:
	var binds := {}
	for b in skin.get_bind_count():
		binds[skin.get_bind_name(b)] = b
	for bone: String in SHAPES.values():
		if not binds.has(bone):
			return null
	var out := ArrayMesh.new()
	out.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for shape: StringName in SHAPES:
		out.add_blend_shape(shape)
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var shapes: Array = []
		for shape: StringName in SHAPES:
			var bone: String = SHAPES[shape]
			var bi: int = binds[bone]
			shapes.append(_curled(arrays, bi, skin.get_bind_pose(bi), -1.0 if bone.begins_with("Right") else 1.0))
		var flags := src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), arrays, shapes, {}, flags)
		out.surface_set_material(s, src.surface_get_material(s))
		out.surface_set_name(s, src.surface_get_name(s))
	return out


## 한 손을 쥔 모양(정점·노멀·탄젠트만 든 배열). thumb_side = 엄지가 있는 x 쪽(오른손 -1, 왼손 +1).
static func _curled(arrays: Array, bind_index: int, bind: Transform3D, thumb_side: float) -> Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / maxi(1, verts.size())
	var v2 := verts.duplicate()
	var n2 := normals.duplicate()
	var t2 := tangents.duplicate()
	var inv := bind.affine_inverse()
	for i in verts.size():
		var w := 0.0
		for k in per:
			if bones[i * per + k] == bind_index:
				w += weights[i * per + k]
		if w <= 0.01:
			continue
		var p := bind * verts[i]
		if p.y <= THUMB_Y.x and p.y <= KNUCKLE:
			continue
		var turn := _turn_at(p, thumb_side)
		var q: Vector3 = turn[0]
		var basis: Basis = turn[1]
		v2[i] = inv * q
		n2[i] = (inv.basis * (basis * (bind.basis * normals[i]))).normalized()
		if not tangents.is_empty():
			var t := Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2])
			t = (inv.basis * (basis * (bind.basis * t))).normalized()
			t2[i * 4] = t.x
			t2[i * 4 + 1] = t.y
			t2[i * 4 + 2] = t.z
	var shape: Array = []
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX] = v2
	shape[Mesh.ARRAY_NORMAL] = n2
	if not tangents.is_empty():
		shape[Mesh.ARRAY_TANGENT] = t2
	return shape


## 손 뼈 공간의 점 하나를 쥔 손 자리로: [새 자리, 노멀을 돌릴 Basis]
static func _turn_at(p: Vector3, thumb_side: float) -> Array:
	var ax := p.x * thumb_side  # 엄지 쪽으로 얼마나 나왔나
	var thumb := smoothstep(THUMB_X.x, THUMB_X.y, ax) * smoothstep(THUMB_Y.x, THUMB_Y.y, p.y)
	var q := p
	var basis := Basis.IDENTITY
	# 손가락 감기(엄지 자리는 덜)
	var s := p.y - KNUCKLE
	if s > 0.0 and thumb < 1.0:
		var arc := minf(s / RADIUS, CURL_MAX)
		var extra := s - arc * RADIUS
		var theta := arc * (1.0 - thumb)
		extra *= 1.0 - thumb
		var r := RADIUS + (p.z - MID_Z)
		var c := cos(theta)
		var sn := sin(theta)
		q = Vector3(p.x, KNUCKLE + r * sn + extra * c, (MID_Z - RADIUS) + r * c - extra * sn)
		basis = Basis(Vector3.RIGHT, -theta)
	# 엄지: 손가락 축과 나란한 축으로 손바닥 앞으로 돌린다
	if thumb > 0.0:
		var pivot := Vector3(THUMB_AXIS.x * thumb_side, 0.0, THUMB_AXIS.y)
		var rot := Basis(Vector3.UP, THUMB_TURN * thumb * thumb_side)
		var rel := q - pivot
		rel.y = 0.0
		var moved := rot * rel
		q = Vector3(pivot.x + moved.x, q.y, pivot.z + moved.z)
		basis = rot * basis
	return [q, basis]
