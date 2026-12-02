class_name ToolRig
extends Node3D
## 손에 든 도구를 움직이는 장치. 도구가 지나갈 길(키프레임)을 캐릭터 공간에 정해 두면
## 두 손이 IK로 자루를 따라 잡고, 몸통은 무릎·허리를 굽히며 따라온다(BodyPoseModifier + 다리 IK).
##
## 도구 공간(ToolPivot): 원점 = 오른손이 쥐는 곳, +Y = 자루에서 날 쪽, +Z = 날·끝이 내려치는 방향.
## pitch 0이면 자루가 위, 90이면 앞으로 수평, 180이면 아래. roll 은 자루 끝을 캐릭터 오른쪽으로 눕히는 각도.
## 내려치는 순간(impact)의 손 위치와 각도는 날이 앞 칸 가운데 땅에 닿도록 play() 할 때 계산한다.
## 캐릭터 공간: Visual 기준 +Z 앞, +Y 위, +X 캐릭터 왼쪽. 오른손은 -X 쪽.

## 대기 동작에서 오른손(손목) 자리. 시작·끝 자세를 여기에 맞춰 대기 동작과 이음매 없이 섞는다.
const CARRY := Vector3(-0.225, 0.785, 0.165)
## 어깨에서 손목까지 길이(m)는 0.45. 어깨 자리를 어림해서 계산하므로 조금 짧게 잡는다.
const ARM_REACH := 0.39
## 대기 자세에서 엉덩이 높이, 엉덩이에서 어깨까지 길이(m)
const HIP_Y := 0.85
const SPINE_LEN := 0.34
## 섞여 들어오고 나가는 시간(초)
const BLEND_IN := 0.07
const BLEND_OUT := 0.1

## 도구마다: 모델, 자루를 축으로 돌려 날을 +Z로 맞추는 각도, 왼손 자리(자루를 따라, 모델 단위),
## 날이 땅에 닿는 점(돌린 뒤 모델 단위), 내려칠 때 몸 굽힘.
## scale: 손에 든 크기. 짧은 도구(도끼·곡괭이)는 조금 키워야 짧은 팔로도 땅에 닿는다.
const TOOLS := {
	ItemData.Tool.HOE: {
		"model": preload("res://assets/models/tools/tool_hoe.glb"), "mount": -90.0, "scale": 0.75,
		"left": -0.17, "contact": Vector3(0, 1.0, 0.24), "crouch": 0.08, "lean": 20.0,
	},
	ItemData.Tool.AXE: {
		"model": preload("res://assets/models/tools/tool_axe.glb"), "mount": 0.0, "scale": 1.08,
		"left": -0.1, "contact": Vector3(0, 0.66, 0.27), "crouch": 0.1, "lean": 24.0,
	},
	ItemData.Tool.PICKAXE: {
		"model": preload("res://assets/models/tools/tool_pickaxe.glb"), "mount": 90.0, "scale": 1.0,
		"left": -0.11, "contact": Vector3(0, 0.71, 0.3), "crouch": 0.1, "lean": 24.0,
	},
	ItemData.Tool.WATERING_CAN: {
		"model": preload("res://assets/models/tools/tool_watering_can.glb"), "mount": 0.0, "scale": 1.0,
		"left": 0.0, "contact": Vector3.ZERO, "crouch": 0.03, "lean": 6.0,
	},
}

