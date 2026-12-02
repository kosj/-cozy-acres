extends Control
## 화면에 뜨는 창: 확인 창, 상점, 하루 정산(가운데), 마을 사람 대화와 고르기(아래).
## 창이 열려 있는 동안 게임을 멈추고(get_tree().paused), 이 노드만 계속 돈다.
## 마우스·터치(흉내 낸 마우스)로 버튼을 누를 수 있고, 키보드는 Enter/Esc 로 닫는다.

signal _closed(result: bool)
signal _chosen(index: int)

const DIM_CENTER := Color(0.12, 0.08, 0.05, 0.55)
const DIM_TALK := Color(0.12, 0.08, 0.05, 0.22)
## 대사 글자가 하나씩 나오는 속도(초/글자).
const TYPE_SECONDS := 0.028

var _dim: ColorRect
var _open := false
## 대화창에서 글자가 다 나오기 전에 누르면 한 번에 다 보여 준다.
var _typing: Tween
var _talk_label: Label


func _ready() -> void:
	add_to_group(&"dialogs")
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim = ColorRect.new()
	_dim.color = DIM_CENTER
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	_dim.gui_input.connect(_on_dim_input)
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
	title.text = "잡화점"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	vbox.add_child(title)
	var stock := ItemDB.shop_items(GameClock.season, GameClock.day)
	if stock.is_empty():
		var none := Label.new()
		none.text = "이번 계절에 파는 씨앗이 없어요."
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(none)
	var money := Label.new()
	money.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(money)
	var refresh := func() -> void: money.text = "가진 돈 %d G" % PlayerState.money
	refresh.call()

	for item in stock:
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
	EventBus.item_bought.emit(item.id, count)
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
		if int(summary.get("lost", 0)) > 0:
			faint.text += "\n주머니에서 %d G가 사라졌습니다." % summary["lost"]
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
	if summary.has("weather"):
		var w := Label.new()
		w.text = "오늘 날씨 %s · 내일 %s" % [summary["weather"], summary.get("tomorrow", "")]
		w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		w.add_theme_color_override("font_color", Color(0.36, 0.42, 0.56))
		vbox.add_child(w)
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
	_dim.color = DIM_CENTER
	EventBus.day_summary_closed.emit()


# ---------------------------------------------------------------- 주민 목록

