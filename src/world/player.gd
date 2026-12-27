class_name Player
extends CharacterBody3D
## 플레이어: 이동, 대상 타일 고르기, 도구 사용, 상호작용.
## 입력은 Platform이 등록한 액션만 쓰므로 키보드·게임패드·가상 조이스틱이 똑같이 동작한다.
## 데스크톱에서는 마우스가 가리키는 칸이 바로 옆이면 그 칸을, 아니면 바라보는 칸을 대상으로 삼는다.
## 모델은 glTF 관례대로 +Z를 앞으로 본다고 가정한다.

signal facing_cell_changed(cell: Vector2i)
signal target_changed(cell: Vector2i)

## 타일 한 칸 = 1m.
const TILE_SIZE := 1.0
## Godot은 glb의 idle_loop, walk_loop 를 반복 동작 idle, walk 로 가져온다.
const ANIM_IDLE := &"idle"
const ANIM_WALK := &"walk"
const ANIM_RUN := &"run"
## 한 번 하는 동작: 재생 속도, 효과가 일어나는 순간(초), 전체 길이(초, 이 동안 움직이지 않음).
## 동작 파일은 24fps. swing 1.125초(14프레임에 내려침), water 1.25초(14프레임에 기울임), pickup 4.17초(가운데쯤 땅에 손).
const ACTIONS := {
	&"swing": {"speed": 1.6, "impact": 0.36, "length": 0.7},
	&"water": {"speed": 1.6, "impact": 0.36, "length": 0.78},
	&"pickup": {"speed": 3.6, "impact": 0.55, "length": 1.1},
}
## 동작이 없는 모델(테스트용 등)에서 쓰는 기본값
const FALLBACK_ACTION := {"speed": 1.0, "impact": 0.15, "length": 0.32}
## 동작이 끝나기 이만큼 전(초)부터 누른 것은 기억했다가 끝나자마자 한다(빨리 두 번 눌러도 씹히지 않게).
const BUFFER_SECONDS := 0.4
## 손이 닿는 거리(m). 상호작용 물체의 radius 에 더해진다.
const HAND_REACH := 0.9

@export var walk_speed: float = 3.2
@export var acceleration: float = 32.0
@export var turn_sharpness: float = 14.0
## 앞쪽 타일을 고를 때 몸 중심에서 얼마나 앞을 보는지(m).
@export var reach: float = 0.85
## 동작을 1배속으로 틀 때 땅을 디딘 발이 뒤로 미는 속도(m/s). 이동 속도 ÷ 이 값으로 재생하면 발이 미끄러지지 않는다.
## tests/anim_test.gd 가 모델에서 재서 맞는지 확인한다.
@export var walk_anim_speed: float = 0.71
@export var run_anim_speed: float = 2.72
## 이보다 빠르면 뛰기 동작(m/s). 키보드는 곧바로 walk_speed 까지 올라가 뛰고, 조이스틱을 살짝 밀면 걷는다.
@export var run_above: float = 1.9

## 농장 씬이 채워 준다. 마을처럼 밭이 없는 곳에서는 null.
var grid: FarmGrid
## 마지막으로 움직인 방향(월드, 수평 단위 벡터).
var facing := Vector3.BACK
## 지금 바라보는 타일 좌표(x, z).
var facing_cell := Vector2i(0, 0)
## 도구·상호작용 대상 타일.
var target_cell := Vector2i(0, 0)

@onready var _visual: Node3D = $Visual

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _anim: AnimationPlayer
## 동작 중이면 남은 시간(초). 이 동안은 걷지도, 다른 도구를 쓰지도 않는다.
var _busy := 0.0
## 동작 중에 미리 누른 것: &"use_tool" 또는 &"interact"
var _queued: StringName = &""
## 누른 채로 있어 이어서 하는 일. 처음 누를 때 한 일(갈기·물 주기·심기·수확…)과 같은 일만 이어 한다
## (예: 돌을 캐다가 옆의 갈아 둔 땅을 되돌리지 않게). 빈 값이면 이어 하지 않는다.
var _repeat: StringName = &""
## 도구 쓰기(휘두르기·물 주기)는 ToolRig 가 도구 길과 IK로 만든다. 줍기는 모델 동작(pickup)을 쓴다.
var _rig: ToolRig
var _prompt := ""
var _mouse_cell_valid := false
## 발소리: 걸은 거리를 모아 한 걸음 길이가 되면 바닥 종류에 맞는 소리를 낸다.
var _step_dist := 0.0
var _step_variant := 0
## 몸은 물리(초당 60번)로 움직이지만, 그림(Visual)과 카메라는 그 사이를 이어 화면 주사율대로 부드럽게 따라간다.
## 휴대폰처럼 프레임이 들쭉날쭉하거나 120Hz 화면이면, 그대로 두면 걸을 때 캐릭터가 덜컥덜컥 움직인다.
var _phys_prev := Vector3.ZERO
var _phys_now := Vector3.ZERO
var _yaw_target := 0.0
## 지금 하고 있는 낚시(없으면 null). 사용·행동 버튼은 여기로 가고, 움직이면 줄을 감는다.
var fishing: FishingSession
## 지금 하고 있는 축제 놀거리(없으면 null). 사용·행동 버튼은 여기로 가고, 자리·보는 쪽은 놀이가 정한다.
var playing: FestivalGame
## 놀이가 시키는 뛰는 높이
var stage_hop := 0.0
## 놀이가 시키는 걷는 빠르기(m/s, 춤출 때). 0이면 서 있다.
var stage_speed := 0.0
var _mouse_cell := Vector2i.ZERO


