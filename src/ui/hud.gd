extends Control
## 화면 정보. 오른쪽 위 일력(날짜·시각·돈·기력), 왼쪽 위 주민 수첩 버튼과 할 일 꼬리표,
## 아래 가운데 핫바와 행동 안내, 위 가운데 알림 쪽지. 모양은 docs/ui-design.md.

const MARGIN := 18.0
## 알림 쪽지의 가장 넓은 너비(이보다 길면 줄을 바꾼다)와, 버튼 줄과 일력 사이가 이보다 좁으면 그 아래로 내리는 너비
const TOAST_WIDTH := 480.0
const TOAST_ROOM := 300.0

var _calendar: CalendarBlock
var _hotbar: Hotbar
var _prompt: PanelContainer
var _prompt_key: InkIcon
var _prompt_label: Label
var _toast: ToastStack
var _menu: Button
var _bag: Button
var _journal: Button
var _pause: Button
## 웹에서 마을 에셋을 뒤에서 받는 동안 일력 아래에 작게 보이는 진행률 쪽지
var _pack_chip: PanelContainer
var _pack_label: Label
var _pack_t := 0.0
## 창이 닫혀 게임이 다시 움직인 프레임
var _resumed_frame := -10
## 왼쪽 위 버튼 사이 간격(좁은 세로 화면에서 줄인다)
var _gap := 10.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_calendar = CalendarBlock.new()
	add_child(_calendar)

	_menu = Look.icon_button(tr("주민"), InkIcon.Kind.NOTEBOOK)
	_menu.focus_mode = Control.FOCUS_NONE
	_menu.custom_minimum_size = Vector2(0, 54)
	_menu.position = Vector2(MARGIN, MARGIN)
	_menu.pressed.connect(_open_social)
	add_child(_menu)
	# 가방 24칸. 키보드 I·B, 패드 Y.
	_bag = Look.icon_button(tr("가방"), InkIcon.Kind.BAG)
	_bag.focus_mode = Control.FOCUS_NONE
	_bag.custom_minimum_size = Vector2(0, 54)
	_bag.pressed.connect(_open_bag)
	add_child(_bag)
	# 농장 일지(목표·출하 도감). 키보드 J.
	_journal = Look.icon_button(tr("일지"), InkIcon.Kind.JOURNAL)
	_journal.focus_mode = Control.FOCUS_NONE
	_journal.custom_minimum_size = Vector2(0, 54)
	_journal.pressed.connect(_open_journal)
	add_child(_journal)
	# 메뉴(설정·조작 안내·처음 화면으로). 키보드는 Esc.
	_pause = Look.icon_button("", InkIcon.Kind.MENU)
	_pause.tooltip_text = tr("메뉴")
	_pause.focus_mode = Control.FOCUS_NONE
	_pause.custom_minimum_size = Vector2(54, 54)
	_pause.pressed.connect(_open_menu)
	add_child(_pause)

	_hotbar = Hotbar.new()
	add_child(_hotbar)

	_prompt = PanelContainer.new()
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ps: StyleBox = _prompt.get_theme_stylebox("panel").duplicate()
	ps.content_margin_left = 10
	ps.content_margin_right = 16
	ps.content_margin_top = 6
	ps.content_margin_bottom = 8
	_prompt.add_theme_stylebox_override("panel", ps)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 10)
	prow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.add_child(prow)
	_prompt_key = InkIcon.new(InkIcon.Kind.KEY, 30.0)
	_prompt_key.text = "E"
	prow.add_child(_prompt_key)
	_prompt_label = Look.hand("", Look.SIZE_L)
	prow.add_child(_prompt_label)
	add_child(_prompt)

	_toast = ToastStack.new()
	_toast.z_index = 9  # 창(z 8) 위에도 보이게
	_toast.reshaped.connect(_place_toast)
	add_child(_toast)

	_pack_chip = PanelContainer.new()
	_pack_chip.theme_type_variation = &"SlipPanel"
	_pack_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pack_label = Look.body("", Look.SIZE_S, Look.INK_SOFT)
	_pack_chip.add_child(_pack_label)
	_pack_chip.visible = false
	add_child(_pack_chip)

	EventBus.prompt_changed.connect(_on_prompt_changed)
	EventBus.toast.connect(_show_toast)
	EventBus.input_mode_changed.connect(func(_t: bool) -> void:
		_prompt_key.kind = InkIcon.Kind.TAP if Platform.is_touch else InkIcon.Kind.KEY
		_prompt_key.text = Platform.button_name(&"interact")
		_layout.call_deferred())
	EventBus.stage_changed.connect(_on_stage)
	resized.connect(_layout)
	_on_prompt_changed("")
	# 처음 며칠 "할 일" 꼬리표(주민 버튼에 매달려 있다)
	add_child(Tutorial.new())
	_layout.call_deferred()