## 마을 사람별 호감도와 오늘 대화·선물 여부.
func open_social() -> void:
	if _open:
		return
	var panel := _begin()
	var vbox := _vbox(panel)
	var title := Label.new()
	title.text = "마을 사람"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	vbox.add_child(title)
	var ids := Relationships.npcs.keys()
	ids.sort()
	for id: StringName in ids:
		var npc := Relationships.npc(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		vbox.add_child(row)
		var swatch := ColorRect.new()
		swatch.color = npc.color
		swatch.custom_minimum_size = Vector2(10, 44)
		row.add_child(swatch)
		var names := VBoxContainer.new()
		names.add_theme_constant_override("separation", 0)
		names.custom_minimum_size.x = 130
		row.add_child(names)
		var n := Label.new()
		n.text = npc.display_name if Relationships.has_met(id) else "???"
		n.add_theme_font_size_override("font_size", 24)
		names.add_child(n)
		var r := Label.new()
		r.text = npc.role
		r.add_theme_font_size_override("font_size", 16)
		r.add_theme_color_override("font_color", Color(0.5, 0.42, 0.36))
		names.add_child(r)
		var right := VBoxContainer.new()
		right.add_theme_constant_override("separation", 4)
		right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(right)
		var hearts := HeartRow.new()
		hearts.heart_size = 18.0
		hearts.value = Relationships.hearts_f(id)
		right.add_child(hearts)
		var today := Label.new()
		today.add_theme_font_size_override("font_size", 16)
		today.add_theme_color_override("font_color", Color(0.45, 0.38, 0.3))
		if not Relationships.has_met(id):
			today.text = "아직 만나지 않았어요"
		else:
			today.text = "오늘 대화 %s · 이번 주 선물 %d/%d" % [
				"했음" if Relationships.talked_today.has(id) else "아직",
				Relationships.gifts_this_week(id), Balance.data.gifts_per_week,
			]
		right.add_child(today)
	var close := _button("닫기", func() -> void: _closed.emit(false))
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(close)
	close.grab_focus()
	AudioDirector.play_ui("ui_open")
	await _closed
	AudioDirector.play_ui("ui_close")
	_end(panel)


# ---------------------------------------------------------------- 마을 사람 대화

## 아래쪽 대화창. 누르면(클릭·탭·행동 키) 글자를 다 보이고, 한 번 더 누르면 닫힌다.
## hearts_before 를 주면 하트가 그 값에서 지금 값으로 차오른다.
func show_dialogue(npc: NpcData, text: String, hearts_before: float = -1.0) -> void:
	if _open:
		return
	var panel := _begin_talk()
	var vbox := _talk_header(panel, npc, hearts_before)
	_talk_label = Label.new()
	_talk_label.text = text
	_talk_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_talk_label.custom_minimum_size = Vector2(0, 84)
	_talk_label.add_theme_font_size_override("font_size", 24)
	_talk_label.visible_ratio = 0.0
	vbox.add_child(_talk_label)
	var hint := Label.new()
	hint.text = "▼"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.add_theme_color_override("font_color", Color(0.55, 0.4, 0.28))
	vbox.add_child(hint)
	_typing = create_tween()
	_typing.tween_property(_talk_label, "visible_ratio", 1.0, maxf(text.length() * TYPE_SECONDS, 0.15))
	AudioDirector.play_ui("ui_dialog_blip")
	await _closed
	_typing = null
	_talk_label = null
	_end(panel)
	_dim.color = DIM_CENTER


## 대화창에 고를 거리를 늘어놓고 고른 번호를 돌려준다. 닫으면 -1.
func choose(npc: NpcData, text: String, options: PackedStringArray) -> int:
	if _open:
		return -1
	var panel := _begin_talk()
	var vbox := _talk_header(panel, npc, -1.0)
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 24)
	vbox.add_child(label)
	var first: Button
	for i in options.size():
		var b := _button(options[i], func() -> void: _chosen.emit(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		vbox.add_child(b)
		if first == null:
			first = b
	first.grab_focus()
	AudioDirector.play_ui("ui_dialog_blip")
	var closer := func(_ok: bool) -> void: _chosen.emit(-1)
	_closed.connect(closer)
	var index: int = await _chosen
	_closed.disconnect(closer)
	_end(panel)
	_dim.color = DIM_CENTER
	return index


func _begin_talk() -> PanelContainer:
	var panel := _begin()
	_dim.color = DIM_TALK
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	# 아래 가장자리에서 조금 띄우고, 세로 화면에서는 터치 버튼 위로 올린다.
	panel.offset_bottom = -(300.0 if Platform.is_portrait() else 28.0)
	panel.offset_top = panel.offset_bottom
	return panel


func _talk_header(panel: PanelContainer, npc: NpcData, hearts_before: float) -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.custom_minimum_size.x = minf(860.0, get_viewport_rect().size.x - 48.0)
	panel.add_child(vbox)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vbox.add_child(row)
	var tag := Label.new()
	tag.text = npc.display_name
	tag.add_theme_font_size_override("font_size", 26)
	tag.add_theme_color_override("font_color", npc.color.darkened(0.35))
	row.add_child(tag)
	var role := Label.new()
	role.text = npc.role
	role.add_theme_color_override("font_color", Color(0.5, 0.42, 0.36))
	role.size_flags_vertical = Control.SIZE_SHRINK_END
	role.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(role)
	var hearts := HeartRow.new()
	hearts.heart_size = 18.0
	hearts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var now := Relationships.hearts_f(npc.id)
	hearts.value = hearts_before if hearts_before >= 0.0 else now
	row.add_child(hearts)
	if hearts_before >= 0.0 and not is_equal_approx(hearts_before, now):
		var tw := create_tween()
		tw.tween_interval(0.25)
		tw.tween_property(hearts, "value", now, 0.6).set_trans(Tween.TRANS_SINE)
	return vbox


func _advance() -> void:
	if _typing and _typing.is_running():
		_typing.kill()
		_talk_label.visible_ratio = 1.0
		return
	_closed.emit(true)


func _on_dim_input(event: InputEvent) -> void:
	if not _open or _talk_label == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_advance()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		# 창이 없을 때 메뉴 키(Esc)는 주민 목록을 연다.
		if event.is_action_pressed(&"menu") and not World.is_busy() and GameClock.running:
			get_viewport().set_input_as_handled()
			open_social()
		return
	if _talk_label and (event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"use_tool")):
		_advance()
		get_viewport().set_input_as_handled()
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
