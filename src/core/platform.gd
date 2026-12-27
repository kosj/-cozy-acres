extends Node
## 입력 액션 등록과 입력 방식(터치/키보드) 판별.
## 키보드·마우스·게임패드·터치가 모두 같은 액션 이름을 쓰게 해서,
## 게임 로직은 입력 장치를 몰라도 되게 한다.

## 현재 터치 입력을 쓰고 있는지. 마지막으로 들어온 입력 종류로 바뀐다.
var is_touch: bool = false
## 마지막 입력이 게임패드였는지(안내 글·버튼 그림을 패드 단추로 보여 준다).
var is_pad: bool = false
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
	&"hotbar_prev": [KEY_Q],
	&"notebook": [KEY_N],
	&"bag": [KEY_I, KEY_B],
	&"journal": [KEY_J],
	&"menu": [KEY_ESCAPE],
}

## 게임패드(엑스박스 배치 기준: A 아래, B 오른쪽, X 왼쪽, Y 위). 창을 닫는 B 는 Godot 기본 ui_cancel 에 들어 있다.
const PAD_BUTTONS := {
	&"use_tool": [JOY_BUTTON_X],
	&"interact": [JOY_BUTTON_A],
	&"hotbar_next": [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_DPAD_RIGHT],
	&"hotbar_prev": [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_DPAD_LEFT],
	&"notebook": [JOY_BUTTON_BACK],
	&"bag": [JOY_BUTTON_Y],
	&"journal": [JOY_BUTTON_DPAD_UP],
	&"menu": [JOY_BUTTON_START],
}


## 가로 화면 기준 해상도. 세로 화면이면 가로·세로를 뒤집어 UI 크기를 유지한다.
const BASE_LANDSCAPE := Vector2i(1280, 720)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	is_mobile_web = OS.has_feature("web_android") or OS.has_feature("web_ios")
	is_touch = is_mobile_web or OS.has_feature("mobile")
	vibration = bool(Settings.read("vibration", true))
	text_size = str(Settings.read("text_size", "auto"))
	_register_actions()
	get_tree().root.size_changed.connect(_update_content_scale)
	_update_content_scale()


func is_portrait() -> bool:
	var s := get_tree().root.size
	return s.y > s.x


## 글자·단추 크기(설정): auto 는 휴대폰처럼 작은 화면에서만 키운다. 컴퓨터에서는 normal 과 같다.
const TEXT_SIZES := ["auto", "normal", "large"]
var text_size := "auto"
## 창들이 다 들어가는 한도에서 가장 크게(짧은 변 562 기준). tests/ui_fit_test 가 이 크기로 모든 창을 본다.
const ZOOM_MAX := 1.28
## 휴대폰 화면의 짧은 변(손가락으로 만지는 크기, CSS px)이 이만큼은 돼야 1280×720 기준 글자가 읽을 만하다.
## 짧은 변 390 인 화면에서 본문 18 이 9.8px 이던 것이 12.5px 이 된다.
const READABLE_SIDE := 500.0


func set_text_size(key: String, remember := true) -> void:
	if not TEXT_SIZES.has(key):
		return
	text_size = key
	if remember:
		Settings.write("text_size", key)
	_update_content_scale()


## 화면을 얼마나 키워 그릴지(1 ~ ZOOM_MAX)
func ui_zoom() -> float:
	match text_size:
		"normal":
			return 1.0
		"large":
			return ZOOM_MAX
	if not is_mobile_web and not OS.has_feature("mobile"):
		return 1.0
	var s := get_tree().root.size
	return zoom_for(minf(s.x, s.y) / maxf(DisplayServer.screen_get_scale(), 1.0))


static func zoom_for(short_side: float) -> float:
	return clampf(READABLE_SIDE / maxf(short_side, 1.0), 1.0, ZOOM_MAX)