func _process(delta: float) -> void:
	_pack_t -= delta
	if _pack_t <= 0.0:
		_pack_t = 0.25
		_update_pack_chip()
	# 터치 "도구" 버튼은 액션 상태만 바꾸므로 여기서 눌림을 확인한다.
	if _dialogs_open():
		return
	if Input.is_action_just_pressed(&"hotbar_next"):
		Inventory.select_next()
		AudioDirector.play_ui("ui_hotbar_select")
	if Input.is_action_just_pressed(&"hotbar_prev"):
		Inventory.select_prev()
		AudioDirector.play_ui("ui_hotbar_select")
	# 가방 키로 가방을 닫은 그 누름이 같은 프레임에 또 가방을 열지 않게 넘긴다. 바로 다음에 누른 다른 키는 듣는다.
	if World.is_busy() or Engine.get_process_frames() - _resumed_frame <= 1:
		return
	if Input.is_action_just_pressed(&"notebook"):
		_open_social()
	if Input.is_action_just_pressed(&"bag"):
		_open_bag()
	if Input.is_action_just_pressed(&"journal"):
		_open_journal()


## 세로 화면: 알림이 떠 있는 동안 창이 열리거나 닫히면(게임이 멈추거나 풀리면) 알림 자리를 다시 잡는다.
func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_resumed_frame = Engine.get_process_frames()
	if (what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED) and is_node_ready() and Platform.is_portrait() and _toast.is_showing():
		_place_toast.call_deferred()


## 축제 놀이 동안은 일력만 남기고 비켜난다.
func _on_stage(playing: bool) -> void:
	for c: Control in [_menu, _bag, _journal, _pause, _hotbar]:
		c.visible = not playing
	for c in get_children():
		if c is Tutorial:
			c.modulate.a = 0.0 if playing else 1.0


func _dialogs_open() -> bool:
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	return dialogs != null and dialogs.call("is_open")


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


func _open_menu() -> void:
	AudioDirector.play_ui("ui_click")
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs and GameClock.running:
		dialogs.call("open_menu")


func _open_bag() -> void:
	AudioDirector.play_ui("ui_click")
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs and GameClock.running:
		dialogs.call("open_bag")


func _open_journal() -> void:
	AudioDirector.play_ui("ui_click")
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs and GameClock.running:
		dialogs.call("open_journal")


func _open_social() -> void:
	AudioDirector.play_ui("ui_click")
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs and GameClock.running:
		dialogs.call("open_social")


## 마을 묶음을 받는 중이면(웹) "마을 준비 중 37%"를 일력 아래에 띄운다. 다 받으면 사라진다.
func _update_pack_chip() -> void:
	var pack := ContentPacks.pack_for_location(&"town")
	var show := pack != &"" and not ContentPacks.is_ready(pack) and World.location != &"town"
	if show:
		var text := tr("마을 준비 중 %d%%") % int(ContentPacks.progress(pack) * 100.0)
		if ContentPacks.has_failed(pack):
			text = tr("마을을 받지 못했어요")
		if _pack_label.text != text:
			_pack_label.text = text
			_place_pack_chip()
	if show != _pack_chip.visible:
		_pack_chip.visible = show
		_place_pack_chip()


func _place_pack_chip() -> void:
	_pack_chip.reset_size()
	_pack_chip.position = Vector2(_calendar.position.x + _calendar.size.x - _pack_chip.size.x, _calendar.position.y + _calendar.size.y + 8.0)


## 주민·가방·일지 버튼을 그림만(true) 또는 그림+글자(false)로
func _set_compact(on: bool) -> void:
	for pair: Array in [[_menu, "주민"], [_bag, "가방"], [_journal, "일지"]]:
		var b: Button = pair[0]
		b.text = "" if on else tr(pair[1])
		b.tooltip_text = tr(pair[1]) if on else ""
		b.custom_minimum_size.x = 54.0 if on else 0.0
		# 글자가 없으면 글자 자리의 여백도 뺀다(메뉴 버튼과 같은 54 네모)
		for s: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var sb: StyleBox = b.get_theme_stylebox(s)
			if not sb.has_meta(&"wide"):
				sb.set_meta(&"wide", Vector2(sb.content_margin_left, sb.content_margin_right))
			var wide: Vector2 = sb.get_meta(&"wide")
			sb.content_margin_left = 10.0 if on else wide.x
			sb.content_margin_right = 10.0 if on else wide.y
		b.reset_size()


