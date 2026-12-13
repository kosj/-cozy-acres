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

## 들고 다니는 자세(캐릭터 공간, 오른손 자리와 자루 각도). 휘두르는 도구는 오른손에 세워 들고(날은 몸 바깥쪽),
## 물뿌리개는 옆에 든다. 게임 카메라(앞 위)에서 보면 어깨에 멘 도구는 등에 꽂힌 막대처럼 보여서, 손에 세워 든다.
## 걷거나 뛸 때는 가슴 뼈(Spine2)를 따라 흔들리고, 세워 든 도구는 오른손이 흔들리는 만큼 줄여서 따라 흔든다.
## 오른팔은 IK로 자루를 쥔 채 남는다.
## 도구 동작은 이 자세에서 시작해 이 자세로 돌아온다(키의 "carry": true).
## spin: 자루를 축으로 도구를 돌리는 각도.
## follow: 걷기·뛰기 동작에서 오른손이 흔들리는 만큼 도구를 따라 흔드는 정도(0 = 가슴만 따라감).
const UPRIGHT := {"p": Vector3(-0.25, 0.8, 0.2), "pitch": 12.0, "roll": 10.0, "spin": -90.0, "follow": 0.6}
## 세워 드는 긴 도구(괭이·도끼·곡괭이)를 들고 다닐 때 손: 손끝을 앞(조금 안쪽·아래)으로 꺾어 손바닥이
## 세운 자루를 감싸게 한다(횃불 쥐듯). 손목은 자루에서 그 반대로 손바닥 길이만큼. 휘두르기 첫 구간에서 풀린다.
const UPRIGHT_HAND := Vector3(0.3, -0.3, 1.0)
const UPRIGHT_PALM := 0.075
## 도끼: 팔을 내린 채 도끼머리 바로 아래 자루를 쥐고, 자루를 거의 수평으로(머리는 앞, 날은 아래) 옆에 든다.
## 장작 패러 갈 때 흔히 드는 모양. p 는 쥔 자리, 자루(+Y)는 pitch 로 앞을 향하고 조금 처진다.
const AXE_SIDE := {"p": Vector3(-0.31, 0.78, 0.03), "pitch": 100.0, "roll": -6.0, "spin": 0.0}
## 빈손 동작이 시작하고 끝나는 손 자리(대기 자세 가까이).
const SIDE := {"p": Vector3(-0.34, 0.8, 0.06), "pitch": 0.0, "roll": -10.0, "spin": 0.0}
## 낚싯대: 오른손을 허리 앞에 두고 대를 앞으로 비스듬히(끝은 조금 바깥) 든다. 손바닥이 손잡이를 감싼다.
## 낚는 동안(ROD_FISH)은 팔을 앞으로 내밀어 대 끝이 물 위로 나가게 든다.
const ROD_HOLD := {"p": Vector3(-0.23, 0.84, 0.2), "pitch": 42.0, "roll": 12.0, "spin": 0.0, "follow": 0.5}
const ROD_FISH := {"p": Vector3(-0.17, 0.96, 0.33), "pitch": 64.0, "roll": 5.0, "spin": 0.0, "follow": 0.0}
## 입질·감기 때 대 끝이 휘청이는 각도(도, rod_bend 1 기준)
const ROD_BEND := 16.0
## 물뿌리개는 팔을 거의 편 채 몸 바깥쪽에 들어, 걷고 뛸 때 다리가 통을 지나가지 않게 한다.
## p 는 위 손잡이 자리다. 손목은 손바닥 길이(palm)만큼 어깨 쪽에 두어 손가락이 손잡이를 덮게 한다.
const CAN_SIDE := {"p": Vector3(-0.34, 0.72, 0.06), "pitch": 0.0, "roll": -10.0, "spin": 0.0}
## 가슴이 기울고 돌 때 도구가 따라 도는 정도(1 = 그대로). 뛸 때 자루 끝이 크게 휘둘리지 않게 줄인다.
const CHEST_FOLLOW := 0.55
## 손에 든 도구가 손 흔들림(m)에 따라 처지는 각도(도/m)와, 따라 흔드는 거리의 한계(m)
const SWING_TILT := 60.0
const SWING_MAX := 0.1
## 도구를 바꿔 들 때 팔이 옮겨 가는 시간, 도구가 손에서 나타나고 사라지는 시간(초)
const CARRY_BLEND := 0.2
const POP := 0.12

