class_name ToastStack
extends VBoxContainer
## 알림 쪽지 묶음. 새 알림이 와도 앞 알림을 덮지 않고 아래로 쌓인다(최대 MAX_SHOWN 장, 넘치면 가장 오래된 것부터 걷는다).
## 긴 글은 max_width 에서 줄을 바꾸고, 글이 길수록 오래 떠 있다. 같은 글이 또 오면 새로 쌓지 않고 그 쪽지를 한 번 튕긴다.
## 자리는 Hud 가 잡는다(_place_toast).

## 쪽지가 생기거나 사라져 크기가 달라졌다. Hud 가 자리를 다시 잡는다.
signal reshaped

const MAX_SHOWN := 3
## 떠 있는 시간(초): 기본 + 글자마다. 두 줄짜리 안내도 다 읽을 수 있게.
const BASE_SECONDS := 1.9
const SECONDS_PER_LETTER := 0.045
const MAX_SECONDS := 5.5
const FADE_SECONDS := 0.35

## 쪽지 한 장의 최대 너비
var max_width := 460.0:
	set(v):
		if is_equal_approx(v, max_width):
			return
		max_width = v
		for slip in _slips():
			_fit(slip)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_BEGIN
	add_theme_constant_override("separation", 6)
	# 창이 열려 게임이 멈춰 있어도 알림은 사라져야 한다.
	process_mode = Node.PROCESS_MODE_ALWAYS


func push(text: String) -> void:
	for slip in _slips():
		if slip.get_meta(&"text") == text:
			slip.set_meta(&"left", _seconds_for(text))
			slip.modulate.a = 1.0
			_pop(slip)
			return
	while _slips().size() >= MAX_SHOWN:
		_drop(_slips()[0])
	var slip := PanelContainer.new()
	slip.theme_type_variation = &"SlipPanel"
	slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slip.set_meta(&"text", text)
	slip.set_meta(&"left", _seconds_for(text))
	var label := Look.body(text, Look.SIZE_M)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slip.add_child(label)
	add_child(slip)
	_fit(slip)
	_pop(slip)
	reshaped.emit()


func clear() -> void:
	for slip in _slips():
		_drop(slip)
	reshaped.emit()


func is_showing() -> bool:
	return not _slips().is_empty()


## 지금 떠 있는 글들(오래된 것부터). 검사에서 읽는다.
func texts() -> PackedStringArray:
	var out := PackedStringArray()
	for slip in _slips():
		out.append(slip.get_meta(&"text"))
	return out


func _process(delta: float) -> void:
	for slip in _slips():
		var left := float(slip.get_meta(&"left")) - delta
		slip.set_meta(&"left", left)
		if left <= 0.0:
			_drop(slip)
			reshaped.emit()
		elif left < FADE_SECONDS:
			slip.modulate.a = left / FADE_SECONDS


func _slips() -> Array[PanelContainer]:
	var out: Array[PanelContainer] = []
	for c in get_children():
		out.append(c as PanelContainer)
	return out


func _drop(slip: Control) -> void:
	remove_child(slip)
	slip.queue_free()


static func _seconds_for(text: String) -> float:
	return minf(BASE_SECONDS + SECONDS_PER_LETTER * text.length(), MAX_SECONDS)


## max_width 를 넘으면 낱말 사이에서 줄을 바꾼다. 마지막 줄에 한 낱말만 남지 않게, 줄 수가 늘지 않는 가장 좁은 폭으로 고르게 나눈다.
func _fit(slip: PanelContainer) -> void:
	var label: Label = slip.get_child(0)
	var text: String = slip.get_meta(&"text")
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var room := maxf(max_width - slip.get_theme_stylebox("panel").get_minimum_size().x, 80.0)
	var wrapped := Look.wrap(text, font, font_size, room)
	var lines := wrapped.count("\n")
	while lines > 0 and room > 120.0:
		var tighter := Look.wrap(text, font, font_size, room - 12.0)
		if tighter.count("\n") > lines:
			break
		wrapped = tighter
		room -= 12.0
	label.text = wrapped


## 살짝 커졌다 제자리로(새로 왔다는 것이 눈에 띄게).
func _pop(slip: Control) -> void:
	slip.pivot_offset = slip.get_combined_minimum_size() * 0.5
	slip.scale = Vector2(0.92, 0.92)
	var tw := slip.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(slip, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
