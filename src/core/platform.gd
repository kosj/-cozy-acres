extends Node
## 입력 액션 등록과 입력 방식(터치/키보드) 판별.
## 키보드·마우스·게임패드·터치가 모두 같은 액션 이름을 쓰게 해서,
## 게임 로직은 입력 장치를 몰라도 되게 한다.

## 현재 터치 입력을 쓰고 있는지. 마지막으로 들어온 입력 종류로 바뀐다.
var is_touch: bool = false
## 웹 빌드가 휴대폰·태블릿 브라우저에서 돌고 있는지.
var is_mobile_web: bool = false

const KEY_ACTIONS := {
	&"move_up": [KEY_W, KEY_UP],
	&"move_down": [KEY_S, KEY_DOWN],
	&"move_left": [KEY_A, KEY_LEFT],
	&"move_right": [KEY_D, KEY_RIGHT],
	&"use_tool": [KEY_C],
	&"interact": [KEY_E, KEY_SPACE],
	&"hotbar_1": [KEY_1],
	&"hotbar_2": [KEY_2],
	&"hotbar_3": [KEY_3],
	&"hotbar_4": [KEY_4],
	&"hotbar_next": [KEY_TAB],
	&"menu": [KEY_ESCAPE],
}

const MOUSE_ACTIONS := {
	&"use_tool": MOUSE_BUTTON_LEFT,
	&"interact": MOUSE_BUTTON_RIGHT,
}

const PAD_BUTTONS := {
	&"use_tool": JOY_BUTTON_X,
	&"interact": JOY_BUTTON_A,
	&"hotbar_next": JOY_BUTTON_RIGHT_SHOULDER,
	&"menu": JOY_BUTTON_START,
}


## 가로 화면 기준 해상도. 세로 화면이면 가로·세로를 뒤집어 UI 크기를 유지한다.
const BASE_LANDSCAPE := Vector2i(1280, 720)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	is_mobile_web = OS.has_feature("web_android") or OS.has_feature("web_ios")
	is_touch = is_mobile_web or OS.has_feature("mobile")
	_register_actions()
	get_tree().root.size_changed.connect(_update_content_scale)
	_update_content_scale()


func is_portrait() -> bool:
	var s := get_tree().root.size
	return s.y > s.x


## 세로 화면에서 1280x720 기준을 그대로 쓰면 UI가 3분의 1 크기로 작아지므로 기준을 720x1280으로 바꾼다.
func _update_content_scale() -> void:
	var root := get_tree().root
	var base := BASE_LANDSCAPE
	if is_portrait():
		base = Vector2i(BASE_LANDSCAPE.y, BASE_LANDSCAPE.x)
	if root.content_scale_size != base:
		root.content_scale_size = base


func _register_actions() -> void:
	for action: StringName in KEY_ACTIONS:
		_ensure_action(action)
		for keycode: Key in KEY_ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = keycode
			InputMap.action_add_event(action, ev)
	for action: StringName in MOUSE_ACTIONS:
		_ensure_action(action)
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_ACTIONS[action]
		InputMap.action_add_event(action, mb)
	for action: StringName in PAD_BUTTONS:
		_ensure_action(action)
		var jb := InputEventJoypadButton.new()
		jb.button_index = PAD_BUTTONS[action]
		InputMap.action_add_event(action, jb)
	_add_axis(&"move_left", JOY_AXIS_LEFT_X, -1.0)
	_add_axis(&"move_right", JOY_AXIS_LEFT_X, 1.0)
	_add_axis(&"move_up", JOY_AXIS_LEFT_Y, -1.0)
	_add_axis(&"move_down", JOY_AXIS_LEFT_Y, 1.0)


func _ensure_action(action: StringName) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)


func _add_axis(action: StringName, axis: JoyAxis, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)


func _input(event: InputEvent) -> void:
	var touch_now := is_touch
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		touch_now = true
	elif event is InputEventKey or event is InputEventJoypadButton:
		touch_now = false
	elif event is InputEventMouseMotion and not is_mobile_web:
		touch_now = false
	if touch_now != is_touch:
		is_touch = touch_now
		EventBus.input_mode_changed.emit(is_touch)