## 도구마다: 모델, 자루를 축으로 돌려 날을 +Z로 맞추는 각도, 왼손 자리(자루를 따라, 모델 단위),
## 날이 땅에 닿는 점(돌린 뒤 모델 단위), 내려칠 때 몸 굽힘.
## scale: 손에 든 크기. 짧은 도구(도끼·곡괭이)는 조금 키워야 짧은 팔로도 땅에 닿는다.
const TOOLS := {
	ItemData.Tool.HOE: {
		"model": preload("res://assets/models/tools/tool_hoe.glb"), "mount": -90.0, "scale": 0.75, "carry": UPRIGHT,
		"left": -0.17, "contact": Vector3(0, 1.0, 0.24), "crouch": 0.08, "lean": 20.0,
	},
	ItemData.Tool.AXE: {
		"model": preload("res://assets/models/tools/tool_axe.glb"), "mount": 0.0, "scale": 0.95, "carry": AXE_SIDE,
		"left": -0.1, "contact": Vector3(0, 0.66, 0.27), "crouch": 0.1, "lean": 24.0,
		# 들고 다닐 때는 도끼머리 바로 아래(모델 단위 0.44 위)를 쥐고, 손은 아래로 내려 손바닥이 자루를 감싼다.
		"carry_slide": 0.44, "carry_hand": Vector3(0.05, -1.0, 0.08), "carry_palm": 0.08,
	},
	ItemData.Tool.PICKAXE: {
		"model": preload("res://assets/models/tools/tool_pickaxe.glb"), "mount": 90.0, "scale": 1.0, "carry": UPRIGHT,
		"left": -0.11, "contact": Vector3(0, 0.71, 0.3), "crouch": 0.1, "lean": 24.0,
	},
	# 낚싯대는 모델 파일 없이 코드로 만든다(build_rod). 손잡이가 원점, +Y 가 대 끝.
	ItemData.Tool.ROD: {
		"model": null, "mount": 0.0, "scale": 1.0, "carry": ROD_HOLD,
		"left": -0.12, "contact": Vector3(0, 1.6, 0), "crouch": 0.02, "lean": 6.0,
		"carry_hand": Vector3(0.3, -0.25, 1.0), "carry_palm": 0.07,
	},
	ItemData.Tool.WATERING_CAN: {
		"model": preload("res://assets/models/tools/tool_watering_can.glb"), "mount": 0.0, "scale": 1.0, "carry": CAN_SIDE,
		"left": 0.0, "contact": Vector3.ZERO, "crouch": 0.03, "lean": 6.0,
		# 손바닥으로 위 손잡이를 쥔다: 손을 아래(조금 앞·바깥)로 꺾고, 손목은 손잡이에서 그 반대로 palm 만큼 위에.
		"palm": 0.085, "hand_dir": Vector3(-0.12, -1.0, 0.22),
	},
}

