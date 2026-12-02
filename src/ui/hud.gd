extends Control
## 화면 정보: 오른쪽 위 날짜·시각·돈, 아래 가운데 핫바.
## 핫바 칸 내용은 M1에서 인벤토리와 연결한다. 지금은 도구 이름만 보여 준다.

const SLOT_SIZE := Vector2(76, 76)
const TOOLS := ["괭이", "물뿌리개", "도끼", "곡괭이"]

@onready var _date: Label = %Date
@onready var _time: Label = %Time
@onready var _money: Label = %Money
@onready var _hotbar: HBoxContainer = %Hotbar

var selected := 0
var _slots: Array[Panel] = []
var _style_normal := StyleBoxFlat.new()
var _style_selected := StyleBoxFlat.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_styles()
	_build_hotbar()
	EventBus.time_changed.connect(_on_time_changed)
	EventBus.day_started.connect(func(_d: int) -> void: _refresh_date())
	EventBus.money_changed.connect(func(total: int) -> void: _money.text = "%d G" % total)
	_refresh_date()
	_on_time_changed(GameClock.minutes)
	EventBus.input_mode_changed.connect(func(_t: bool) -> void: _layout_hotbar())
	resized.connect(_layout_hotbar)
	_layout_hotbar()


## 세로 화면 + 터치일 때는 핫바가 조이스틱·버튼과 겹치므로 그 위로 올린다.
func _layout_hotbar() -> void:
	var lift := 0.0
	if Platform.is_touch and Platform.is_portrait():
		lift = 200.0
	_hotbar.offset_top = -100.0 - lift
	_hotbar.offset_bottom = -24.0 - lift


func _unhandled_input(event: InputEvent) -> void:
	for i in TOOLS.size():
		if event.is_action_pressed(StringName("hotbar_%d" % (i + 1))):
			_select(i)
			return
	if event.is_action_pressed(&"hotbar_next"):
		_select((selected + 1) % TOOLS.size())


func _select(index: int) -> void:
	selected = index
	for i in _slots.size():
		_slots[i].add_theme_stylebox_override("panel", _style_selected if i == index else _style_normal)
	EventBus.hotbar_selected.emit(index)
	AudioDirector.play_ui("ui_hotbar_select")


func _on_time_changed(_minutes: int) -> void:
	_time.text = GameClock.format_time()


func _refresh_date() -> void:
	_date.text = GameClock.format_date()


func _build_styles() -> void:
	for s in [_style_normal, _style_selected]:
		s.bg_color = Color(0.98, 0.94, 0.85, 0.88)
		s.set_corner_radius_all(12)
		s.set_border_width_all(3)
	_style_normal.border_color = Color(0.55, 0.42, 0.3, 0.9)
	_style_selected.border_color = Color(0.95, 0.62, 0.2, 1.0)
	_style_selected.set_border_width_all(5)


func _build_hotbar() -> void:
	for i in TOOLS.size():
		var slot := Panel.new()
		slot.custom_minimum_size = SLOT_SIZE
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := Label.new()
		label.text = TOOLS[i]
		label.add_theme_font_size_override("font_size", 16)
		label.add_theme_color_override("font_color", Color(0.3, 0.22, 0.14))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		slot.add_child(label)
		var key := Label.new()
		key.text = str(i + 1)
		key.add_theme_font_size_override("font_size", 13)
		key.add_theme_color_override("font_color", Color(0.45, 0.35, 0.25, 0.8))
		key.position = Vector2(8, 4)
		slot.add_child(key)
		_hotbar.add_child(slot)
		_slots.append(slot)
	_select(0)
