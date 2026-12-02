extends Control
## 화면 가운데에 뜨는 창: 확인 창, 씨앗 상점, 하루 정산.
## 창이 열려 있는 동안 게임을 멈추고(get_tree().paused), 이 노드만 계속 돈다.
## 마우스·터치(흉내 낸 마우스)로 버튼을 누를 수 있고, 키보드는 Enter/Esc 로 닫는다.

signal _closed(result: bool)

var _dim: ColorRect
var _open := false


func _ready() -> void:
	add_to_group(&"dialogs")
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim = ColorRect.new()
	_dim.color = Color(0.12, 0.08, 0.05, 0.55)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	add_child(_dim)
	EventBus.open_shop.connect(open_shop)
	EventBus.show_day_summary.connect(show_day_summary)


func is_open() -> bool:
	return _open


## 예/아니오를 묻고 결과를 돌려준다. await dialogs.confirm(...)
func confirm(text: String, ok_text: String = "확인", cancel_text: String = "취소") -> bool:
	var panel := _begin()
	var vbox := _vbox(panel)
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 26)
	vbox.add_child(label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	vbox.add_child(row)
	var ok := _button(ok_text, func() -> void: _closed.emit(true))
	var cancel := _button(cancel_text, func() -> void: _closed.emit(false))
	row.add_child(ok)
	row.add_child(cancel)
	ok.grab_focus()
	var result: bool = await _closed
	_end(panel)
	return result


func open_shop() -> void:
	if _open:
		return
	var panel := _begin()
	var vbox := _vbox(panel)
	var title := Label.new()
	title.text = "씨앗 상점"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	vbox.add_child(title)
	var money := Label.new()
	money.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(money)
	var refresh := func() -> void: money.text = "가진 돈 %d G" % PlayerState.money
	refresh.call()

	for item in ItemDB.shop_items():
		var crop := ItemDB.crop(item.crop_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var swatch := TextureRect.new()
		swatch.texture = item.icon
		swatch.custom_minimum_size = Vector2(44, 44)
		swatch.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		swatch.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(swatch)
		var info := Label.new()
		var days := " · %d일" % crop.total_days() if crop else ""
		info.text = "%s  %d G%s" % [item.display_name, item.buy_price, days]
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.custom_minimum_size.x = 260
		row.add_child(info)
		for n in [1, 5]:
			row.add_child(_button("%d개" % n, _buy.bind(item, n, refresh)))
		vbox.add_child(row)

	var close := _button("닫기", func() -> void: _closed.emit(false))
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(close)
	AudioDirector.play_ui("ui_open")
	await _closed
	AudioDirector.play_ui("ui_close")
	_end(panel)


func _buy(item: ItemData, count: int, refresh: Callable) -> void:
	var price := item.buy_price * count
	if not Inventory.can_add(item.id, count):
		EventBus.toast.emit("가방이 가득 찼습니다")
		AudioDirector.play_ui("ui_error")
		return
	if not PlayerState.spend(price):
		EventBus.toast.emit("돈이 모자랍니다")
		AudioDirector.play_ui("ui_error")
		return
	Inventory.add_item(item.id, count)
	AudioDirector.play_ui("ui_purchase")
	refresh.call()


## 하루 정산 화면. 닫히면 EventBus.day_summary_closed 를 보낸다.
func show_day_summary(summary: Dictionary) -> void:
	var panel := _begin()
	_dim.color = Color(0.06, 0.05, 0.1, 0.92)
	var vbox := _vbox(panel)
	var title := Label.new()
	title.text = "%s 아침" % summary.get("date", "")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	vbox.add_child(title)
	if summary.get("passed_out", false):
		var faint := Label.new()
		faint.text = "너무 늦게까지 깨어 있다가 쓰러졌습니다. 기력이 절반만 찼습니다."
		faint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		faint.custom_minimum_size.x = 420
		faint.add_theme_color_override("font_color", Color(0.7, 0.3, 0.22))
		vbox.add_child(faint)
	var lines: Array = summary.get("lines", [])
	if lines.is_empty():
		var none := Label.new()
		none.text = "어제는 출하한 물건이 없습니다."
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(none)
	else:
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 40)
		for line: Dictionary in lines:
			var l := Label.new()
			l.text = "%s × %d" % [line["name"], line["count"]]
			grid.add_child(l)
			var r := Label.new()
			r.text = "%d G" % line["subtotal"]
			r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			grid.add_child(r)
		vbox.add_child(grid)
		var total := Label.new()
		total.text = "출하 수입  %d G" % summary.get("total", 0)
		total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		total.add_theme_font_size_override("font_size", 26)
		total.add_theme_color_override("font_color", Color(0.6, 0.42, 0.12))
		vbox.add_child(total)
	var money := Label.new()
	money.text = "가진 돈 %d G" % summary.get("money", 0)
	money.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(money)
	var go := _button("하루 시작", func() -> void: _closed.emit(true))
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(go)
	go.grab_focus()
	if not summary.get("lines", []).is_empty():
		AudioDirector.play_ui("ui_coins")
	await _closed
	_end(panel)
	_dim.color = Color(0.12, 0.08, 0.05, 0.55)
	EventBus.day_summary_closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed(&"menu"):
		_closed.emit(false)
		get_viewport().set_input_as_handled()


func _begin() -> PanelContainer:
	_open = true
	get_tree().paused = true
	EventBus.prompt_changed.emit("")
	_dim.visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	return panel


func _end(panel: Control) -> void:
	panel.queue_free()
	_dim.visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_open = false
	get_tree().paused = false


func _vbox(panel: PanelContainer) -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	vbox.custom_minimum_size.x = 440
	panel.add_child(vbox)
	return vbox


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(110, 52)
	b.pressed.connect(_on_button.bind(on_press))
	return b


func _on_button(on_press: Callable) -> void:
	AudioDirector.play_ui("ui_click")
	on_press.call()