## 창(대화·상점…)이 닫혀 게임이 다시 움직인 때. 대화를 닫은 E 키나 터치 "행동" 단추는 같은 프레임에 여기서도
## "방금 눌림"으로 보여, 그대로 두면 바로 또 말을 걸어 대화가 끝나지 않는다. 연달아 누르던 마지막 한 번도 함께 거른다.
const AFTER_WINDOW_MS := 220
var _resumed_at := -AFTER_WINDOW_MS


func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_resumed_at = Time.get_ticks_msec()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"see_through_at", Vector3(0, -1000, 0))


func _ready() -> void:
	add_to_group(&"player")
	# 비스듬히 부딪히면 늘 옆으로 미끄러진다. 엔진 기본값(15도 안쪽이면 멈춤)에서는 터치 스틱으로 돌 모서리에
	# 닿았을 때 스틱을 밀고 있어도 그 자리에 붙어 버렸다.
	wall_min_slide_angle = 0.0
	_anim = _visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim:
		for anim_name in [ANIM_IDLE, ANIM_WALK]:
			if _anim.has_animation(anim_name):
				_anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
		_play(ANIM_IDLE)
		# 게임이 멈춘 채(장소 이동 페이드, 창) 생겨도 T자 기본 자세가 보이지 않게 첫 자세를 바로 입힌다.
		_anim.seek(0.0, true)
	var skel := _visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel and skel.find_bone("RightHand") >= 0:
		_rig = ToolRig.new()
		_rig.name = "ToolRig"
		_visual.add_child(_rig)
		_rig.setup(skel)
		# 핫바에서 고른 도구를 손에 들고 다닌다(세워 들거나 옆에 들고).
		EventBus.hotbar_selected.connect(_sync_carry.unbind(1))
		Inventory.changed.connect(_sync_carry)
		EventBus.stage_changed.connect(func(_on: bool) -> void: _sync_carry())
		_sync_carry(true)
	# 밤길을 비추는 허리춤 초롱
	var lantern := PlayerLantern.new()
	lantern.name = "Lantern"
	_visual.add_child(lantern)
	_update_facing_cell(true)


## 핫바에서 고른 칸이 도구면 그 도구를, 아니면 빈손으로 다닌다.
func _sync_carry(instant: bool = false) -> void:
	var held := Inventory.selected_item()
	var rod := held != null and held.tool == ItemData.Tool.ROD
	# 낚는 중에 다른 것을 고르면 줄을 감는다
	if fishing and not rod:
		fishing.cancel()
	if _rig == null:
		return
	var item := Inventory.selected_item()
	_rig.carry(item.tool if item and item.kind == ItemData.Kind.TOOL and playing == null else -1, instant)


## 검수용: 그 도구를 든 채(바로) 서 있거나 걷는 모습을 본다(tests/anim_sheet.gd).
func debug_carry(tool: int) -> void:
	if _rig:
		_rig.stop()
		_rig.carry(tool, true)


func is_busy() -> bool:
	return _busy > 0.0 or fishing != null or playing != null


## 낚싯대 끝(줄이 시작하는 곳, 월드). 낚싯대가 없으면 머리 위쯤.
func rod_tip() -> Vector3:
	var tip: Variant = _rig.rod_tip() if _rig else null
	if tip is Vector3:
		return tip
	return global_position + Vector3(0, 1.6, 0) + facing * 0.8


## 낚싯대 끝 휘청임(낚는 중, FishingSession 이 부른다)
func rod_bend(v: float) -> void:
	if _rig:
		_rig.set_rod_bend(v)


## 손에서 물건이 튀어 오르는 그림(거둘 때·낚을 때)
func pop_item(icon: Texture2D) -> void:
	if _rig:
		_rig.pop_item(icon)


## 낚시: 바라보는 쪽 세 칸 안(또는 바로 둘레)의 연못을 찾아 던진다.
func _start_fishing() -> void:
	if grid == null:
		EventBus.toast.emit(tr("낚시는 농장 연못에서 할 수 있어요"))
		AudioDirector.play_ui("ui_error")
		return
	var cell: Variant = _fishing_water()
	if cell == null:
		EventBus.toast.emit(tr("연못 가에 서서 물을 보고 낚싯대를 써요"))
		AudioDirector.play_ui("ui_error")
		return
	if Fishing.left_today() <= 0:
		EventBus.toast.emit(tr("오늘은 연못이 조용해요. 내일 다시 와 봐요"))
		AudioDirector.play_ui("ui_error")
		return
	if not PlayerState.use_energy(Fishing.ENERGY):
		EventBus.toast.emit(tr("너무 지쳤어요. 오늘은 쉬세요"))
		return
	_face_cell(cell)
	velocity = Vector3.ZERO
	# 대를 뒤로 젖혔다 앞으로 휘둘러 던지고(ToolRig "cast"), 낚는 동안 앞으로 내밀어 든다.
	if _rig:
		_rig.set_rod_fishing(true)
		_rig.play(&"cast", ItemData.Tool.ROD)
	fishing = FishingSession.begin(self, cell)
	fishing.finished.connect(func(_fish: StringName) -> void:
		fishing = null
		if _rig:
			_rig.set_rod_fishing(false))


