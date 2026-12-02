extends Control
## 화면 정보: 오른쪽 위 날짜·시각·돈·기력, 아래 가운데 핫바(가방 앞 8칸), 상호작용 안내, 알림.
## 핫바 칸은 마우스로 누르거나 손가락으로 탭해서 고를 수 있다.

const SLOT_SIZE := Vector2(70, 70)
const ICON_SIZE := Vector2(30, 30)
const PICTURE_SIZE := Vector2(44, 44)
const TOAST_SECONDS := 2.4

@onready var _date: Label = %Date
@onready var _time: Label = %Time
@onready var _money: Label = %Money
@onready var _energy: ProgressBar = %Energy
@onready var _hotbar: HBoxContainer = %Hotbar
@onready var _prompt: Label = %Prompt
@onready var _toast: Label = %Toast

var _slots: Array[PanelContainer] = []
var _style_normal := StyleBoxFlat.new()
var _style_selected := StyleBoxFlat.new()
var _toast_tween: Tween
var _energy_fill: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_styles()
	_build_hotbar()
	_energy_fill = (_energy.get_theme_stylebox("fill") as StyleBoxFlat).duplicate()
	_energy.add_theme_stylebox_override("fill", _energy_fill)

	EventBus.time_changed.connect(func(_m: int) -> void: _time.text = GameClock.format_time())
	EventBus.day_started.connect(func(_d: int) -> void: _refresh_date())
	World.weather_changed.connect(func(_w: StringName) -> void: _refresh_date())
	EventBus.money_changed.connect(func(total: int) -> void: _money.text = "%d G" % total)
	EventBus.prompt_changed.connect(_on_prompt_changed)
	EventBus.toast.connect(_show_toast)
	EventBus.input_mode_changed.connect(func(_t: bool) -> void: _layout_hotbar())
	PlayerState.energy_changed.connect(_on_energy_changed)
	PlayerState.water_changed.connect(func(_c: int, _m: int) -> void: _refresh_hotbar())
	Inventory.changed.connect(_refresh_hotbar)
	resized.connect(_layout_hotbar)

	_refresh_date()
	_time.text = GameClock.format_time()
	_money.text = "%d G" % PlayerState.money
	_on_energy_changed(PlayerState.energy, PlayerState.max_energy)
	_on_prompt_changed("")
	_toast.modulate.a = 0.0
	_layout_hotbar()
	_refresh_hotbar()
	_build_menu_button()
	# 처음 며칠 "할 일" 안내 카드(주민 버튼 아래)
	add_child(Tutorial.new())


func _process(_delta: float) -> void:
	# 터치 "도구" 버튼은 액션 상태만 바꾸므로 여기서 눌림을 확인한다.
	if Input.is_action_just_pressed(&"hotbar_next"):
		Inventory.select_next()
		AudioDirector.play_ui("ui_hotbar_select")


func _unhandled_input(event: InputEvent) -> void:
	for i in Inventory.HOTBAR_SIZE:
		if i < 4 and event.is_action_pressed(StringName("hotbar_%d" % (i + 1))):
			Inventory.select(i)
			AudioDirector.play_ui("ui_hotbar_select")
			return
	# 5~8번 칸은 숫자 키 5~8로 고른다.
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode
		if k >= KEY_5 and k <= KEY_8:
			Inventory.select(k - KEY_1)
			AudioDirector.play_ui("ui_hotbar_select")
	# 마우스 휠로 칸을 넘기지 않는다(카메라 확대에 쓴다).


## 왼쪽 위 "주민" 버튼: 마을 사람 호감도 목록을 연다.
func _build_menu_button() -> void:
	var b := Button.new()
	b.text = "주민"
	b.custom_minimum_size = Vector2(96, 56)
	b.position = Vector2(20, 20)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		var dialogs := get_tree().get_first_node_in_group(&"dialogs")
		if dialogs and GameClock.running:
			dialogs.call("open_social"))
	add_child(b)


func _refresh_date() -> void:
	_date.text = "%s (%s) · %s" % [GameClock.format_date(), World.weekday(), World.weather_name()]


func _on_energy_changed(current: int, maximum: int) -> void:
	_energy.max_value = maximum
	_energy.value = current
	var ratio := float(current) / float(maximum)
	_energy_fill.bg_color = Color(0.86, 0.36, 0.28) if ratio < 0.2 else (Color(0.92, 0.72, 0.26) if ratio < 0.5 else Color(0.48, 0.72, 0.3))


func _on_prompt_changed(text: String) -> void:
	if text.is_empty():
		_prompt.visible = false
		return
	_prompt.visible = true
	var how := "행동 버튼" if Platform.is_touch else "E / 오른쪽 클릭"
	_prompt.text = "%s: %s" % [how, text]


