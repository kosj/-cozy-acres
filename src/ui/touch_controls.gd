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

## 버튼은 밝은 크라프트 패(먹 테두리, 아래로 밀린 먹 그림자). 누르면 그림자만큼 내려간다.
const TOKEN_FILL := Color(0.902, 0.816, 0.659, 0.94)
const TOKEN_PRESSED := Color(0.85, 0.75, 0.58, 0.96)
const PRESS_DEPTH := 4.0
const LABEL_SIZE := 24

var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick_vec := Vector2.ZERO
## 손가락 번호 -> 누르고 있는 액션
var _button_fingers: Dictionary = {}
var _buttons: Array[Dictionary] = []
var _interact_label := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = Platform.is_touch
	EventBus.input_mode_changed.connect(_on_input_mode_changed)
	EventBus.prompt_changed.connect(_on_prompt_changed)
	resized.connect(_layout)
	_interact_label = tr("행동")
	_layout()


func _on_input_mode_changed(is_touch: bool) -> void:
	# 터치에서 다른 입력으로 넘어갈 때만 누르고 있던 것을 뗀다(패드↔키보드 전환 때 떼면 패드 스틱 입력이 지워진다).
	if visible and not is_touch:
		_release_all()
	visible = is_touch


## 버튼 안에 들어갈 짧은 이름(한국어 원문 → 짧은 원문). 안내 글은 번역되어 오므로 번역끼리 맞춰 본다.
const SHORT_LABELS := {"출하 상자": "넣기", "씨앗 상점": "상점", "잡초 뽑기": "뽑기", "시든 작물 치우기": "치우기", "선물하기": "선물", "물 채우기": "채우기"}


## "행동" 버튼 글자를 지금 할 수 있는 일로 바꾼다(예: 수확, 출하).
func _on_prompt_changed(text: String) -> void:
	_interact_label = tr("행동") if text.is_empty() else _short(text)
	_layout()


func _short(text: String) -> String:
	for k: String in SHORT_LABELS:
		if text == tr(k):
			return tr(SHORT_LABELS[k])
	var font := Look.hand_font(LABEL_SIZE)
	var room := BUTTON_RADIUS * 1.7
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x <= room:
		return text
	var first := text.split(" ", false)[0]
	if font.get_string_size(first, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x <= room:
		return first
	return first.substr(0, 3)


func _layout() -> void:
	var corner := size - Vector2(EDGE_MARGIN, EDGE_MARGIN) - Vector2(BUTTON_RADIUS, BUTTON_RADIUS)
	_buttons = [
		{"action": &"use_tool", "label": tr("사용"), "center": corner},
		{"action": &"interact", "label": _interact_label, "center": corner + Vector2(-BUTTON_RADIUS * 2.5, BUTTON_RADIUS * 0.35)},
		{"action": &"hotbar_next", "label": tr("도구"), "center": corner + Vector2(BUTTON_RADIUS * 0.35, -BUTTON_RADIUS * 2.5)},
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
		alpha = 0.55
	draw_circle(base, STICK_RADIUS, Color(Look.PAGE, 0.22 * alpha))
	_dashed_ring(base, STICK_RADIUS, Color(Look.INK, 0.7 * alpha))
	var knob := base + _stick_vec * STICK_RADIUS
	draw_circle(knob + Vector2(0, 3), KNOB_RADIUS, Color(Look.INK, 0.8 * alpha))
	draw_circle(knob, KNOB_RADIUS, Color(TOKEN_FILL, alpha))
	draw_arc(knob, KNOB_RADIUS, 0.0, TAU, 40, Color(Look.INK, alpha), 2.5, true)

	var font := Look.hand_font(LABEL_SIZE)
	for b in _buttons:
		var pressed: bool = _button_fingers.values().has(b["action"])
		var c: Vector2 = b["center"]
		if pressed:
			c.y += PRESS_DEPTH
		else:
			draw_circle(c + Vector2(0, PRESS_DEPTH), BUTTON_RADIUS, Color(Look.INK, 0.9))
		draw_circle(c, BUTTON_RADIUS, TOKEN_PRESSED if pressed else TOKEN_FILL)
		draw_arc(c, BUTTON_RADIUS, 0.0, TAU, 56, Look.INK, 2.5, true)
		var text: String = b["label"]
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, LABEL_SIZE)
		var pos := c + Vector2(-text_size.x * 0.5, font.get_ascent(LABEL_SIZE) * 0.42)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, Look.INK)


## 조이스틱 자리: 먹 점선 원
func _dashed_ring(c: Vector2, r: float, color: Color) -> void:
	var n := 28
	for i in n:
		var a := TAU * i / n
		draw_arc(c, r, a, a + TAU / n * 0.55, 4, color, 2.5, true)