## 낚싯대를 던질 연못 칸: 앞으로 1~3칸 안의 물 칸 가운데 물이 이어지는 가장 먼 칸(넓은 연못에서는 물가가 아니라
## 조금 멀리 던진다). 앞에 물이 없으면 몸 둘레 8칸 중 바라보는 쪽. 없으면 null.
func _fishing_water() -> Variant:
	var dir := Vector2i(roundi(facing.x), roundi(facing.z))
	if dir == Vector2i.ZERO:
		dir = Vector2i(0, 1)
	var me := current_cell()
	var best: Variant = null
	for k in range(1, 4):
		var c := me + dir * k
		if grid.is_water(c):
			best = c
		elif best != null or grid.has_crop(c) or grid.debris_at(c) != &"":
			break
	return best if best != null else _water_near()


## 그 방향을 바로 바라보게 한다(장소 이동으로 새로 섰을 때 등).
func face_direction(dir: Vector3) -> void:
	dir.y = 0.0
	if dir.length() < 0.01:
		return
	facing = dir.normalized()
	_visual.rotation.y = atan2(facing.x, facing.z)
	_yaw_target = _visual.rotation.y
	_update_facing_cell(true)


## 그 방향으로 부드럽게 돌아선다(축제 놀이).
func turn_to(dir: Vector3) -> void:
	dir.y = 0.0
	if dir.length() > 0.01:
		facing = dir.normalized()
		_yaw_target = atan2(facing.x, facing.z)


## 동작을 재생하고, 효과가 일어나는 순간에 effect 를 부른다. 그동안 손에 tool 을 든다.
func _act(anim: StringName, tool: int, effect: Callable) -> void:
	velocity = Vector3.ZERO
	if _rig and _rig.has_action(anim, tool):
		# 도구 동작: 몸은 대기 동작 위에 ToolRig 가 자세를 얹는다.
		var timing := _rig.timing(anim)
		_busy = timing.y
		_play(ANIM_IDLE)
		_rig.play(anim, tool, _reach_to(target_cell))
		if anim == &"swing":
			# 내려치기 시작할 때 바람 가르는 소리(감기 꼭대기 0.31초 → 내려침 0.4초)
			get_tree().create_timer(timing.x - 0.12, false).timeout.connect(
				func() -> void: AudioDirector.play_sfx("sfx_tool_swing", -4.0, 0.1))
		await get_tree().create_timer(timing.x, false).timeout
		effect.call()
		return
	var spec: Dictionary = ACTIONS.get(anim, FALLBACK_ACTION)
	if _anim == null or not _anim.has_animation(anim):
		spec = FALLBACK_ACTION
	_busy = spec["length"]
	if _anim and _anim.has_animation(anim):
		_anim.play(anim, 0.08, spec["speed"])
	await get_tree().create_timer(spec["impact"], false).timeout
	effect.call()


## 몸에서 그 칸 가운데까지 수평 거리(m). 도구 날이 거기에 닿게 한다.
func _reach_to(cell: Vector2i) -> float:
	var to := cell_center(cell) - global_position
	to.y = 0.0
	return to.length() if grid else reach


## 검수용: 그 동작·도구의 t초 자세로 멈춘다(tests/anim_sheet.gd).
func debug_action(anim: StringName, tool: int, t: float) -> void:
	if _rig and _rig.has_action(anim, tool):
		_play(ANIM_IDLE)
		_anim.seek(0.0, true)
		_rig.pose_at(anim, tool, t, reach + 0.1)
	elif _anim and _anim.has_animation(anim):
		_anim.play(anim)
		_anim.seek(t, true)
		_anim.pause()


func debug_action_length(anim: StringName, tool: int) -> float:
	if _rig and _rig.has_action(anim, tool):
		return _rig.timing(anim).y
	return _anim.get_animation(anim).length if _anim and _anim.has_animation(anim) else 0.0


func _process(delta: float) -> void:
	_busy = maxf(_busy - delta, 0.0)
	_smooth_visual(delta)
	# 건물이 주인공을 가리면 그 둘레를 비워 보이게 한다(building.gdshader)
	RenderingServer.global_shader_parameter_set(&"see_through_at", view_position() + Vector3(0, 0.9, 0))
	var speed := Vector2(velocity.x, velocity.z).length() if playing == null else stage_speed
	if _busy > 0.0:
		pass  # 한 번 하는 동작이 재생 중
	elif speed > run_above and _anim and _anim.has_animation(ANIM_RUN):
		_play(ANIM_RUN, clampf(speed / run_anim_speed, 0.7, 1.5))
	elif speed > 0.4:
		_play(ANIM_WALK, clampf(speed / walk_anim_speed, 0.6, 2.8))
	else:
		_play(ANIM_IDLE)

	# 터치 버튼은 입력 이벤트 없이 액션 상태만 바꾸므로 여기서 눌림을 확인한다.
	# 창을 닫은 그 누름은 넘긴다(AFTER_WINDOW_MS).
	if Time.get_ticks_msec() - _resumed_at >= AFTER_WINDOW_MS:
		if Input.is_action_just_pressed(&"use_tool"):
			_press(&"use_tool")
		if Input.is_action_just_pressed(&"interact"):
			_press(&"interact")
	_update_mouse_cell()
	_update_target()
	_keep_working()
	_update_prompt()


## 누르는 순간: 지금 할 수 있으면 하고, 동작이 곧 끝나면 기억해 둔다.
func _press(what: StringName) -> void:
	if playing:
		playing.press()
		return
	if _busy > 0.0 and fishing == null:
		if _busy <= BUFFER_SECONDS:
			_queued = what
		return
	_repeat = _use_work() if what == &"use_tool" else _hand_work()
	if what == &"use_tool":
		use_tool()
	else:
		interact()


