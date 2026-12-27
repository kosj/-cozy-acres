extends Node3D
## 고정 3/4 시점 카메라. 대상을 부드럽게 따라가고 회전은 하지 않는다.
## yaw_degrees = 0 이면 화면 위쪽이 월드 -Z(북쪽)라 농사 그리드가 화면과 나란하다.
## 45로 바꾸면 대각선 쿼터뷰가 된다. 이동 입력은 카메라 yaw를 따라가므로 코드 수정은 필요 없다.

@export var target_path: NodePath
@export_range(-180.0, 180.0) var yaw_degrees: float = 0.0
@export_range(20.0, 80.0) var pitch_degrees: float = 52.0
@export var distance: float = 14.0
@export var distance_min: float = 9.0
@export var distance_max: float = 20.0
@export var fov: float = 32.0
@export var follow_sharpness: float = 8.0
## 세로 화면에서는 보이는 가로 폭이 좁아지므로 조금 멀리서 본다.
@export var portrait_distance_scale: float = 1.35

## 하늘을 올려다볼 때의 눈높이·뒤로 물러난 거리·올려다보는 각도·시야각
const LOOK_UP_HEIGHT := 2.0
const LOOK_UP_BACK := 9.5
const LOOK_UP_DEGREES := 10.0
const LOOK_UP_FOV := 52.0

@onready var _cam: Camera3D = $Camera3D

var _target: Node3D
## 축제 놀이가 정한 볼 자리(null 이면 대상을 따라간다)
var _focus: Variant = null
## 0 = 평소 내려다보기, 1 = 사람 눈높이에서 하늘을 올려다보기(별빛 축제)
var _lift := 0.0
var _lift_to := 0.0
## 놀이 무대가 화면 너비에 다 들어오도록 비출 폭(m)과, 거기까지 물러난 정도(0~1)
var _stage_width := 0.0
var _stage := 0.0


func _ready() -> void:
	_target = get_node_or_null(target_path) as Node3D
	_cam.fov = fov
	_apply_offset()
	if _target:
		global_position = _target.global_position
	get_tree().root.size_changed.connect(_apply_offset)


func _process(delta: float) -> void:
	if _focus != null:
		global_position = global_position.lerp(_focus, 1.0 - exp(-follow_sharpness * 0.4 * delta))
	elif _target:
		var w := 1.0 - exp(-follow_sharpness * delta)
		global_position = global_position.lerp(_follow_point(), w)
	var stage_to := 1.0 if _focus != null else 0.0
	if not is_equal_approx(_lift, _lift_to) or not is_equal_approx(_stage, stage_to):
		_lift = move_toward(_lift, _lift_to, delta / 2.4)
		_stage = move_toward(_stage, stage_to, delta / 0.9)
		_apply_offset()


## 그 자리를 비춘다(release 할 때까지 대상을 따라가지 않는다). width: 화면 너비에 꼭 들어와야 하는 폭(m).
## 세로 화면은 좁아서 그만큼 뒤로 물러난다.
func look_at_point(p: Vector3, width: float = 0.0) -> void:
	_focus = p
	if width > 0.0:
		_stage_width = width


## 그 자리 뒤에서 하늘을 올려다본다.
func look_up_from(p: Vector3) -> void:
	_focus = p
	_lift_to = 1.0


func release() -> void:
	_focus = null
	_lift_to = 0.0


## 플레이어는 물리 사이를 이은 화면 자리를 따라간다(걸을 때 덜컥거리지 않게).
func _follow_point() -> Vector3:
	return _target.call("view_position") if _target.has_method("view_position") else _target.global_position


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(-1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(1.0)
	elif event is InputEventMagnifyGesture:
		_zoom((1.0 - event.factor) * 10.0)


func _zoom(steps: float) -> void:
	distance = clampf(distance + steps, distance_min, distance_max)
	_apply_offset()


func _apply_offset() -> void:
	var pitch := deg_to_rad(pitch_degrees)
	var d := distance
	if Platform.is_portrait():
		d *= portrait_distance_scale
	if _stage > 0.0:
		var view := get_viewport().get_visible_rect().size
		var fit := _stage_width / (2.0 * tan(deg_to_rad(fov) * 0.5) * view.x / maxf(view.y, 1.0))
		d = lerpf(d, maxf(d, fit), smoothstep(0.0, 1.0, _stage))
	rotation = Vector3(0.0, deg_to_rad(yaw_degrees), 0.0)
	var u := smoothstep(0.0, 1.0, _lift)
	_cam.position = Vector3(0.0, sin(pitch) * d, cos(pitch) * d).lerp(Vector3(0.0, LOOK_UP_HEIGHT, LOOK_UP_BACK), u)
	_cam.rotation = Vector3(lerpf(-pitch, deg_to_rad(LOOK_UP_DEGREES), u), 0.0, 0.0)
	_cam.fov = lerpf(fov, LOOK_UP_FOV, u)
