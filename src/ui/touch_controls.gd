extends Control
## 모바일용 가상 조이스틱과 행동 버튼.
## 화면 왼쪽 절반 아무 곳이나 누르면 그 자리에 조이스틱이 생긴다(플로팅 조이스틱).
## 키보드와 같은 입력 액션을 눌러 주므로 게임 로직은 입력 장치를 구분하지 않는다.
## 멀티터치를 직접 처리하려고 Control 입력 대신 _input에서 손가락 번호별로 추적한다.

const STICK_RADIUS := 72.0
const KNOB_RADIUS := 30.0
const BUTTON_RADIUS := 48.0
const EDGE_MARGIN := 36.0
const DEADZONE := 0.15

const COLOR_FILL := Color(1.0, 0.98, 0.92, 0.28)
const COLOR_LINE := Color(1.0, 0.98, 0.92, 0.75)
const COLOR_PRESSED := Color(1.0, 0.9, 0.6, 0.55)
const COLOR_TEXT := Color(0.25, 0.18, 0.1, 0.95)

var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick_vec := Vector2.ZERO
## 손가락 번호 -> 누르고 있는 액션
var _button_fingers: Dictionary = {}
var _buttons: Array[Dictionary] = []
var _interact_label := "행동"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = Platform.is_touch
	EventBus.input_mode_changed.connect(_on_input_mode_changed)
	EventBus.prompt_changed.connect(_on_prompt_changed)
	resized.connect(_layout)
	_layout()


func _on_input_mode_changed(is_touch: bool) -> void:
	visible = is_touch
	if not is_touch:
		_release_all()


## 버튼 안에 들어갈 짧은 이름. 없으면 앞 세 글자.
const SHORT_LABELS := {"출하 상자": "출하", "씨앗 상점": "상점", "잡초 뽑기": "뽑기", "시든 작물 치우기": "치우기", "선물하기": "선물"}


## "행동" 버튼 글자를 지금 할 수 있는 일로 바꾼다(예: 수확, 출하).
func _on_prompt_changed(text: String) -> void:
	if text.is_empty():
		_interact_label = "행동"
	else:
		_interact_label = SHORT_LABELS.get(text, text.substr(0, 3))
	_layout()


func _layout() -> void:
	var corner := size - Vector2(EDGE_MARGIN, EDGE_MARGIN) - Vector2(BUTTON_RADIUS, BUTTON_RADIUS)
	_buttons = [
		{"action": &"use_tool", "label": "사용", "center": corner},
		{"action": &"interact", "label": _interact_label, "center": corner + Vector2(-BUTTON_RADIUS * 2.5, BUTTON_RADIUS * 0.35)},
		{"action": &"hotbar_next", "label": "도구", "center": corner + Vector2(BUTTON_RADIUS * 0.35, -BUTTON_RADIUS * 2.5)},
	]
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_on_press(touch)
		else:
			_on_release(touch)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _stick_finger:
			var offset := drag.position - _stick_origin
			# 손가락이 반경 밖으로 나가면 조이스틱 중심이 따라온다.
			if offset.length() > STICK_RADIUS:
				_stick_origin += offset - offset.limit_length(STICK_RADIUS)
			_set_stick((drag.position - _stick_origin) / STICK_RADIUS)
			get_viewport().set_input_as_handled()


func _on_press(touch: InputEventScreenTouch) -> void:
	for b in _buttons:
		if touch.position.distance_to(b["center"]) <= BUTTON_RADIUS * 1.15:
			_button_fingers[touch.index] = b["action"]
			Input.action_press(b["action"])
			get_viewport().set_input_as_handled()
			queue_redraw()
			return
	if _stick_finger == -1 and touch.position.x < size.x * 0.5:
		_stick_finger = touch.index
		_stick_origin = touch.position
		_set_stick(Vector2.ZERO)
		get_viewport().set_input_as_handled()


func _on_release(touch: InputEventScreenTouch) -> void:
	if _button_fingers.has(touch.index):
		Input.action_release(_button_fingers[touch.index])
		_button_fingers.erase(touch.index)
		get_viewport().set_input_as_handled()
		queue_redraw()
	elif touch.index == _stick_finger:
		_stick_finger = -1
		_set_stick(Vector2.ZERO)
		get_viewport().set_input_as_handled()


func _set_stick(v: Vector2) -> void:
	_stick_vec = v.limit_length(1.0)
	_apply_axis(&"move_left", &"move_right", _stick_vec.x)
	_apply_axis(&"move_up", &"move_down", _stick_vec.y)
	queue_redraw()


func _apply_axis(negative: StringName, positive: StringName, value: float) -> void:
	if value < -DEADZONE:
		Input.action_press(negative, -value)
	else:
		Input.action_release(negative)
	if value > DEADZONE:
		Input.action_press(positive, value)
	else:
		Input.action_release(positive)


func _release_all() -> void:
	for action: StringName in _button_fingers.values():
		Input.action_release(action)
	_button_fingers.clear()
	_stick_finger = -1
	_set_stick(Vector2.ZERO)


func _notification(what: int) -> void:
	# 앱이 백그라운드로 가거나 창이 열려 게임이 멈추면 손가락을 뗀 이벤트가 오지 않을 수 있다.
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_PAUSED]:
		_release_all()


func _draw() -> void:
	# 조이스틱: 누르고 있을 때는 그 자리에, 아닐 때는 왼쪽 아래에 흐리게 안내 표시
	var base := _stick_origin
	var alpha := 1.0
	if _stick_finger == -1:
		base = Vector2(EDGE_MARGIN + STICK_RADIUS, size.y - EDGE_MARGIN - STICK_RADIUS)
		alpha = 0.5
	draw_circle(base, STICK_RADIUS, COLOR_FILL * Color(1, 1, 1, alpha))
	draw_arc(base, STICK_RADIUS, 0.0, TAU, 48, COLOR_LINE * Color(1, 1, 1, alpha), 3.0, true)
	draw_circle(base + _stick_vec * STICK_RADIUS, KNOB_RADIUS, COLOR_LINE * Color(1, 1, 1, alpha))

	var font := get_theme_default_font()
	var font_size := 22
	for b in _buttons:
		var pressed: bool = _button_fingers.values().has(b["action"])
		var c: Vector2 = b["center"]
		draw_circle(c, BUTTON_RADIUS, COLOR_PRESSED if pressed else COLOR_FILL)
		draw_arc(c, BUTTON_RADIUS, 0.0, TAU, 48, COLOR_LINE, 3.0, true)
		var text: String = b["label"]
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
		var pos := c + Vector2(-text_size.x * 0.5, font.get_ascent(font_size) * 0.5 - 2.0)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, COLOR_TEXT)