func _show_toast(text: String) -> void:
	if _toast_tween:
		_toast_tween.kill()
	if text.is_empty():
		_toast.modulate.a = 0.0
		return
	_toast.text = text
	_toast.modulate.a = 1.0
	# 창이 열려 게임이 멈춰 있어도 알림은 사라져야 한다.
	_toast_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_toast_tween.tween_interval(TOAST_SECONDS)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)


## 세로 화면 + 터치일 때는 핫바가 조이스틱·버튼과 겹치므로 그 위로 올린다.
func _layout_hotbar() -> void:
	var lift := 0.0
	if Platform.is_touch and Platform.is_portrait():
		lift = 270.0
	_hotbar.offset_top = -96.0 - lift
	_hotbar.offset_bottom = -20.0 - lift
	_prompt.offset_top = _hotbar.offset_top - 56.0
	_prompt.offset_bottom = _hotbar.offset_top - 12.0


func _build_styles() -> void:
	for s in [_style_normal, _style_selected]:
		s.bg_color = Color(0.98, 0.94, 0.85, 0.9)
		s.set_corner_radius_all(12)
		s.set_border_width_all(3)
		s.content_margin_left = 4
		s.content_margin_right = 4
		s.content_margin_top = 4
		s.content_margin_bottom = 4
	_style_normal.border_color = Color(0.55, 0.42, 0.3, 0.9)
	_style_selected.border_color = Color(0.95, 0.62, 0.2, 1.0)
	_style_selected.set_border_width_all(5)
	_style_selected.bg_color = Color(1.0, 0.97, 0.88, 0.95)


func _build_hotbar() -> void:
	for i in Inventory.HOTBAR_SIZE:
		var slot := PanelContainer.new()
		slot.custom_minimum_size = SLOT_SIZE
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		slot.gui_input.connect(_on_slot_input.bind(i))

		var box := Control.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(box)

		var icon := Panel.new()
		icon.name = "Icon"
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.custom_minimum_size = ICON_SIZE
		icon.size = ICON_SIZE
		icon.position = Vector2((SLOT_SIZE.x - 8 - ICON_SIZE.x) * 0.5, 6)
		box.add_child(icon)

		var picture := TextureRect.new()
		picture.name = "Picture"
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.size = PICTURE_SIZE
		picture.position = Vector2((SLOT_SIZE.x - 8 - PICTURE_SIZE.x) * 0.5, 0)
		box.add_child(picture)

		var name_label := Label.new()
		name_label.name = "Name"
		name_label.add_theme_font_size_override("font_size", 12)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.position = Vector2(0, 44)
		name_label.size = Vector2(SLOT_SIZE.x - 8, 20)
		name_label.clip_text = true
		box.add_child(name_label)

		var count := Label.new()
		count.name = "Count"
		count.add_theme_font_size_override("font_size", 14)
		count.add_theme_color_override("font_color", Color(0.25, 0.18, 0.1))
		count.add_theme_color_override("font_outline_color", Color(1, 0.98, 0.92))
		count.add_theme_constant_override("outline_size", 4)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.position = Vector2(0, 26)
		count.size = Vector2(SLOT_SIZE.x - 10, 18)
		box.add_child(count)

		var key := Label.new()
		key.text = str(i + 1)
		key.add_theme_font_size_override("font_size", 11)
		key.add_theme_color_override("font_color", Color(0.45, 0.35, 0.25, 0.7))
		key.position = Vector2(2, 0)
		box.add_child(key)

		_hotbar.add_child(slot)
		_slots.append(slot)


func _on_slot_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Inventory.select(index)
		AudioDirector.play_ui("ui_hotbar_select")
		accept_event()


func _refresh_hotbar() -> void:
	for i in _slots.size():
		var slot := _slots[i]
		slot.add_theme_stylebox_override("panel", _style_selected if i == Inventory.selected else _style_normal)
		var item := Inventory.item_at(i)
		var icon: Panel = slot.find_child("Icon", true, false)
		var picture: TextureRect = slot.find_child("Picture", true, false)
		var name_label: Label = slot.find_child("Name", true, false)
		var count: Label = slot.find_child("Count", true, false)
		# 아이콘 그림이 있으면 그림을, 없으면 색 칸을 보여 준다.
		picture.texture = item.icon if item else null
		picture.visible = item != null and item.icon != null
		icon.visible = item != null and item.icon == null
		if item == null:
			name_label.text = ""
			count.text = ""
			continue
		var sb := StyleBoxFlat.new()
		sb.bg_color = item.color
		sb.set_corner_radius_all(15 if item.kind == ItemData.Kind.SEED else 6)
		sb.set_border_width_all(2)
		sb.border_color = item.color.darkened(0.35)
		icon.add_theme_stylebox_override("panel", sb)
		name_label.text = item.display_name
		if item.tool == ItemData.Tool.WATERING_CAN:
			count.text = str(PlayerState.water)
		elif item.is_stackable():
			count.text = str(Inventory.count_at(i))
		else:
			count.text = ""