func _button_row_end() -> float:
	var x := MARGIN
	for b: Button in [_menu, _bag, _journal, _pause]:
		b.reset_size()
		x += b.size.x + _gap
	return x - _gap


## 화면 크기와 입력 방식에 맞춰 자리를 잡는다.
## 세로 화면 + 터치일 때는 핫바가 조이스틱·버튼과 겹치므로 그 위로 올린다.
func _layout() -> void:
	var view := size
	_calendar.reset_size()
	# 좁은 화면(세로 휴대폰)에서 버튼 줄이 일력에 가리면 글자를 빼고 그림만 남긴다(글자는 풍선 도움말로).
	_gap = 10.0
	_set_compact(false)
	if _button_row_end() + 12.0 > view.x - _calendar.size.x - MARGIN:
		_set_compact(true)
		if _button_row_end() + 12.0 > view.x - _calendar.size.x - MARGIN:
			_gap = 6.0
	_menu.reset_size()
	_bag.reset_size()
	_bag.position = Vector2(_menu.position.x + _menu.size.x + _gap, MARGIN)
	_journal.reset_size()
	_journal.position = Vector2(_bag.position.x + _bag.size.x + _gap, MARGIN)
	_pause.position = Vector2(_journal.position.x + _journal.size.x + _gap, MARGIN)
	_calendar.reset_size()
	_calendar.position = Vector2(view.x - _calendar.size.x - MARGIN, MARGIN)
	for c in get_children():
		if c is Tutorial:
			(c as Tutorial).fit_width(_calendar.position.x - (c as Tutorial).position.x - 6.0)
	_hotbar.reset_size()
	var lift := 270.0 if Platform.is_touch and Platform.is_portrait() else 0.0
	_hotbar.position = Vector2((view.x - _hotbar.size.x) * 0.5, view.y - _hotbar.size.y - MARGIN - lift)
	_place_prompt()
	_place_toast()
	_place_pack_chip()


func _place_prompt() -> void:
	_prompt.reset_size()
	_prompt.position = Vector2((size.x - _prompt.size.x) * 0.5, _hotbar.position.y - _prompt.size.y - 44.0)


func _place_toast() -> void:
	# 왼쪽 위 버튼 줄과 오른쪽 위 일력 사이에 띄운다. 긴 글은 그 폭에서 줄을 바꿔 일력과 할 일 꼬리표를 가리지 않는다.
	var left := _pause.position.x + _pause.size.x + 12.0
	var right := _calendar.position.x - 12.0
	var beside := not Platform.is_portrait() and right - left >= TOAST_ROOM
	_toast.max_width = minf(TOAST_WIDTH, right - left if beside else size.x - MARGIN * 2.0)
	_toast.reset_size()
	var x := (size.x - _toast.size.x) * 0.5
	var top := MARGIN + 4.0
	if beside:
		x = clampf(x, left, right - _toast.size.x)
	elif Platform.is_portrait() and not _dialogs_open():
		# 세로 화면 위쪽은 일력과 할 일 꼬리표가 차지하므로 행동 안내 위에 띄운다(엄지 가까이).
		top = _hotbar.position.y - 44.0 - 56.0 - _toast.size.y - 16.0
	else:
		# 창이 열려 있으면 창 버튼을 가리지 않게 버튼 줄 바로 아래(위쪽)에 띄운다.
		top = MARGIN + _menu.size.y + 12.0
	_toast.position = Vector2(x, top)


func _on_prompt_changed(text: String) -> void:
	if text.is_empty():
		_prompt.visible = false
		return
	_prompt.visible = true
	_prompt_key.kind = InkIcon.Kind.TAP if Platform.is_touch else InkIcon.Kind.KEY
	_prompt_key.text = Platform.button_name(&"interact")
	_prompt_label.text = text
	_place_prompt.call_deferred()


## 빈 글이 오면 떠 있는 알림을 모두 걷는다.
func _show_toast(text: String) -> void:
	if text.is_empty():
		_toast.clear()
		return
	AudioDirector.play_ui("ui_notify")
	_toast.push(Locale.josa(text))