## 동작이 끝난 뒤: 미리 누른 것을 하고, 누른 채로 있으면 같은 일을 다음 칸에 이어 한다.
func _keep_working() -> void:
	if _busy > 0.0 or fishing or playing:
		return
	if _queued != &"":
		var what := _queued
		_queued = &""
		_press(what)
		return
	if _repeat == &"":
		return
	var hand := _repeat in HAND_WORK
	if not _is_held(&"interact", MOUSE_BUTTON_RIGHT) if hand else not _is_held(&"use_tool", MOUSE_BUTTON_LEFT):
		_repeat = &""
		return
	if (_hand_work() if hand else _use_work()) != _repeat:
		return  # 이 칸에는 할 일이 없다. 누른 채 걸어가면 다음 칸에서 이어 한다.
	Hints.shown[&"hold"] = true  # 이미 알고 있다
	if hand:
		interact()
	else:
		use_tool()
	# 기력이 모자라거나 가방이 차서 하지 못했으면 다시 누를 때까지 멈춘다(같은 알림이 계속 뜨지 않게).
	if _busy <= 0.0:
		_repeat = &""


func _is_held(action: StringName, button: MouseButton) -> bool:
	return Input.is_action_pressed(action) or (not Platform.is_touch and Input.is_mouse_button_pressed(button))


## 맨손으로 이어 하는 일
const HAND_WORK: Array[StringName] = [&"harvest", &"pull"]


## 지금 도구·씨앗을 쓰면 겨눈 칸에 일어날 일. 이어 할 만한 일이 아니면 빈 값.
func _use_work() -> StringName:
	var item := Inventory.selected_item()
	if grid == null or item == null:
		return &""
	if item.kind == ItemData.Kind.SEED:
		return &"plant" if grid.can_plant(target_cell, item.crop_id) else &""
	if item.kind != ItemData.Kind.TOOL or item.tool == ItemData.Tool.ROD:
		return &""
	if item.tool == ItemData.Tool.WATERING_CAN:
		return &"water" if PlayerState.water > 0 and grid.can_water(target_cell) else &""
	return grid.tool_action(item.tool, target_cell)


## 지금 행동 단추를 누르면 맨손으로 할 밭일. 주민·문 같은 것은 이어 하지 않는다.
func _hand_work() -> StringName:
	if grid == null:
		return &""
	if _harvest_candidate() != null:
		return &"harvest"
	return &"pull" if grid.debris_at(target_cell) == &"weed" or grid.is_dead(target_cell) else &""


func _unhandled_input(event: InputEvent) -> void:
	# 마우스 클릭으로 도구 사용·상호작용. 터치에서 흉내 낸 마우스 이벤트는 무시한다(터치 버튼이 따로 있음).
	if event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_press(&"use_tool")
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_press(&"interact")
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	# 축제 놀이 동안은 놀이가 자리를 정한다
	if playing:
		velocity = Vector3.ZERO
		return
	var input := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if fishing and input.length() > 0.5:
		fishing.cancel(tr("줄을 감았어요"))
	if _busy > 0.0 or fishing:
		input = Vector2.ZERO
	var move := Vector3.ZERO
	if input != Vector2.ZERO:
		var cam := get_viewport().get_camera_3d()
		var yaw := cam.global_rotation.y if cam else 0.0
		move = Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, yaw)
		facing = move.normalized()

	var target := move * walk_speed
	velocity.x = move_toward(velocity.x, target.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target.z, acceleration * delta)
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	_phys_prev = global_position
	move_and_slide()
	_phys_now = global_position
	_footsteps(delta)
	_yaw_target = atan2(facing.x, facing.z)
	_update_facing_cell()


## 그림을 지난 물리 자리와 지금 물리 자리 사이(이번 프레임 몫)에 두고, 도는 것도 프레임마다 부드럽게 한다.
func _smooth_visual(delta: float) -> void:
	if global_position.distance_squared_to(_phys_now) > 0.0001:
		# 물리 밖에서 옮겨졌다(처음 놓기, 순간 이동): 이어 붙이지 않고 바로 그 자리
		_phys_prev = global_position
		_phys_now = global_position
	_visual.position = view_position() - global_position + Vector3(0, stage_hop if playing else 0.0, 0)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, _yaw_target, 1.0 - exp(-turn_sharpness * delta))


## 화면에 보이는 자리(물리 사이를 이은 자리). 카메라가 이 점을 따라간다.
func view_position() -> Vector3:
	if global_position.distance_squared_to(_phys_now) > 0.0001:
		return global_position
	return _phys_prev.lerp(_phys_now, clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0))


# ---------------------------------------------------------------- 발소리

const STEP_VARIANTS := ["a", "b", "c"]


