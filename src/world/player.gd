class_name Player
extends CharacterBody3D
## 플레이어 이동과 바라보는 타일 계산.
## 입력은 Platform이 등록한 액션만 쓰므로 키보드·게임패드·가상 조이스틱이 똑같이 동작한다.
## 모델은 glTF 관례대로 +Z를 앞으로 본다고 가정한다.

signal facing_cell_changed(cell: Vector2i)

## 타일 한 칸 = 1m.
const TILE_SIZE := 1.0

@export var walk_speed: float = 3.2
@export var acceleration: float = 32.0
@export var turn_sharpness: float = 14.0
## 앞쪽 타일을 고를 때 몸 중심에서 얼마나 앞을 보는지(m).
@export var reach: float = 0.85

## 마지막으로 움직인 방향(월드, 수평 단위 벡터).
var facing := Vector3.BACK
## 지금 바라보는 타일 좌표(x, z).
var facing_cell := Vector2i(0, 0)

## 걷기 동작이 발 미끄러짐 없이 맞는 이동 속도(m/s). 동작 재생 속도를 여기에 맞춘다.
@export var walk_anim_speed: float = 2.0

## Godot은 glb의 idle_loop, walk_loop 를 반복 동작 idle, walk 로 가져온다.
const ANIM_IDLE := &"idle"
const ANIM_WALK := &"walk"

@onready var _visual: Node3D = $Visual

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _anim: AnimationPlayer


func _ready() -> void:
	_anim = _visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim:
		for anim_name in [ANIM_IDLE, ANIM_WALK]:
			if _anim.has_animation(anim_name):
				_anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
		_play(ANIM_IDLE)
	_update_facing_cell(true)


func _process(_delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed > 0.4:
		_play(ANIM_WALK, clampf(speed / walk_anim_speed, 0.7, 1.8))
	else:
		_play(ANIM_IDLE)


func _play(anim_name: StringName, speed_scale: float = 1.0) -> void:
	if _anim == null or not _anim.has_animation(anim_name):
		return
	if _anim.current_animation != anim_name:
		_anim.play(anim_name, 0.2)
	_anim.speed_scale = speed_scale


func _physics_process(delta: float) -> void:
	var input := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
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
	move_and_slide()

	var target_yaw := atan2(facing.x, facing.z)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, 1.0 - exp(-turn_sharpness * delta))
	_update_facing_cell()


## 바라보는 방향을 동서남북 중 하나로 맞춰 앞 칸을 고른다. 농사 조작이 예측 가능해진다.
func _update_facing_cell(force: bool = false) -> void:
	var dir := Vector3(signf(facing.x), 0.0, 0.0) if absf(facing.x) > absf(facing.z) else Vector3(0.0, 0.0, signf(facing.z))
	var ahead := global_position + dir * reach
	var cell := Vector2i(floori(ahead.x / TILE_SIZE), floori(ahead.z / TILE_SIZE))
	if force or cell != facing_cell:
		facing_cell = cell
		facing_cell_changed.emit(cell)


static func cell_center(cell: Vector2i) -> Vector3:
	return Vector3((cell.x + 0.5) * TILE_SIZE, 0.0, (cell.y + 0.5) * TILE_SIZE)