## 동작별 키: t(초), p(오른손 자리), pitch(도), crouch, lean, twist, left(왼손을 자루에 얹는 정도),
## ease(이 키까지 가는 모양: in = 점점 빠르게, out = 점점 느리게, inout). "impact": true 인 키는 play() 가 채운다.
const SWING := [
	# 세워 든 자세에서 왼손으로 자루를 잡으며 들어 올려 오른쪽 어깨 뒤로 감고(자루가 얼굴 앞을 지나지 않게
	# 머리 오른쪽·뒤로), 몸을 오른쪽으로 비틀었다가 풀면서 앞 칸으로 내려친다. 짧은 팔·큰 머리 비율이라 손은
	# 머리 위가 아니라 오른쪽 귀 옆까지만 올라가고, 도구 머리가 어깨 뒤 위로 넘어가 크게 감은 것처럼 보이게 한다.
	# 내려친 뒤에는 앞으로 든 도구를 오른쪽 바깥으로 세워 다시 손에 든다.
	{"t": 0.0, "carry": true, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0},
	{"t": 0.13, "p": Vector3(-0.24, 1.2, 0.14), "pitch": -30.0, "roll": 18.0, "spin": -40.0, "crouch": 0.02, "lean": 1.0, "twist": -8.0, "left": 1.0, "ease": "inout"},
	{"t": 0.25, "p": Vector3(-0.24, 1.42, -0.06), "pitch": -24.0, "roll": 9.0, "crouch": 0.04, "lean": -3.0, "twist": -18.0, "left": 1.0, "ease": "out"},
	{"t": 0.31, "p": Vector3(-0.24, 1.44, -0.08), "pitch": -31.0, "roll": 10.0, "crouch": 0.05, "lean": -4.0, "twist": -20.0, "left": 1.0, "ease": "inout"},
	{"t": 0.4, "impact": true, "roll": 0.0, "twist": 3.0, "left": 1.0, "ease": "in"},
	{"t": 0.47, "recoil": true, "roll": 0.0, "twist": 2.0, "left": 1.0, "ease": "out"},
	{"t": 0.58, "p": Vector3(-0.12, 0.98, 0.32), "pitch": 78.0, "roll": 0.0, "crouch": 0.02, "lean": 4.0, "twist": 0.0, "left": 1.0, "ease": "inout"},
	{"t": 0.66, "p": Vector3(-0.2, 1.06, 0.3), "pitch": 22.0, "roll": 22.0, "spin": -50.0, "crouch": 0.01, "lean": 2.0, "twist": 0.0, "left": 0.3, "ease": "inout"},
	{"t": 0.74, "carry": true, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
]
const WATER := [
	# 옆에 든 물뿌리개를 몸 앞으로 들어(팔꿈치를 굽혀 손이 위 손잡이를 덮고), 주둥이를 숙여 붓다가(살짝 흔들림) 거둔다.
	# p 는 손잡이 자리. 통이 숙을 때 몸 쪽으로 오므로 손잡이를 배에서 충분히 앞에 둔다.
	{"t": 0.0, "carry": true, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0},
	{"t": 0.2, "p": Vector3(-0.16, 0.86, 0.4), "pitch": -6.0, "crouch": 0.02, "lean": 8.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
	{"t": 0.36, "p": Vector3(-0.15, 0.86, 0.44), "pitch": 46.0, "crouch": 0.03, "lean": 11.0, "twist": 0.0, "left": 0.0, "ease": "out"},
	{"t": 0.56, "p": Vector3(-0.15, 0.85, 0.45), "pitch": 54.0, "crouch": 0.03, "lean": 11.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
	{"t": 0.74, "p": Vector3(-0.15, 0.86, 0.44), "pitch": 49.0, "crouch": 0.03, "lean": 11.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
	{"t": 0.92, "p": Vector3(-0.16, 0.86, 0.4), "pitch": -4.0, "crouch": 0.02, "lean": 7.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
	{"t": 1.1, "carry": true, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
]
## 손으로 뽑기(수확·잡초): 쪼그려 앉아 손을 뻗어 쥐고, 홱 뽑아 올린다. 짧은 팔이라 손은 작물 잎 높이까지 내려간다.
const PULL := [
	{"t": 0.0, "carry": true, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0},
	{"t": 0.16, "p": Vector3(-0.07, 0.5, 0.41), "pitch": 0.0, "crouch": 0.3, "lean": 44.0, "twist": -6.0, "left": 0.0, "ease": "out"},
	{"t": 0.25, "p": Vector3(-0.07, 0.49, 0.42), "pitch": 0.0, "crouch": 0.31, "lean": 45.0, "twist": -6.0, "left": 0.0, "ease": "inout"},
	{"t": 0.37, "p": Vector3(-0.14, 0.98, 0.24), "pitch": 0.0, "crouch": 0.05, "lean": 4.0, "twist": 0.0, "left": 0.0, "ease": "out"},
	{"t": 0.6, "carry": true, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
]
## 씨 뿌리기: 손을 가슴께로 올렸다가 앞 땅으로 던지듯 내린다.
const SOW := [
	{"t": 0.0, "carry": true, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0},
	{"t": 0.12, "p": Vector3(-0.13, 1.0, 0.22), "pitch": 0.0, "crouch": 0.03, "lean": 5.0, "twist": 6.0, "left": 0.0, "ease": "out"},
	{"t": 0.26, "p": Vector3(-0.07, 0.72, 0.38), "pitch": 0.0, "crouch": 0.12, "lean": 20.0, "twist": -4.0, "left": 0.0, "ease": "in"},
	{"t": 0.46, "carry": true, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0, "ease": "inout"},
]
## 낚싯대 던지기: 대를 오른쪽 어깨 위 뒤로 젖혔다가(왼손도 손잡이 끝을 받친다) 앞으로 휘둘러 찌를 날리고,
## 낚는 자세(ROD_FISH)로 멈춘다. 효과 순간(0.3초)에 찌가 대 끝에서 날아간다(FishingSession.CAST_DELAY).
const CAST := [
	{"t": 0.0, "carry": true, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0},
	{"t": 0.17, "p": Vector3(-0.22, 1.18, 0.06), "pitch": -22.0, "roll": 10.0, "spin": 0.0, "crouch": 0.01, "lean": -4.0, "twist": -12.0, "left": 0.8, "ease": "out"},
	{"t": 0.3, "p": Vector3(-0.15, 1.04, 0.4), "pitch": 80.0, "roll": 4.0, "spin": 0.0, "crouch": 0.03, "lean": 8.0, "twist": 5.0, "left": 0.8, "ease": "in"},
	{"t": 0.5, "carry": true, "crouch": 0.0, "lean": 0.0, "twist": 0.0, "left": 0.0, "ease": "out"},
]
## 동작 이름 → [키, 효과가 일어나는 순간(초)]
const ACTIONS := {&"swing": [SWING, 0.4], &"water": [WATER, 0.38], &"pull": [PULL, 0.26], &"sow": [SOW, 0.26], &"cast": [CAST, 0.3]}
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
var _carry_mod: _CarryModifier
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
## 동작을 들고 다니던 자세에서 시작하면 그 순간 도구 자리(첫 구간은 여기서 다음 키로 간다).
var _start_xf := Transform3D.IDENTITY
var _has_start := false

## 들고 다니기: 고른 도구(-1 = 빈손), 오른팔 IK 세기, 바꿔 드는 중이면 이전 자세에서 새 자세로 가는 정도(0~1)
var _carry_tool := -1
var _carry_w := 0.0
var _pose_from := Transform3D.IDENTITY
var _pose_to := Transform3D.IDENTITY
var _carry_t := 1.0
## 도구마다 보이는 정도(0 = 숨김, 1 = 다 보임). 손에서 쏙 나타나고 사라진다.
var _pop := {}
## 가슴 뼈와, 대기 자세에서 그 뼈의 자리(캐릭터 공간). 들고 다니는 도구가 몸과 함께 흔들리게 한다.
var _chest := -1
var _chest_ref := Transform3D.IDENTITY
## 낚는 중이면 낚싯대를 ROD_FISH 로 든다. 대 끝 휘청임(0~1).
var _rod_fishing := false
var _rod_bend := 0.0
## 오른손 뼈와, 대기 자세에서 그 자리(캐릭터 공간). 걷고 뛸 때 손이 흔들리는 만큼 든 도구를 따라 흔든다.
var _hand := -1
var _hand_ref := Vector3.ZERO
var _skel_to_rig := Transform3D.IDENTITY
## 손을 꺾는 장치와, 오른손 뼈에서 손끝 쪽 축(뼈 자기 공간), 지금 손을 꺾어 쥐는 도구(-1 = 꺾지 않음)
var _hand_mod: _HandModifier
var _hand_axis := Vector3.UP
var _hand_tool := -1
## 지금 손을 꺾는 방향(캐릭터 공간)과 세기(0~1). 들고 다니기 ↔ 휘두르기 사이에서 섞인다.
var _hand_dir := Vector3.DOWN
var _hand_w := 0.0


## 쥔 손(HandGrip 블렌드 셰이프)을 입힐 모델 메시와 셰이프 번호, 지금 세기
var _grip_mi: MeshInstance3D
var _grip_idx := Vector2i(-1, -1)
var _grip_now := Vector2(-1.0, -1.0)


## 스켈레톤에 모디파이어를 붙인다. 순서가 중요하다: 몸통 → 다리 IK → 들고 다니기 → 팔 IK.
## 부르기 전에 스켈레톤이 대기 자세여야 한다(가슴 뼈 기준 자리를 여기서 잰다).
func setup(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	# 도구를 든 손은 손가락을 말아 쥔다(손가락 뼈가 없는 모델이라 블렌드 셰이프로)
	for mi: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		if HandGrip.apply(mi):
			_grip_mi = mi
			_grip_idx = Vector2i(mi.find_blend_shape_by_name(&"grip_r"), mi.find_blend_shape_by_name(&"grip_l"))
			break
	_pivot = Node3D.new()
	_pivot.name = "ToolPivot"
	add_child(_pivot)
	for tool: int in TOOLS:
		var spec: Dictionary = TOOLS[tool]
		var m := build_rod() if spec["model"] == null else (spec["model"] as PackedScene).instantiate() as Node3D
		m.rotation_degrees.y = spec["mount"]
		m.scale = Vector3.ONE * float(spec["scale"])
		m.visible = false
		_pivot.add_child(m)
		_models[tool] = m
		_pop[tool] = 0.0
	_right_target = _marker("RightGrip", _pivot)
	_left_target = _marker("LeftGrip", _pivot)
	_right_pole = _marker("RightElbowPole", self)
	_left_pole = _marker("LeftElbowPole", self)

	var to_skel := skeleton.global_transform.affine_inverse() * global_transform
	_skel_to_rig = to_skel.affine_inverse()
	_chest = skeleton.find_bone("Spine2")
	if _chest >= 0:
		_chest_ref = _skel_to_rig * skeleton.get_bone_global_pose(_chest)
	_hand = skeleton.find_bone("RightHand")
	if _hand >= 0:
		_hand_ref = (_skel_to_rig * skeleton.get_bone_global_pose(_hand)).origin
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

	_carry_mod = _CarryModifier.new()
	_carry_mod.name = "ToolCarry"
	_carry_mod.rig = self
	skeleton.add_child(_carry_mod)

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
	# 팔 IK 뒤에 오른손을 꺾는다. 손끝 축 = 쉬는 자세에서 아래팔 → 손 방향을 손 뼈 공간으로.
	if _hand >= 0:
		var fore := skeleton.find_bone("RightForeArm")
		var hand_rest := skeleton.get_bone_global_rest(_hand)
		var along := hand_rest.origin - skeleton.get_bone_global_rest(fore).origin
		_hand_axis = (hand_rest.basis.inverse() * along).normalized()
	_hand_mod = _HandModifier.new()
	_hand_mod.name = "ToolHandBend"
	_hand_mod.rig = self
	skeleton.add_child(_hand_mod)
	_apply_weight(0.0)


func has_action(anim: StringName, tool: int) -> bool:
	if anim in HAND_ACTIONS:
		return true
	if not ACTIONS.has(anim) or not TOOLS.has(tool):
		return false
	# 낚싯대는 던지기만, 물뿌리개만 물 주기, 나머지만 휘두르기
	if (anim == &"cast") or (tool == ItemData.Tool.ROD):
		return anim == &"cast" and tool == ItemData.Tool.ROD
	return (anim == &"water") == (tool == ItemData.Tool.WATERING_CAN)


## 대나무 낚싯대(코드로 만든 모양). 원점 = 오른손이 쥐는 손잡이, +Y = 대 끝(Tip 노드).
static func build_rod() -> Node3D:
	var rod := Node3D.new()
	rod.name = "Rod"
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.78, 0.62, 0.38)
	wood.roughness = 0.8
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.45, 0.3, 0.18)
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.79, 0.6, 0.23)
	brass.metallic = 0.4
	var pole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.008
	cm.bottom_radius = 0.02
	cm.height = 1.62
	cm.radial_segments = 6
	pole.mesh = cm
	pole.material_override = wood
	pole.position.y = 0.73
	rod.add_child(pole)
	# 손잡이(코르크 대신 짙은 감개): 손이 감싸는 곳이 원점에 오게
	var grip := MeshInstance3D.new()
	var gm := CylinderMesh.new()
	gm.top_radius = 0.025
	gm.bottom_radius = 0.027
	gm.height = 0.3
	gm.radial_segments = 8
	grip.mesh = gm
	grip.material_override = dark
	grip.position.y = -0.04
	rod.add_child(grip)
	# 릴은 손 바로 위, 대 아래쪽(+Z: 대를 앞으로 들면 아래를 본다)
	var reel := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.045
	rm.bottom_radius = 0.045
	rm.height = 0.035
	rm.radial_segments = 12
	reel.mesh = rm
	reel.material_override = brass
	reel.position = Vector3(0.0, 0.17, 0.05)
	reel.rotation_degrees = Vector3(0, 0, 90)
	rod.add_child(reel)
	var tip := Node3D.new()
	tip.name = "Tip"
	tip.position = Vector3(0, 1.54, 0)
	rod.add_child(tip)
	for m: MeshInstance3D in [pole, grip, reel]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return rod


## 낚싯대 끝(월드). 낚싯대가 손에 없으면 null.
func rod_tip() -> Variant:
	var m: Node3D = _models.get(ItemData.Tool.ROD)
	if m == null or not m.visible:
		return null
	return (m.get_node("Tip") as Node3D).global_position


## 낚는 동안 낚싯대를 앞으로 내밀어 든다(끝나면 들고 다니는 자세로).
func set_rod_fishing(on: bool) -> void:
	if on == _rod_fishing:
		return
	_rod_fishing = on
	if not on:
		_rod_bend = 0.0
	if _carry_tool == ItemData.Tool.ROD:
		_pose_from = _carry_pose_now() if _carry_w > 0.0 else _carry_target(ItemData.Tool.ROD)
		_pose_to = _carry_target(ItemData.Tool.ROD)
		_carry_t = 0.0


## 대 끝이 휘청이는 정도(입질·감기, 0~1)
func set_rod_bend(v: float) -> void:
	_rod_bend = clampf(v, -1.0, 1.0)


func _rest_pose(tool: int) -> Dictionary:
	if tool == ItemData.Tool.ROD and _rod_fishing:
		return ROD_FISH
	return TOOLS[tool]["carry"] if TOOLS.has(tool) else SIDE


func _carry_target(tool: int) -> Transform3D:
	var pose := _rest_pose(tool)
	return pose_xf(pose["p"], pose["pitch"], pose["roll"], pose["spin"])


## [효과 순간, 전체 길이](초)
func timing(anim: StringName) -> Vector2:
	var keys: Array = ACTIONS[anim][0]
	return Vector2(ACTIONS[anim][1], keys[keys.size() - 1]["t"])


## 동작을 시작한다. reach = 몸에서 내려칠 자리까지 거리(m).
func play(anim: StringName, tool: int, reach: float = 0.9) -> void:
	# 도구를 들고 다니던 중이면 지금 도구 자리에서 출발한다(걷다 멈춘 직후라 몸이 아직 기울어 있어도 튀지 않게).
	_has_start = not _frozen and _carry_w > 0.0 and not _playing
	_start_xf = _pivot.transform
	_keys = build_keys(anim, tool, reach)
	_frozen = false
	_tool = tool
	_time = 0.0
	_length = _keys[_keys.size() - 1]["t"]
	_playing = true
	# 쓰는 도구는 바로 손에 보인다. 손으로 하는 동작이면 들고 있던 도구는 _process 에서 쏙 사라진다.
	if TOOLS.has(tool):
		for t: int in _models:
			_pop[t] = 1.0 if t == tool else 0.0
		_left_target.position = Vector3(0, TOOLS[tool]["left"] * TOOLS[tool]["scale"], 0)
	_apply_pop()
	_sample(0.0)


## 손에 들고 다닐 도구를 정한다(-1 = 빈손). 핫바에서 고른 칸이 바뀔 때 Player 가 부른다.
## instant 가 아니면 들고 있던 도구가 사라지고 → 팔이 새 자세로 옮겨 가고 → 새 도구가 나타난다.
func carry(tool: int, instant: bool = false) -> void:
	if not TOOLS.has(tool):
		tool = -1
	if tool == _carry_tool and not instant:
		return
	if tool >= 0:
		var target := _carry_target(tool)
		if _carry_w > 0.0 and not instant:
			_pose_from = _carry_pose_now()
			_carry_t = 0.0
		else:
			_pose_from = target
			_carry_t = 1.0
		_pose_to = target
	_carry_tool = tool
	if instant:
		_carry_t = 1.0
		_pose_from = _pose_to
		_carry_w = 1.0 if tool >= 0 else 0.0
		for t: int in _pop:
			_pop[t] = 1.0 if t == tool and not _playing else 0.0
		_apply_pop()
		_apply_weight(_weight)


func carried_tool() -> int:
	return _carry_tool


## 그 도구를 들고 다니는 자세(캐릭터 공간, 가슴이 대기 자세일 때).
static func carry_xf(tool: int) -> Transform3D:
	var pose: Dictionary = TOOLS[tool]["carry"] if TOOLS.has(tool) else SIDE
	return pose_xf(pose["p"], pose["pitch"], pose["roll"], pose["spin"])


## 손 자리 p, 자루 각도 pitch·roll·spin(도) → 도구 공간(ToolPivot) 자세
static func pose_xf(p: Vector3, pitch: float, roll: float, spin: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, deg_to_rad(roll)) * Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Basis(Vector3.UP, deg_to_rad(spin)), p)


## 지금 도구가 보이는지(검사용)
func is_shown(tool: int) -> bool:
	return _pop.get(tool, 0.0) > 0.0


## 지금 들고 있는 도구 모델(검사용). 없으면 null.
func held_model() -> Node3D:
	return _models.get(_tool)


## 날이 땅에 닿는 점의 지금 위치(캐릭터 공간, 검사용).
func contact_point() -> Vector3:
	if not TOOLS.has(_tool):
		return Vector3.ZERO
	var spec: Dictionary = TOOLS[_tool]
	return _pivot.transform * (spec["contact"] * float(spec["scale"]))


## 도구 자루 끝(쥔 손에서 날 쪽, 캐릭터 공간, 검사용)
func tool_tip(tool: int) -> Vector3:
	if not TOOLS.has(tool):
		return _pivot.position
	var spec: Dictionary = TOOLS[tool]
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
	_has_start = false
	_playing = false
	_frozen = true
	_time = t
	_sample(t)
	_apply_weight(1.0)


## 동작을 멈춘다. 들고 다니던 도구는 그대로 손에 남는다.
func stop() -> void:
	_playing = false
	_frozen = false
	_has_start = false
	_apply_weight(0.0)
	for t: int in _pop:
		_pop[t] = 1.0 if t == _carry_tool else 0.0
	_apply_pop()


func _process(delta: float) -> void:
	if _frozen:
		return
	if _playing:
		_time += delta
		if _time >= _length:
			_time = _length
			_playing = false
			_has_start = false
		_sample(_time)
		# 처음과 끝은 대기 동작과 섞는다. 끝 자세는 들고 다니는 자세라 이음매가 보이지 않는다.
		_apply_weight(minf(clampf(_time / BLEND_IN, 0.0, 1.0), clampf((_length - _time) / BLEND_OUT, 0.0, 1.0)))
	elif _weight > 0.0:
		_apply_weight(0.0)
	_update_carry(delta)


## 들고 다니기: 안 들 도구는 먼저 사라지고, 그다음 팔이 옮겨 가고, 마지막에 들 도구가 나타난다.
func _update_carry(delta: float) -> void:
	var want := _carry_tool
	if _playing:
		want = _tool if TOOLS.has(_tool) else -1
	var hidden := true
	for t: int in _pop:
		if t != want and _pop[t] > 0.0:
			_pop[t] = move_toward(_pop[t], 0.0, delta / POP)
			hidden = hidden and _pop[t] <= 0.0
	if hidden and not _playing:
		_carry_t = move_toward(_carry_t, 1.0, delta / CARRY_BLEND)
		_carry_w = move_toward(_carry_w, 1.0 if _carry_tool >= 0 else 0.0, delta / CARRY_BLEND)
		if want >= 0 and _carry_t >= 0.7 and _carry_w >= 0.7:
			_pop[want] = move_toward(_pop[want], 1.0, delta / POP)
	_apply_pop()
	if not _playing:
		_apply_weight(_weight)


## 손에 도구가 보이는 만큼 오른손을 쥐고, 두 손으로 쥐는 동안은 왼손도 쥔다.
func _apply_grip() -> void:
	if _grip_mi == null:
		return
	var shown := 0.0
	for t: int in _pop:
		shown = maxf(shown, _pop[t])
	var left := _left_arm.influence if _left_arm and _left_arm.active else 0.0
	var want := Vector2(shown, shown * clampf(left, 0.0, 1.0))
	if want.is_equal_approx(_grip_now):
		return
	_grip_now = want
	if _grip_idx.x >= 0:
		_grip_mi.set_blend_shape_value(_grip_idx.x, want.x)
	if _grip_idx.y >= 0:
		_grip_mi.set_blend_shape_value(_grip_idx.y, want.y)


## 지금 들고 다니는 자세(가슴 흔들림을 더하기 전)
func _carry_pose_now() -> Transform3D:
	var u := _ease(_carry_t, "inout")
	return _pose_from.interpolate_with(_pose_to, u)


## 스켈레톤이 동작을 입힌 뒤, 팔 IK 가 돌기 전에 불린다: 들고 다니는 도구를 가슴 뼈에 맞춰 옮긴다.
func _drive_carry() -> void:
	if _frozen or _playing or _weight > 0.0:
		return
	if _carry_w <= 0.0 and not _any_shown():
		return
	var xf := _carry_pose_now()
	var follow := _carry_follow()
	if _chest >= 0:
		var chest := _skel_to_rig * _skeleton.get_bone_global_pose(_chest)
		var delta := chest * _chest_ref.affine_inverse()
		var at := delta * xf.origin
		var turn := CHEST_FOLLOW
		if follow > 0.0 and _hand >= 0:
			# 손에 든 도구: 걷기·뛰기 동작의 오른손 흔들림을 줄여서 따라가고(뛸 때 손이 가슴까지 올라와도
			# 도구가 머리 위로 솟지 않게 흔들림 크기를 묶는다), 자루는 흔들림 반대로 살짝 처진다.
			# 팔에 매달린 손이 도구를 세워 쥐므로 가슴 기울기는 조금만 따른다.
			var swing := ((_skel_to_rig * _skeleton.get_bone_global_pose(_hand)).origin - _hand_ref) * follow
			swing.y = clampf(swing.y, -0.03, 0.05)
			swing = swing.limit_length(SWING_MAX)
			at = at.lerp(xf.origin + swing, follow)
			var tilt := clampf(-swing.z * SWING_TILT, -10.0, 10.0)
			xf.basis = Basis(Vector3.RIGHT, deg_to_rad(tilt)) * xf.basis
			turn *= 1.0 - follow
		xf = Transform3D(Basis().slerp(delta.basis.orthonormalized(), turn) * xf.basis, at)
	if _carry_tool == ItemData.Tool.ROD and _rod_bend != 0.0:
		# 입질·감기: 손을 축으로 대 끝이 아래로 휘청인다
		xf.basis = xf.basis * Basis(Vector3.RIGHT, deg_to_rad(ROD_BEND * _rod_bend))
	_pivot.transform = xf
	_place_grip(_carry_tool, 1.0, true)
	_place_poles(xf.origin)


## 지금 들고 있는 자세의 follow(바꿔 드는 중이면 들 도구 쪽)
func _carry_follow() -> float:
	if not TOOLS.has(_carry_tool):
		return 0.0
	return float(_rest_pose(_carry_tool).get("follow", 0.0)) * minf(_carry_w, 1.0)


func _any_shown() -> bool:
	for t: int in _pop:
		if _pop[t] > 0.0:
			return true
	return false


func _apply_pop() -> void:
	for t: int in _models:
		var v: float = _pop[t]
		var m: Node3D = _models[t]
		m.visible = v > 0.0
		if m.visible:
			# 살짝 크게 튀었다가 제 크기로(손에서 쏙)
			var k := 1.0 if v >= 1.0 else _pop_curve(v)
			m.scale = Vector3.ONE * float(TOOLS[t]["scale"]) * maxf(k, 0.01)
	_apply_grip()


static func _pop_curve(v: float) -> float:
	var c := 1.70158
	var x := v - 1.0
	return 1.0 + (c + 1.0) * x * x * x + c * x * x


## 키를 만든다: impact 키는 날이 reach 거리 땅에 닿도록, recoil 키는 그보다 살짝 튀어 오르게 채운다.
## carry 키는 그 도구를 들고 다니는 자세(손으로 하는 동작이면 들고 있던 도구의 자세, 빈손이면 대기 자세)로 채운다.
func build_keys(anim: StringName, tool: int, reach: float) -> Array:
	var keys: Array = []
	var spec: Dictionary = TOOLS.get(tool, {})
	var rest_tool := tool if TOOLS.has(tool) else _carry_tool
	var rest: Dictionary = _rest_pose(rest_tool)
	var impact := {}
	for k: Dictionary in ACTIONS[anim][0]:
		var key := k.duplicate()
		if key.get("carry", false):
			key["p"] = rest["p"]
			key["pitch"] = rest["pitch"]
			key["roll"] = rest["roll"]
			key["spin"] = rest["spin"]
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
	var seg := 0
	for i in range(1, _keys.size()):
		b = _keys[i]
		seg = i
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
	var spin := lerpf(a.get("spin", 0.0), b.get("spin", 0.0), u)
	if seg == 1 and _has_start and absf(b.get("spin", 0.0) - _keys[0].get("spin", 0.0)) < 1.0:
		# 첫 구간: 들고 다니던 도구 자리(가슴 흔들림 포함)에서 다음 키로
		var xf := _start_xf.interpolate_with(pose_xf(b["p"], b["pitch"], b.get("roll", 0.0), b.get("spin", 0.0)), u)
		_pivot.transform = xf
		p = xf.origin
	else:
		if seg == 1 and _has_start:
			# 자루를 돌리며 들어 올리는 구간은 회전이 커서 섞지 않고 위치만 들고 다니던 자리에서 출발한다.
			p = _start_xf.origin.lerp(b["p"], u)
		_pivot.transform = pose_xf(p, pitch, roll, spin)
	_body.crouch = lerpf(a["crouch"], b["crouch"], u)
	_body.lean = lerpf(a["lean"], b["lean"], u)
	_body.twist = lerpf(a["twist"], b["twist"], u)
	_left_arm.set_meta(&"left", lerpf(a["left"], b["left"], u))
	# 들고 다니던 쥐는 법(손 꺾기·자루 쥔 자리)은 첫 구간에서 풀린다.
	var hold := (1.0 - u) if (seg == 1 and _has_start) else 0.0
	_place_grip(_tool, hold, false)
	_place_poles(p)


## 손바닥으로 쥐기: 손을 _hand_dir 로 꺾어(_HandModifier) 손바닥이 손잡이·자루를 덮게 하고, 손목은 손잡이(도구 원점)에서
## 그 반대로 손바닥 길이만큼 둔다. 팔 IK 는 손목만 맞추고 손은 아래팔을 따라 곧게 뻗으므로, 그대로 두면
## 큰 손이 손잡이 너머로 뻗어 도구를 놓친 것처럼 보인다.
##  - 물뿌리개(palm·hand_dir): 들고 다닐 때도 물 줄 때도 늘 위 손잡이를 쥔다.
##  - 세워 드는 긴 도구: 들고 다닐 때만(carry_hold 가중치) 자루를 감싸 쥐고, 휘두를 때는 원래 손.
## carry_slide 가 있는 도구는 들고 다닐 때 자루를 더 위에서 쥔다(모델을 자루 방향으로 내린다).
func _place_grip(tool: int, carry_hold: float, carrying: bool) -> void:
	_hand_tool = -1
	_hand_w = 0.0
	if not TOOLS.has(tool):
		_right_target.position = Vector3.ZERO
		return
	var spec: Dictionary = TOOLS[tool]
	var dir := Vector3.ZERO
	var palm := 0.0
	var w := 0.0
	if float(spec.get("palm", 0.0)) > 0.0:
		dir = spec["hand_dir"]
		palm = spec["palm"]
		w = 1.0
	elif spec.has("carry_hand"):
		dir = spec["carry_hand"]
		palm = spec["carry_palm"]
		w = carry_hold
	elif spec["carry"] == UPRIGHT:
		dir = UPRIGHT_HAND
		palm = UPRIGHT_PALM
		w = carry_hold
	var slide := float(spec.get("carry_slide", 0.0)) * (carry_hold if not carrying else 1.0) * float(spec["scale"])
	var m: Node3D = _models[tool]
	m.position = Vector3(0.0, -slide, 0.0)
	if w <= 0.0:
		_right_target.position = Vector3.ZERO
		return
	_hand_tool = tool
	_hand_w = w
	_hand_dir = dir.normalized()
	_right_target.position = _pivot.basis.inverse() * (-_hand_dir * palm * w)


## 지금 도구 손잡이 자리(캐릭터 공간, 검사용). 손목(grip_targets)과 다를 수 있다.
func handle_point() -> Vector3:
	return _pivot.position


## 손바닥 가운데(캐릭터 공간, 검사용): 손목에서 손끝 쪽으로 palm 만큼. 스켈레톤이 갱신된 직후에 부른다.
func palm_point(palm: float) -> Vector3:
	var gp := _skel_to_rig * _skeleton.get_bone_global_pose(_hand)
	return gp.origin + (gp.basis * _hand_axis).normalized() * palm


## 팔꿈치는 손과 어깨 사이에서 바깥·아래·조금 뒤를 향한다.
func _place_poles(hand: Vector3) -> void:
	var left_hand := _left_target.global_position
	var to_local := global_transform.affine_inverse()
	var lh := to_local * left_hand
	_right_pole.position = (hand + Vector3(-0.14, 1.15, 0.02)) * 0.5 + Vector3(-0.45, -0.25, -0.15)
	_left_pole.position = (lh + Vector3(0.14, 1.15, 0.02)) * 0.5 + Vector3(0.45, -0.25, -0.15)


## w = 동작 세기. 몸통·다리·왼팔은 동작 중에만, 오른팔은 도구를 들고 다니는 동안에도 IK를 쓴다.
func _apply_weight(w: float) -> void:
	_weight = w
	for m: SkeletonModifier3D in [_body, _legs]:
		m.active = w > 0.0
		m.influence = w
	var right := maxf(w, _carry_w)
	_right_arm.active = right > 0.0
	_right_arm.influence = right
	if _hand_mod:
		_hand_mod.active = right > 0.0
		_hand_mod.influence = right
	var left := w * float(_left_arm.get_meta(&"left", 0.0))
	_left_arm.active = left > 0.0
	_left_arm.influence = left
	_apply_grip()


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


## 팔 IK 뒤에 손 뼈를 돌려 손끝이 hand_dir 를 향하게 한다(손바닥으로 쥐는 도구만).
func _bend_hand() -> void:
	if _hand < 0 or _hand_tool < 0 or not _models[_hand_tool].visible:
		return
	var want := (_skel_to_rig.basis.inverse() * _hand_dir).normalized()  # 캐릭터 공간 → 스켈레톤 공간
	var gp := _skeleton.get_bone_global_pose(_hand)
	var now := (gp.basis * _hand_axis).normalized()
	if now.dot(want) > 0.9999 or _hand_w <= 0.0:
		return
	var turn := Basis(Quaternion.IDENTITY.slerp(Quaternion(now, want), _hand_w))
	_skeleton.set_bone_global_pose(_hand, Transform3D(turn * gp.basis, gp.origin))


## 몸 동작이 입혀진 뒤, 팔 IK 보다 먼저 돌아 들고 다니는 도구를 옮긴다.
class _CarryModifier:
	extends SkeletonModifier3D

	var rig: ToolRig

	func _process_modification_with_delta(_delta: float) -> void:
		if rig:
			rig._drive_carry()


class _HandModifier:
	extends SkeletonModifier3D

	var rig: ToolRig

	func _process_modification_with_delta(_delta: float) -> void:
		if rig:
			rig._bend_hand()