func _footsteps(delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed < 0.4 or not is_on_floor() or _busy > 0.0:
		_step_dist = 0.0
		return
	_step_dist += speed * delta
	# 걷기 0.62m, 뛰기 0.95m 마다 한 걸음(동작의 발 디딤과 대략 맞춘 값)
	var stride := 0.95 if speed > run_above else 0.62
	if _step_dist >= stride:
		_step_dist -= stride
		_step_variant = (_step_variant + 1 + randi() % 2) % STEP_VARIANTS.size()
		AudioDirector.play_sfx("sfx_step_%s_%s" % [surface(), STEP_VARIANTS[_step_variant]], -6.0 if speed > run_above else -9.0, 0.08)


## 발밑 바닥: 돌 광장(stone), 흙길·갈아 둔 밭(dirt), 그 밖은 풀(grass)
func surface() -> String:
	var loc := World.current_scene() as Location
	var p := Vector2(global_position.x, global_position.z)
	if loc:
		for c: Vector4 in loc.plazas:
			if p.distance_to(Vector2(c.x, c.y)) < c.z:
				return "stone"
		for sg: Vector4 in loc.paths:
			var a := Vector2(sg.x, sg.y)
			var b := Vector2(sg.z, sg.w)
			var ab := b - a
			var t := clampf((p - a).dot(ab) / maxf(ab.dot(ab), 0.0001), 0.0, 1.0)
			if p.distance_to(a + ab * t) < 0.9:
				return "dirt"
	if grid and grid.is_tilled(current_cell()):
		return "dirt"
	return "grass"


# ---------------------------------------------------------------- 대상 고르기

func current_cell() -> Vector2i:
	return Vector2i(floori(global_position.x / TILE_SIZE), floori(global_position.z / TILE_SIZE))


static func cell_center(cell: Vector2i) -> Vector3:
	return Vector3((cell.x + 0.5) * TILE_SIZE, 0.0, (cell.y + 0.5) * TILE_SIZE)


## 바라보는 방향을 동서남북 중 하나로 맞춰 앞 칸을 고른다. 농사 조작이 예측 가능해진다.
func _update_facing_cell(force: bool = false) -> void:
	var dir := Vector3(signf(facing.x), 0.0, 0.0) if absf(facing.x) > absf(facing.z) else Vector3(0.0, 0.0, signf(facing.z))
	var ahead := global_position + dir * reach
	var cell := Vector2i(floori(ahead.x / TILE_SIZE), floori(ahead.z / TILE_SIZE))
	if force or cell != facing_cell:
		facing_cell = cell
		facing_cell_changed.emit(cell)


func _update_mouse_cell() -> void:
	_mouse_cell_valid = false
	if Platform.is_touch:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var mp := get_viewport().get_mouse_position()
	var origin := cam.project_ray_origin(mp)
	var dir := cam.project_ray_normal(mp)
	if absf(dir.y) < 0.0001:
		return
	var t := -origin.y / dir.y
	if t <= 0.0:
		return
	var p := origin + dir * t
	_mouse_cell = Vector2i(floori(p.x / TILE_SIZE), floori(p.z / TILE_SIZE))
	_mouse_cell_valid = true


func _update_target() -> void:
	var cell := facing_cell
	if _mouse_cell_valid:
		var me := current_cell()
		if maxi(absi(_mouse_cell.x - me.x), absi(_mouse_cell.y - me.y)) <= 1 and _mouse_cell != me:
			cell = _mouse_cell
	if cell != target_cell:
		target_cell = cell
		target_changed.emit(cell)


func _face_cell(cell: Vector2i) -> void:
	var to := cell_center(cell) - global_position
	to.y = 0.0
	if to.length() > 0.05:
		facing = to.normalized()


# ---------------------------------------------------------------- 도구

func use_tool() -> void:
	if playing:
		playing.press()
		return
	if fishing:
		fishing.press()
		return
	if _busy > 0.0:
		return
	var item := Inventory.selected_item()
	if item == null:
		return
	if item.tool == ItemData.Tool.ROD:
		_start_fishing()
		return
	# 거둔 작물을 들고 쓰면 먹을지 묻는다(어디서나).
	if PlayerState.eat_energy(item) > 0:
		_ask_eat(item)
		return
	if grid == null:
		if item.kind == ItemData.Kind.DECOR:
			EventBus.toast.emit(tr("꾸미기 물건은 농장 마당에 놓을 수 있어요"))
			return
		# 밭이 없는 곳: 물뿌리개는 분수 곁에서 채울 수 있고, 다른 도구는 휘두르기만 하고 아무 일도 없다.
		if item.kind == ItemData.Kind.TOOL:
			if item.tool == ItemData.Tool.WATERING_CAN:
				var spot: Variant = _water_near()
				if spot != null and PlayerState.water < PlayerState.max_water:
					_refill(spot)
					return
				if PlayerState.water <= 0:
					_empty_can_notice()
			var anim := &"water" if item.tool == ItemData.Tool.WATERING_CAN else &"swing"
			_act(anim, item.tool, func() -> void: pass)
		return
	var cell := target_cell
	_face_cell(cell)
	match item.kind:
		ItemData.Kind.TOOL:
			_use_tool_item(item, cell)
		ItemData.Kind.SEED:
			_plant(item, cell)
		ItemData.Kind.PLACEABLE:
			_place(item, cell)
		ItemData.Kind.DECOR:
			_place_decor(item, cell)
		ItemData.Kind.GIFT:
			EventBus.toast.emit(tr("%s은(는) 마음에 둔 주민에게 들고 가서 말을 걸면 건넬 수 있어요") % tr(item.display_name))
		_:
			EventBus.toast.emit(tr("%s은(는) 출하 상자에 넣어 팔 수 있어요") % tr(item.display_name))


## 스프링클러 놓기: 빈 땅에만. 곡괭이로 다시 주울 수 있다.
func _place(item: ItemData, cell: Vector2i) -> void:
	if not grid.can_place_sprinkler(cell):
		EventBus.toast.emit(tr("빈 땅에만 놓을 수 있어요"))
		AudioDirector.play_ui("ui_error")
		return
	# 씨앗처럼 바로 놓고 줄인 뒤 몸짓을 보여 준다(동작 중에 두 번 놓이지 않게).
	grid.place_sprinkler(cell)
	Inventory.remove_at(Inventory.selected, 1)
	_act(&"sow", -1, func() -> void:
		EventBus.fx_requested.emit(&"dirt", cell)
		AudioDirector.play_sfx("sfx_item_drop"))


## 꾸미기 물건 놓기: 밭 밖 마당의 빈 곳에. 놓은 물건에 다가가 살펴보면 돌리거나 가방에 다시 넣는다.
func _place_decor(item: ItemData, cell: Vector2i) -> void:
	if not Decorations.place(cell, item.id, 0, grid):
		EventBus.toast.emit(tr("밭 밖 마당의 빈 곳에만 놓을 수 있어요"))
		AudioDirector.play_ui("ui_error")
		return
	Inventory.remove_at(Inventory.selected, 1)
	_act(&"sow", -1, func() -> void:
		EventBus.fx_requested.emit(&"dirt", cell)
		AudioDirector.play_sfx("sfx_item_drop"))
	if Decorations.count() == 1:
		EventBus.toast.emit(tr("놓은 물건에 다가가 살펴보면 돌리거나 가방에 다시 넣을 수 있어요"))


func _ask_eat(item: ItemData) -> void:
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs == null or dialogs.call("is_open"):
		return
	var index := Inventory.selected
	var text := tr("%s을(를) 먹을까요? 기력 +%d") % [tr(item.display_name), PlayerState.eat_energy(item)]
	if await dialogs.confirm(text, tr("먹기"), tr("그만두기")):
		if Inventory.item_at(index) == item:
			PlayerState.eat(index)


func _use_tool_item(item: ItemData, cell: Vector2i) -> void:
	if item.tool == ItemData.Tool.WATERING_CAN:
		_use_watering_can(cell)
		return
	var action := grid.tool_action(item.tool, cell)
	if action == &"":
		# 아무 일도 없는 칸이어도 휘두르는 동작은 보여 준다(기력은 쓰지 않는다).
		var blocked := grid.debris_at(cell)
		_act(&"swing", item.tool, func() -> void:
			EventBus.tool_used.emit(item.tool, cell, false)
			# 다른 도구가 필요한 나뭇가지·돌이면 무엇으로 치우는지 알려 준다.
			if Hints.NUDGES.has(blocked):
				Hints.nudge(blocked))
		return
	var cost := grid.energy_cost(action, cell)
	if action == &"clear" and PlayerState.no_energy(item.id):
		cost = 0
	elif action == &"clear" and PlayerState.half_energy(item.id):
		cost = maxi(1, cost / 2)
	if not PlayerState.use_energy(cost):
		EventBus.toast.emit(tr("너무 지쳤어요. 오늘은 쉬세요"))
		return
	var debris_kind := grid.debris_at(cell)
	# 손본 괭이는 같은 방향으로 이어진 칸도 함께 간다(기력은 한 번만).
	var extra: Array[Vector2i] = []
	if action == &"till":
		for c in reach_cells(cell, PlayerState.reach(item.id)).slice(1):
			if grid.tool_action(item.tool, c) == &"till":
				extra.append(c)
	_act(&"swing", item.tool, func() -> void:
		_apply_tool_action(item.tool, action, cell, debris_kind)
		for c in extra:
			if grid.tool_action(item.tool, c) == &"till":
				grid.do_tool_action(&"till", c)
				EventBus.fx_requested.emit(&"dirt", c))


func _apply_tool_action(tool: int, action: StringName, cell: Vector2i, debris_kind: StringName) -> void:
	var drop := grid.do_tool_action(action, cell)
	if drop != &"":
		_give(drop, 1)
	var fx: StringName = {&"stone": &"stone", &"twig": &"wood", &"weed": &"leaf"}.get(debris_kind, &"leaf" if action == &"clear_dead" else &"dirt")
	EventBus.fx_requested.emit(fx, cell)
	AudioDirector.play_sfx({&"till": "sfx_hoe_till", &"untill": "sfx_pickaxe_hit"}.get(action, {&"stone": "sfx_rock_break", &"twig": "sfx_axe_chop", &"weed": "sfx_bush_rustle"}.get(debris_kind, "sfx_tool_swing")))
	# 돌·나뭇가지는 단단하게, 흙과 풀은 가볍게 손에 온다.
	Platform.buzz(0.6 if debris_kind in [&"stone", &"twig"] else 0.3, 28 if debris_kind in [&"stone", &"twig"] else 14)
	EventBus.tool_used.emit(tool, cell, true)


func _use_watering_can(cell: Vector2i) -> void:
	var tool := ItemData.Tool.WATERING_CAN
	# 겨눈 칸이 물이면 채운다. 물을 줄 칸이 아니거나 물뿌리개가 비었을 때 바로 옆이 물이어도 채운다
	# (연못 가에 서기만 하면 칸을 정확히 겨누지 않아도 된다).
	var spot: Variant = _water_near()
	if grid.is_water(cell) or (spot != null and PlayerState.water < PlayerState.max_water and (PlayerState.water <= 0 or not grid.can_water(cell))):
		_refill(cell if grid.is_water(cell) else spot)
		return
	if PlayerState.water <= 0:
		_empty_can_notice()
		AudioDirector.play_sfx("sfx_water_empty")
		return
	if not grid.can_water(cell):
		if grid.is_tilled(cell):
			Hints.nudge(&"wet")
		elif grid.in_area(cell):
			Hints.nudge(&"untilled")
		return
	if not PlayerState.use_energy(Balance.data.tool_energy):
		EventBus.toast.emit(tr("너무 지쳤어요. 오늘은 쉬세요"))
		return
	# 손본 물뿌리개는 같은 방향으로 이어진 칸에도 물을 준다(칸마다 물 한 번, 기력은 한 번만).
	var targets: Array[Vector2i] = []
	for c in reach_cells(cell, PlayerState.reach(&"watering_can")):
		if (c == cell or grid.can_water(c)) and PlayerState.use_water():
			targets.append(c)
	var emptied := PlayerState.water <= 0
	_act(&"water", tool, func() -> void:
		for c in targets:
			grid.water(c)
			EventBus.fx_requested.emit(&"water", c)
		AudioDirector.play_sfx("sfx_water_pour")
		EventBus.tool_used.emit(tool, cell, true)
		# 방금 마지막 물을 썼으면 어디서 채우는지 바로 알려 준다(바닥 길 안내도 물가로 바뀐다).
		if emptied:
			_empty_can_notice())


## 물뿌리개 채우기: spot 은 물 칸(Vector2i) 또는 분수 위치(Vector3).
func _refill(spot: Variant) -> void:
	if spot is Vector2i:
		_face_cell(spot)
	elif spot is Vector3:
		var to: Vector3 = spot - global_position
		to.y = 0.0
		if to.length() > 0.05:
			facing = to.normalized()
	_act(&"water", ItemData.Tool.WATERING_CAN, func() -> void:
		PlayerState.refill_water()
		if spot is Vector2i:
			EventBus.fx_requested.emit(&"water", spot)
		EventBus.toast.emit(tr("물뿌리개를 가득 채웠어요"))
		AudioDirector.play_sfx("sfx_water_refill"))


## 물을 뜰 수 있는 곳: 농장에서는 겨눈 칸이 물이면 그 칸, 아니면 몸 둘레 8칸 중 바라보는 쪽에 가장 가까운 물 칸.
## 마을에서는 곁에 있는 흐르는 분수 위치(Vector3). 없으면 null.
func _water_near() -> Variant:
	if grid:
		if grid.is_water(target_cell):
			return target_cell
		var me := current_cell()
		var best: Variant = null
		var best_dot := -2.0
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var c := me + Vector2i(dx, dz)
				if grid.is_water(c):
					var to := cell_center(c) - global_position
					to.y = 0.0
					var d := facing.dot(to.normalized()) if to.length() > 0.01 else 1.0
					if d > best_dot:
						best_dot = d
						best = c
		return best
	for n in get_tree().get_nodes_in_group(FountainWater.GROUP):
		var f := n as FountainWater
		if f == null or not f.is_flowing() or not f.is_visible_in_tree():
			continue
		var to := f.global_position - global_position
		to.y = 0.0
		if to.length() <= FountainWater.REFILL_REACH:
			return f.global_position
	return null


## 물뿌리개를 들고 있고 덜 찼는데 곁에 물이 있으면 그곳(_water_near), 아니면 null. "물 채우기" 안내에 쓴다.
func refill_spot() -> Variant:
	var item := Inventory.selected_item()
	if item == null or item.tool != ItemData.Tool.WATERING_CAN or PlayerState.water >= PlayerState.max_water:
		return null
	return _water_near()


## 물뿌리개가 비었을 때: 지금 있는 곳에서 어디로 가서 채우는지 알려 준다.
func _empty_can_notice() -> void:
	var guide := PathGuide.is_enabled()
	var text := ""
	if grid:
		text = tr("물뿌리개가 비었어요. 바닥 화살표를 따라 연못에 가서 채우세요") if guide else tr("물뿌리개가 비었어요. 연못 가에 서서 물뿌리개를 쓰면 채워져요")
	elif _fountain_flowing():
		text = tr("물뿌리개가 비었어요. 바닥 화살표를 따라 광장 분수에 가서 채우세요") if guide else tr("물뿌리개가 비었어요. 광장 분수 곁에서 물뿌리개를 쓰면 채워져요")
	else:
		text = tr("물뿌리개가 비었어요. 분수가 얼었으니 농장 연못에서 채우세요")
	EventBus.toast.emit(text)


func _fountain_flowing() -> bool:
	for n in get_tree().get_nodes_in_group(FountainWater.GROUP):
		if (n as FountainWater).is_flowing():
			return true
	return false


## 겨눈 칸부터 플레이어에서 멀어지는 방향으로 n칸. 손본 도구가 닿는 칸들.
func reach_cells(cell: Vector2i, n: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = [cell]
	if n <= 1:
		return out
	var step := cell - current_cell()
	step = Vector2i(signi(step.x), signi(step.y))
	if step == Vector2i.ZERO:
		step = Vector2i(roundi(facing.x), roundi(facing.z))
	if step == Vector2i.ZERO:
		return out
	for k in range(1, n):
		out.append(cell + step * k)
	return out


func _plant(item: ItemData, cell: Vector2i) -> void:
	if grid.can_plant(cell, item.crop_id):
		# 씨앗은 바로 줄여서, 동작 중에 칸을 바꿔도 두 번 심어지지 않게 한다.
		grid.plant(cell, item.crop_id)
		Inventory.remove_at(Inventory.selected, 1)
		EventBus.crop_planted.emit(item.crop_id, cell)
		_act(&"sow", -1, func() -> void:
			EventBus.fx_requested.emit(&"dirt", cell)
			AudioDirector.play_sfx("sfx_seed_plant"))
	elif not grid.is_tilled(cell):
		EventBus.toast.emit(tr("괭이로 간 땅에만 심을 수 있어요"))


func _give(id: StringName, count: int) -> bool:
	var left := Inventory.add_item(id, count)
	if left > 0:
		EventBus.toast.emit(tr("가방이 가득 찼어요"))
		return false
	AudioDirector.play_sfx("sfx_item_pickup")
	return true


# ---------------------------------------------------------------- 상호작용

func interact() -> void:
	if playing:
		playing.press()
		return
	if fishing:
		fishing.press()
		return
	if _busy > 0.0:
		return
	if grid:
		var crop_cell: Variant = _harvest_candidate()
		if crop_cell != null:
			_harvest(crop_cell)
			return
		var cell := target_cell
		if grid.debris_at(cell) == &"weed":
			_face_cell(cell)
			_act(&"pull", -1, _apply_tool_action.bind(-1, &"clear", cell, &"weed"))
			return
		if grid.is_dead(cell):
			_face_cell(cell)
			_act(&"pull", -1, _apply_tool_action.bind(-1, &"clear_dead", cell, &""))
			return
	var spot: Variant = refill_spot()
	if spot != null and PlayerState.water <= 0:
		_refill(spot)
		return
	var obj := _interactable_candidate()
	if obj:
		_face_cell(Vector2i(floori(obj.global_position.x), floori(obj.global_position.z)))
		obj.interact(self)
		return
	if spot != null:
		_refill(spot)


## 대상 칸이 다 자란 작물이면 그 칸, 아니면 몸 주변 8칸 중 바라보는 쪽에 가장 가까운 다 자란 작물.
## 터치에서 정확히 칸을 맞추지 않아도 수확되게 한다.
func _harvest_candidate() -> Variant:
	if grid.harvestable(target_cell):
		return target_cell
	var me := current_cell()
	var best: Variant = null
	var best_dot := -2.0
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var c := me + Vector2i(dx, dz)
			if grid.harvestable(c):
				var to := (cell_center(c) - global_position)
				to.y = 0.0
				var d := facing.dot(to.normalized()) if to.length() > 0.01 else 1.0
				if d > best_dot:
					best_dot = d
					best = c
	return best


func _harvest(cell: Vector2i) -> void:
	_face_cell(cell)
	var crop_id: StringName = grid.state(cell)["crop"]
	var crop := ItemDB.crop(crop_id)
	# 가방에 자리가 없으면 수확하지 않는다.
	if not Inventory.can_add(crop.product_id, crop.harvest_count + (1 if crop.extra_chance > 0.0 else 0)):
		EventBus.toast.emit(tr("가방이 가득 찼어요"))
		return
	_act(&"pull", -1, _apply_harvest.bind(cell, crop_id))


func _apply_harvest(cell: Vector2i, crop_id: StringName) -> void:
	var got := grid.harvest(cell)
	if got.is_empty():
		return
	Inventory.add_item(got["id"], got["count"])
	if _rig:
		var item := ItemDB.item(got["id"])
		_rig.pop_item(item.icon if item else null)
	EventBus.crop_harvested.emit(crop_id, cell)
	EventBus.fx_requested.emit(&"leaf", cell)
	AudioDirector.play_sfx("sfx_harvest_pop")
	Platform.buzz(0.35, 18)


func _interactable_candidate() -> Interactable:
	var best: Interactable = null
	var best_score := INF
	for node in get_tree().get_nodes_in_group(Interactable.GROUP):
		var obj := node as Interactable
		if obj == null or not obj.is_visible_in_tree():
			continue
		var to := obj.global_position - global_position
		to.y = 0.0
		var dist := to.length()
		if dist > obj.radius + HAND_REACH:
			continue
		# 앞쪽에 있는 물체를 우선한다.
		var score := dist - facing.dot(to.normalized()) * 0.5
		if score < best_score:
			best_score = score
			best = obj
	return best


func _update_prompt() -> void:
	var text := ""
	if playing:
		_prompt = ""
		return
	if grid:
		var crop_cell: Variant = _harvest_candidate()
		if crop_cell != null:
			text = tr("수확")
		elif grid.debris_at(target_cell) == &"weed":
			text = tr("잡초 뽑기")
		elif grid.is_dead(target_cell):
			text = tr("시든 작물 치우기")
	if text.is_empty():
		var spot: Variant = refill_spot()
		# 빈 물뿌리개로 물가에 왔으면 채우기가 먼저(분수 곁에 선 주민보다). 조금이라도 남았으면 주민·물건이 먼저.
		if spot != null and PlayerState.water <= 0:
			text = tr("물 채우기")
		else:
			var obj := _interactable_candidate()
			if obj:
				text = obj.get_prompt(self)
			elif spot != null:
				text = tr("물 채우기")
	if text != _prompt:
		_prompt = text
		EventBus.prompt_changed.emit(text)


func _play(anim_name: StringName, speed_scale: float = 1.0) -> void:
	if _anim == null or not _anim.has_animation(anim_name):
		return
	if _anim.current_animation != anim_name:
		_anim.play(anim_name, 0.2)
	_anim.speed_scale = speed_scale