## 세로 화면에서 1280x720 기준을 그대로 쓰면 UI가 3분의 1 크기로 작아지므로 기준을 720x1280으로 바꾼다.
## 휴대폰에서는 기준을 더 작게 잡아(ui_zoom) 글자와 단추를 키운다.
func _update_content_scale() -> void:
	var root := get_tree().root
	var base := BASE_LANDSCAPE
	if is_portrait():
		base = Vector2i(BASE_LANDSCAPE.y, BASE_LANDSCAPE.x)
	base = Vector2i(Vector2(base) / ui_zoom())
	if root.content_scale_size != base:
		root.content_scale_size = base


func _register_actions() -> void:
	for action: StringName in KEY_ACTIONS:
		_ensure_action(action)
		for keycode: Key in KEY_ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = keycode
			InputMap.action_add_event(action, ev)
	# 마우스 클릭은 액션에 넣지 않는다. 터치를 흉내 낸 마우스 클릭이 도구를 쓰지 않도록
	# Player가 실제 마우스 클릭만 골라 직접 처리한다.
	for action: StringName in PAD_BUTTONS:
		_ensure_action(action)
		for button: JoyButton in PAD_BUTTONS[action]:
			var jb := InputEventJoypadButton.new()
			jb.button_index = button
			InputMap.action_add_event(action, jb)
	# 창 닫기(B)·고르기(A). Godot 4.7 기본 ui_cancel 에는 Esc 만 있다.
	for pair in [[&"ui_cancel", JOY_BUTTON_B], [&"ui_accept", JOY_BUTTON_A]]:
		var has := false
		for ev in InputMap.action_get_events(pair[0]):
			if ev is InputEventJoypadButton and ev.button_index == pair[1]:
				has = true
		if not has:
			var jb := InputEventJoypadButton.new()
			jb.button_index = pair[1]
			InputMap.action_add_event(pair[0], jb)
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
	# 터치를 흉내 낸 마우스 이벤트로는 입력 방식을 바꾸지 않는다.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var touch_now := is_touch
	var pad_now := is_pad
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		touch_now = true
		pad_now = false
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4):
		touch_now = false
		pad_now = true
	elif event is InputEventKey or event is InputEventMouseButton:
		touch_now = false
		pad_now = false
	elif event is InputEventMouseMotion and not is_mobile_web and event.relative.length() > 2.0:
		touch_now = false
		pad_now = false
	if touch_now != is_touch or pad_now != is_pad:
		is_touch = touch_now
		is_pad = pad_now
		EventBus.input_mode_changed.emit(is_touch)


## 손에 오는 짧은 떨림: 터치는 휴대폰을, 패드는 패드를 떤다. 키보드에서는 아무 일도 없다. 메뉴에서 끌 수 있다.
## strength 0~1, ms 는 길이(천분의 일 초).
func buzz(strength: float, ms: int) -> void:
	if not vibration:
		return
	if is_pad:
		for pad in Input.get_connected_joypads():
			Input.start_joy_vibration(pad, strength, strength * 0.4, ms / 1000.0)
	elif is_touch:
		Input.vibrate_handheld(ms, strength)


## 떨림을 켰는지(설정에 남는다)
var vibration := true:
	set(v):
		if v != vibration:
			vibration = v
			Settings.write("vibration", v)


## 행동 단추 이름(안내 글에 쓴다): 패드면 패드 단추, 아니면 키보드 키.
func button_name(action: StringName) -> String:
	if is_pad:
		return {&"use_tool": "X", &"interact": "A", &"hotbar_next": "RB", &"hotbar_prev": "LB", &"menu": "Start", &"notebook": "Back", &"bag": "Y", &"journal": "↑"}.get(action, "")
	return {&"use_tool": "C", &"interact": "E", &"hotbar_next": "Tab", &"hotbar_prev": "Q", &"menu": "Esc", &"notebook": "N", &"bag": "I", &"journal": "J"}.get(action, "")
