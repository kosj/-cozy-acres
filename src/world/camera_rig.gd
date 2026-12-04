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

@onready var _cam: Camera3D = $Camera3D

var _target: Node3D


func _ready() -> void:
	_target = get_node_or_null(target_path) as Node3D
	_cam.fov = fov
	_apply_offset()
	if _target:
		global_position = _target.global_position
	get_tree().root.size_changed.connect(_apply_offset)


func _process(delta: float) -> void:
	if _target:
		var w := 1.0 - exp(-follow_sharpness * delta)
		global_position = global_position.lerp(_follow_point(), w)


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
	rotation = Vector3(0.0, deg_to_rad(yaw_degrees), 0.0)
	_cam.position = Vector3(0.0, sin(pitch) * d, cos(pitch) * d)
	_cam.rotation = Vector3(-pitch, 0.0, 0.0)