## 동작별 키: t(초), p(오른손 자리), pitch(도), crouch, lean, twist, left(왼손을 자루에 얹는 정도),
## ease(이 키까지 가는 모양: in = 점점 빠르게, out = 점점 느리게, inout). "impact": true 인 키는 play() 가 채운다.
const SWING := [
	# 몸 앞으로 들어 올린 뒤 오른쪽 어깨 위로 감아(자루가 얼굴 앞을 지나지 않게 머리 오른쪽·뒤로),
	# 몸을 오른쪽으로 비틀었다가 풀면서 앞 칸으로 내려친다. 짧은 팔·큰 머리 비율이라 손은 머리 위가 아니라
	# 오른쪽 귀 옆까지만 올라가고, 도구 머리가 어깨 뒤 위로 넘어가 크게 감은 것처럼 보이게 한다.
	{"t": 0.0, "p": CARRY, "pitch": 155.0, "roll": 0.0, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0},
	{"t": 0.09, "p": Vector3(-0.13, 0.98, 0.3), "pitch": 72.0, "roll": 4.0, "crouch": 0.02, "lean": 4.0, "twist": -4.0, "left": 1.0, "ease": "inout"},
	{"t": 0.17, "p": Vector3(-0.25, 1.2, 0.1), "pitch": 8.0, "roll": 20.0, "crouch": 0.03, "lean": 0.0, "twist": -12.0, "left": 1.0, "ease": "inout"},
	{"t": 0.25, "p": Vector3(-0.24, 1.42, -0.06), "pitch": -24.0, "roll": 9.0, "crouch": 0.04, "lean": -3.0, "twist": -18.0, "left": 1.0, "ease": "out"},
	{"t": 0.31, "p": Vector3(-0.24, 1.44, -0.08), "pitch": -31.0, "roll": 10.0, "crouch": 0.05, "lean": -4.0, "twist": -20.0, "left": 1.0, "ease": "inout"},
	{"t": 0.4, "impact": true, "roll": 0.0, "twist": 3.0, "left": 1.0, "ease": "in"},
	{"t": 0.47, "recoil": true, "roll": 0.0, "twist": 2.0, "left": 1.0, "ease": "out"},
	{"t": 0.6, "p": Vector3(-0.12, 0.98, 0.32), "pitch": 78.0, "roll": 0.0, "crouch": 0.02, "lean": 4.0, "twist": 0.0, "left": 1.0, "ease": "inout"},
	{"t": 0.74, "p": CARRY, "pitch": 155.0, "roll": 0.0, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
]
const WATER := [
	# 옆에 든 물뿌리개를 앞으로 내밀고, 주둥이를 숙여 붓다가(살짝 흔들림) 거둔다.
	{"t": 0.0, "p": CARRY, "pitch": 0.0, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0},
	{"t": 0.2, "p": Vector3(-0.16, 0.98, 0.4), "pitch": -6.0, "crouch": 0.02, "lean": 8.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
	{"t": 0.36, "p": Vector3(-0.14, 1.0, 0.45), "pitch": 46.0, "crouch": 0.03, "lean": 11.0, "twist": 0.0, "left": 0.0, "ease": "out"},
	{"t": 0.56, "p": Vector3(-0.14, 0.99, 0.46), "pitch": 54.0, "crouch": 0.03, "lean": 11.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
	{"t": 0.74, "p": Vector3(-0.14, 1.0, 0.45), "pitch": 49.0, "crouch": 0.03, "lean": 11.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
	{"t": 0.92, "p": Vector3(-0.16, 0.98, 0.4), "pitch": -4.0, "crouch": 0.02, "lean": 7.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
	{"t": 1.1, "p": CARRY, "pitch": 0.0, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
]
## 손으로 뽑기(수확·잡초): 쪼그려 앉아 손을 뻗어 쥐고, 홱 뽑아 올린다. 짧은 팔이라 손은 작물 잎 높이까지 내려간다.
const PULL := [
	{"t": 0.0, "p": CARRY, "pitch": 0.0, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0},
	{"t": 0.16, "p": Vector3(-0.07, 0.5, 0.41), "pitch": 0.0, "crouch": 0.3, "lean": 44.0, "twist": -6.0, "left": 0.0, "ease": "out"},
	{"t": 0.25, "p": Vector3(-0.07, 0.49, 0.42), "pitch": 0.0, "crouch": 0.31, "lean": 45.0, "twist": -6.0, "left": 0.0, "ease": "inout"},
	{"t": 0.37, "p": Vector3(-0.14, 0.98, 0.24), "pitch": 0.0, "crouch": 0.05, "lean": 4.0, "twist": 0.0, "left": 0.0, "ease": "out"},
	{"t": 0.6, "p": CARRY, "pitch": 0.0, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
]
## 씨 뿌리기: 손을 가슴께로 올렸다가 앞 땅으로 던지듯 내린다.
const SOW := [
	{"t": 0.0, "p": CARRY, "pitch": 0.0, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0},
	{"t": 0.12, "p": Vector3(-0.13, 1.0, 0.22), "pitch": 0.0, "crouch": 0.03, "lean": 5.0, "twist": 6.0, "left": 0.0, "ease": "out"},
	{"t": 0.26, "p": Vector3(-0.07, 0.72, 0.38), "pitch": 0.0, "crouch": 0.12, "lean": 20.0, "twist": -4.0, "left": 0.0, "ease": "in"},
	{"t": 0.46, "p": CARRY, "pitch": 0.0, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
]
## 동작 이름 → [키, 효과가 일어나는 순간(초)]
const ACTIONS := {&"swing": [SWING, 0.4], &"water": [WATER, 0.38], &"pull": [PULL, 0.26], &"sow": [SOW, 0.26]}
## 도구 없이 손으로 하는 동작
const HAND_ACTIONS := [&"pull", &"sow"]

var _skeleton: Skeleton3D
var _pivot: Node3D
var _models := {}
var _right_target: Node3D
var _left_target: Node3D
var _right_pole: Node3D
var _left_pole: Node3D
var _body: BodyPoseModifier
var _legs: TwoBoneIK3D
var _right_arm: TwoBoneIK3D
var _left_arm: TwoBoneIK3D

var _keys: Array = []
var _tool := -1
var _time := 0.0
var _length := 0.0
var _playing := false
var _weight := 0.0
## 검수용으로 한 자세에 멈춰 있다(pose_at).
var _frozen := false


## 스켈레톤에 모디파이어를 붙인다. 순서가 중요하다: 몸통 → 다리 IK → 팔 IK.
func setup(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	_pivot = Node3D.new()
	_pivot.name = "ToolPivot"
	add_child(_pivot)
	for tool: int in TOOLS:
		var spec: Dictionary = TOOLS[tool]
		var m := (spec["model"] as PackedScene).instantiate() as Node3D
		m.rotation_degrees.y = spec["mount"]
		m.scale = Vector3.ONE * float(spec["scale"])
		m.visible = false
		_pivot.add_child(m)
		_models[tool] = m
	_right_target = _marker("RightGrip", _pivot)
	_left_target = _marker("LeftGrip", _pivot)
	_right_pole = _marker("RightElbowPole", self)
	_left_pole = _marker("LeftElbowPole", self)

	var to_skel := skeleton.global_transform.affine_inverse() * global_transform
	_body = BodyPoseModifier.new()
	_body.name = "ToolBodyPose"
	_body.visual_to_skeleton = to_skel
	skeleton.add_child(_body)

	_legs = TwoBoneIK3D.new()
	_legs.name = "ToolLegIK"
	skeleton.add_child(_legs)
	_legs.setting_count = 2
	for i in 2:
		var side := "Right" if i == 0 else "Left"
		var sx := -1.0 if i == 0 else 1.0
		var foot := _marker(side + "FootTarget", self)
		foot.position = Vector3(sx * 0.13, 0.155, 0.045)
		var knee := _marker(side + "KneePole", self)
		knee.position = Vector3(sx * 0.16, 0.45, 0.8)
		_chain(_legs, i, side + "UpLeg", side + "Leg", side + "Foot", foot, knee)

	_right_arm = TwoBoneIK3D.new()
	_right_arm.name = "ToolRightArmIK"
	skeleton.add_child(_right_arm)
	_right_arm.setting_count = 1
	_chain(_right_arm, 0, "RightArm", "RightForeArm", "RightHand", _right_target, _right_pole)
	_left_arm = TwoBoneIK3D.new()
	_left_arm.name = "ToolLeftArmIK"
	skeleton.add_child(_left_arm)
	_left_arm.setting_count = 1
	_chain(_left_arm, 0, "LeftArm", "LeftForeArm", "LeftHand", _left_target, _left_pole)
	_apply_weight(0.0)


func has_action(anim: StringName, tool: int) -> bool:
	if anim in HAND_ACTIONS:
		return true
	if not ACTIONS.has(anim) or not TOOLS.has(tool):
		return false
	# 물뿌리개만 물 주기, 나머지만 휘두르기
	return (anim == &"water") == (tool == ItemData.Tool.WATERING_CAN)


## [효과 순간, 전체 길이](초)
func timing(anim: StringName) -> Vector2:
	var keys: Array = ACTIONS[anim][0]
	return Vector2(ACTIONS[anim][1], keys[keys.size() - 1]["t"])


## 동작을 시작한다. reach = 몸에서 내려칠 자리까지 거리(m).
func play(anim: StringName, tool: int, reach: float = 0.9) -> void:
	_keys = build_keys(anim, tool, reach)
	_frozen = false
	_tool = tool
	_time = 0.0
	_length = _keys[_keys.size() - 1]["t"]
	_playing = true
	for t: int in _models:
		_models[t].visible = t == tool
	if TOOLS.has(tool):
		_left_target.position = Vector3(0, TOOLS[tool]["left"] * TOOLS[tool]["scale"], 0)
	_sample(0.0)


## 지금 들고 있는 도구 모델(검사용). 없으면 null.
func held_model() -> Node3D:
	return _models.get(_tool)


## 날이 땅에 닿는 점의 지금 위치(캐릭터 공간, 검사용).
func contact_point() -> Vector3:
	if not TOOLS.has(_tool):
		return Vector3.ZERO
	var spec: Dictionary = TOOLS[_tool]
	return _pivot.transform * (spec["contact"] * float(spec["scale"]))


## 얻은 물건 그림을 손에서 튀어 오르게 한다(수확).
func pop_item(texture: Texture2D) -> void:
	if texture == null or not is_inside_tree():
		return
	var sprite := Sprite3D.new()
	sprite.texture = texture
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.pixel_size = 0.4 / maxf(texture.get_width(), 1.0)
	sprite.no_depth_test = true
	sprite.render_priority = 10
	sprite.top_level = true
	add_child(sprite)
	sprite.global_position = _right_target.global_position + Vector3(0, 0.2, 0)
	sprite.scale = Vector3.ONE * 0.4
	var tw := sprite.create_tween()
	tw.set_parallel(true)
	tw.tween_property(sprite, "global_position:y", sprite.global_position.y + 0.7, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "modulate:a", 0.0, 0.2).set_delay(0.45)
	tw.chain().tween_callback(sprite.queue_free)


func grip_targets() -> Array[Node3D]:
	return [_right_target, _left_target]


func left_weight() -> float:
	return float(_left_arm.get_meta(&"left", 0.0))


func is_playing() -> bool:
	return _playing


## 검수용: 그 시각의 자세로 멈춘다(섞기 없이 완전히).
func pose_at(anim: StringName, tool: int, t: float, reach: float = 0.9) -> void:
	play(anim, tool, reach)
	_playing = false
	_frozen = true
	_time = t
	_sample(t)
	_apply_weight(1.0)


func stop() -> void:
	_playing = false
	_frozen = false
	_apply_weight(0.0)
	for t: int in _models:
		_models[t].visible = false


func _process(delta: float) -> void:
	if _frozen or (not _playing and _weight <= 0.0):
		return
	if not _playing:
		stop()
		return
	_time += delta
	if _time >= _length:
		_time = _length
		_playing = false
	_sample(_time)
	# 처음과 끝은 대기 동작과 섞는다. 끝 자세는 대기 자세의 오른손 자리라 이음매가 보이지 않는다.
	_apply_weight(minf(clampf(_time / BLEND_IN, 0.0, 1.0), clampf((_length - _time) / BLEND_OUT, 0.0, 1.0)))


## 키를 만든다: impact 키는 날이 reach 거리 땅에 닿도록, recoil 키는 그보다 살짝 튀어 오르게 채운다.
func build_keys(anim: StringName, tool: int, reach: float) -> Array:
	var keys: Array = []
	var spec: Dictionary = TOOLS.get(tool, {})
	var impact := {}
	for k: Dictionary in ACTIONS[anim][0]:
		var key := k.duplicate()
		if key.get("impact", false):
			impact = solve_impact(spec, clampf(reach, 0.55, 1.1))
			key.merge(impact)
		elif key.get("recoil", false) and not impact.is_empty():
			key["p"] = impact["p"] + Vector3(0, 0.05, -0.03)
			key["pitch"] = impact["pitch"] - 9.0
			key["crouch"] = spec["crouch"] * 0.85
			key["lean"] = spec["lean"] * 0.85
		keys.append(key)
	return keys


## 날 끝(contact)이 땅(높이 0.02)에 닿는 손 위치와 자루 각도를 찾는다.
## 팔이 짧아 손은 어깨에서 ARM_REACH 안에만 둘 수 있으므로, 닿을 수 있는 손 자리들 가운데
## 날이 reach(앞 칸 가운데)에 가장 가깝게 떨어지는 곳을 고른다. 팔을 쭉 뻗은 자리를 조금 더 좋아한다.
static func solve_impact(spec: Dictionary, reach: float) -> Dictionary:
	var c: Vector3 = spec["contact"] * float(spec["scale"])
	var crouch: float = spec["crouch"]
	var lean := deg_to_rad(spec["lean"])
	var shoulder := Vector3(-0.1, HIP_Y - crouch + SPINE_LEN * cos(lean), 0.05 + SPINE_LEN * sin(lean))
	var best := {}
	var best_score := INF
	for i in 27:
		var down := deg_to_rad(20.0 + i * 2.5)
		for j in 8:
			var ext := 0.62 + j * 0.05
			var hand := shoulder + Vector3(0, -sin(down), cos(down)) * ARM_REACH * ext
			hand.x = -0.06
			if hand.y - c.length() > 0.02:
				continue  # 이 높이에서는 날이 땅에 닿지 않는다
			var pitch := _solve_pitch(c, hand.y)
			var tip := hand + Basis(Vector3.RIGHT, deg_to_rad(pitch)) * c
			if absf(tip.y - 0.02) > 0.03:
				continue
			var score := absf(tip.z - reach) + (1.0 - ext) * 0.3
			if score < best_score:
				best_score = score
				best = {"p": hand, "pitch": pitch, "crouch": crouch, "lean": spec["lean"], "tip": tip}
	return best


static func _solve_pitch(c: Vector3, hand_y: float) -> float:
	# 90~170도 사이에서 날 끝 높이가 0.02가 되는 각도를 이분법으로 찾는다.
	var lo := 80.0
	var hi := 175.0
	for i in 30:
		var mid := (lo + hi) * 0.5
		var y := hand_y + (Basis(Vector3.RIGHT, deg_to_rad(mid)) * c).y
		if y > 0.02:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


func _sample(t: float) -> void:
	var a: Dictionary = _keys[0]
	var b: Dictionary = _keys[0]
	for i in range(1, _keys.size()):
		b = _keys[i]
		if t <= b["t"]:
			a = _keys[i - 1]
			break
		a = b
	var span: float = b["t"] - a["t"]
	var u := 1.0 if span <= 0.0 else clampf((t - a["t"]) / span, 0.0, 1.0)
	u = _ease(u, b.get("ease", "inout"))
	var p: Vector3 = (a["p"] as Vector3).lerp(b["p"], u)
	var pitch := lerpf(a["pitch"], b["pitch"], u)
	var roll := lerpf(a.get("roll", 0.0), b.get("roll", 0.0), u)
	_pivot.position = p
	_pivot.basis = Basis(Vector3.BACK, deg_to_rad(roll)) * Basis(Vector3.RIGHT, deg_to_rad(pitch))
	_body.crouch = lerpf(a["crouch"], b["crouch"], u)
	_body.lean = lerpf(a["lean"], b["lean"], u)
	_body.twist = lerpf(a["twist"], b["twist"], u)
	_left_arm.set_meta(&"left", lerpf(a["left"], b["left"], u))
	_place_poles(p)


## 팔꿈치는 손과 어깨 사이에서 바깥·아래·조금 뒤를 향한다.
func _place_poles(hand: Vector3) -> void:
	var left_hand := _left_target.global_position
	var to_local := global_transform.affine_inverse()
	var lh := to_local * left_hand
	_right_pole.position = (hand + Vector3(-0.14, 1.15, 0.02)) * 0.5 + Vector3(-0.45, -0.25, -0.15)
	_left_pole.position = (lh + Vector3(0.14, 1.15, 0.02)) * 0.5 + Vector3(0.45, -0.25, -0.15)


func _apply_weight(w: float) -> void:
	_weight = w
	var on := w > 0.0
	for m: SkeletonModifier3D in [_body, _legs, _right_arm, _left_arm]:
		m.active = on
		m.influence = w
	_left_arm.influence = w * float(_left_arm.get_meta(&"left", 0.0))


static func _ease(u: float, kind: String) -> float:
	match kind:
		"in":
			return u * u * u
		"out":
			return 1.0 - pow(1.0 - u, 3.0)
		"linear":
			return u
	return u * u * (3.0 - 2.0 * u)


func _marker(n: String, parent: Node) -> Node3D:
	var m := Node3D.new()
	m.name = n
	parent.add_child(m)
	return m


func _chain(ik: TwoBoneIK3D, i: int, root: String, middle: String, end: String, target: Node3D, pole: Node3D) -> void:
	ik.set_root_bone_name(i, root)
	ik.set_middle_bone_name(i, middle)
	ik.set_end_bone_name(i, end)
	ik.set_target_node(i, ik.get_path_to(target))
	ik.set_pole_node(i, ik.get_path_to(pole))
