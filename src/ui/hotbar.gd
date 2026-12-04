class_name Hotbar
extends PanelContainer
## 아래 가운데 핫바: 크라프트지 띠 한 장에 가방 앞 8칸. 칸 사이는 먹 점선,
## 고른 칸은 빨간 색연필로 동그라미를 친다. 칸을 바꾸면 그 위에 이름 쪽지가 잠깐 뜬다.

const SLOT := Vector2(62, 62)
const NAME_SECONDS := 1.6

var _row: HBoxContainer
var _slots: Array[Control] = []
var _overlay: _Marks
var _name_slip: PanelContainer
var _name_label: Label
var _name_tween: Tween
var _last_selected := -1


func _ready() -> void:
	theme_type_variation = &"StripPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 6)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)
	for i in Inventory.HOTBAR_SIZE:
		_slots.append(_make_slot(i))
	_overlay = _Marks.new()
	_overlay.bar = self
	add_child(_overlay)

	_name_slip = PanelContainer.new()
	_name_slip.theme_type_variation = &"SlipPanel"
	_name_slip.top_level = true
	_name_slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_slip.modulate.a = 0.0
	_name_label = Look.hand("", Look.SIZE_M)
	_name_slip.add_child(_name_label)
	add_child(_name_slip)

	Inventory.changed.connect(refresh)
	PlayerState.water_changed.connect(func(_c: int, _m: int) -> void: refresh())
	EventBus.input_mode_changed.connect(func(_t: bool) -> void: refresh())
	resized.connect(_place_name.call_deferred)
	refresh()


func _make_slot(i: int) -> Control:
	var slot := Control.new()
	slot.custom_minimum_size = SLOT
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	slot.gui_input.connect(_on_slot_input.bind(i))
	_row.add_child(slot)

	var picture := TextureRect.new()
	picture.name = "Picture"
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.position = Vector2(7, 5)
	picture.size = SLOT - Vector2(14, 14)
	slot.add_child(picture)

	# 그림이 없는 물건은 색 조각으로 보여 준다.
	var swatch := Panel.new()
	swatch.name = "Swatch"
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.position = Vector2(16, 14)
	swatch.size = Vector2(30, 30)
	slot.add_child(swatch)

	var count := Look.hand("", Look.SIZE_M)
	count.name = "Count"
	count.add_theme_color_override("font_outline_color", Look.KRAFT)
	count.add_theme_constant_override("outline_size", 6)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.position = Vector2(0, SLOT.y - 26)
	count.size = Vector2(SLOT.x - 3, 22)
	slot.add_child(count)

	var key := Look.hand(str(i + 1), 13, Color(Look.INK, 0.55))
	key.name = "Key"
	key.position = Vector2(3, -2)
	slot.add_child(key)
	return slot


func _on_slot_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Inventory.select(index)
		AudioDirector.play_ui("ui_hotbar_select")
		accept_event()


func refresh() -> void:
	for i in _slots.size():
		var slot := _slots[i]
		var item := Inventory.item_at(i)
		var picture: TextureRect = slot.get_node("Picture")
		var swatch: Panel = slot.get_node("Swatch")
		var count: Label = slot.get_node("Count")
		(slot.get_node("Key") as Label).visible = not Platform.is_touch
		picture.texture = item.icon if item else null
		picture.visible = item != null and item.icon != null
		swatch.visible = item != null and item.icon == null
		count.add_theme_color_override("font_color", Look.INK)
		if item == null:
			count.text = ""
			continue
		if swatch.visible:
			var sb := StyleBoxFlat.new()
			sb.bg_color = item.color
			sb.set_corner_radius_all(15 if item.kind == ItemData.Kind.SEED else 5)
			sb.set_border_width_all(2)
			sb.border_color = Look.INK
			swatch.add_theme_stylebox_override("panel", sb)
		if item.tool == ItemData.Tool.WATERING_CAN:
			count.text = str(PlayerState.water)
			# 비었으면 붉게: 채워야 한다는 표시
			if PlayerState.water <= 0:
				count.add_theme_color_override("font_color", Look.SEAL)
		elif item.is_stackable():
			count.text = str(Inventory.count_at(i))
		else:
			count.text = ""
	_overlay.queue_redraw()
	if Inventory.selected != _last_selected:
		var first := _last_selected == -1
		_last_selected = Inventory.selected
		if not first:
			_show_name()


## 고른 칸 위에 물건 이름 쪽지를 잠깐 띄운다.
func _show_name() -> void:
	var item := Inventory.item_at(Inventory.selected)
	if _name_tween:
		_name_tween.kill()
	if item == null:
		_name_slip.modulate.a = 0.0
		return
	_name_label.text = tr(item.display_name)
	_name_slip.reset_size()
	_place_name()
	_name_slip.modulate.a = 1.0
	_name_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_name_tween.tween_interval(NAME_SECONDS)
	_name_tween.tween_property(_name_slip, "modulate:a", 0.0, 0.3)


func _place_name() -> void:
	if _slots.is_empty() or not is_inside_tree():
		return
	var slot := _slots[clampi(Inventory.selected, 0, _slots.size() - 1)]
	var r := slot.get_global_rect()
	_name_slip.global_position = Vector2(r.get_center().x - _name_slip.size.x * 0.5, global_position.y - _name_slip.size.y - 8.0)


func slot_rect(i: int) -> Rect2:
	var s := _slots[i]
	return Rect2(s.position + _row.position, s.size)


## 칸 사이 점선과 고른 칸 동그라미.
class _Marks:
	extends Control

	var bar: Hotbar

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if bar == null:
			return
		var n := Inventory.HOTBAR_SIZE
		for i in n - 1:
			var a := bar.slot_rect(i)
			var x := a.end.x + 3.0 - position.x
			var y := a.position.y + 6.0 - position.y
			while y < a.end.y - 6.0 - position.y:
				draw_line(Vector2(x, y), Vector2(x, y + 4.0), Color(Look.INK, 0.45), 1.5)
				y += 8.0
		var r := bar.slot_rect(clampi(Inventory.selected, 0, n - 1))
		r.position -= position
		_pencil_ring(r.grow(3.0))

	## 손으로 친 동그라미: 한 바퀴 조금 넘게, 반지름이 살짝 흔들린다.
	func _pencil_ring(r: Rect2) -> void:
		var c := r.get_center()
		var pts := PackedVector2Array()
		var turns := 1.12
		var steps := 48
		for i in steps + 1:
			var t := float(i) / steps
			var a := -2.2 + TAU * turns * t
			var wob := 1.0 + 0.05 * sin(a * 3.0 + 1.3) - 0.04 * t
			pts.append(c + Vector2(cos(a) * r.size.x * 0.5, sin(a) * r.size.y * 0.5) * wob)
		draw_polyline(pts, Look.SEAL, 3.0, true)
