extends Control
## 첫 화면. 웹 브라우저는 사용자가 화면을 누르기 전에 소리를 막으므로,
## 여기서 한 번 입력을 받아 오디오를 풀고 게임 씬으로 넘어간다.
## 언어(한국어/English)를 고르고, 만든 것과 라이선스를 볼 수 있다.

var _starting := false
var _title: Label
var _season: Label
var _hint: Label
var _actions: VBoxContainer
var _lang_buttons := {}
var _credits_button: Button
var _version: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 크라프트지 한 장이 화면 전체를 덮는다(테두리·그림자 없이).
	var paper := Panel.new()
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb: PaperStyle = (get_theme_stylebox("panel", "PanelContainer") as PaperStyle).duplicate()
	sb.outline = Color(0, 0, 0, 0)
	sb.shadow = Color(0, 0, 0, 0)
	sb.wobble = 0.0
	sb.corner = 0.0
	paper.add_theme_stylebox_override("panel", sb)
	add_child(paper)

	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER)
	center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center.grow_vertical = Control.GROW_DIRECTION_BOTH
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 22)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	# 게임 안 일력과 같은 종이 한 장: 첫 봄의 첫날
	var page := PanelContainer.new()
	page.theme_type_variation = &"CalendarPage"
	page.custom_minimum_size = Vector2(104, 0)
	page.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", -8)
	page.add_child(pv)
	_season = Look.hand("", Look.SIZE_M)
	_season.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(_season)
	var one := Look.hand("1", 64)
	one.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(one)
	center.add_child(page)
	page.resized.connect(func() -> void:
		page.pivot_offset = page.size * 0.5
		page.rotation_degrees = -4.0)

	_title = Look.hand("Cozy Acres", 104)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(_title)

	# 언어: 고른 쪽에 형광펜이 그어져 있다.
	var langs := HBoxContainer.new()
	langs.alignment = BoxContainer.ALIGNMENT_CENTER
	langs.add_theme_constant_override("separation", 18)
	center.add_child(langs)
	var group := ButtonGroup.new()
	for code: String in Locale.LANGUAGES:
		var b := Button.new()
		b.text = Locale.LANGUAGES[code]
		b.theme_type_variation = &"ChoiceButton"
		b.toggle_mode = true
		b.button_group = group
		b.add_theme_font_override("font", Look.hand_font(Look.SIZE_XL))
		b.add_theme_font_size_override("font_size", Look.SIZE_XL)
		# 고른 언어는 형광펜, 키보드 초점은 파란 테두리(둘이 헷갈리지 않게)
		b.add_theme_stylebox_override("focus", get_theme_stylebox("focus", "Button"))
		b.pressed.connect(_choose_language.bind(code))
		langs.add_child(b)
		_lang_buttons[code] = b

	_actions = VBoxContainer.new()
	_actions.add_theme_constant_override("separation", 10)
	_actions.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.add_child(_actions)
	_hint = Look.hand("", Look.SIZE_M, Look.INK_SOFT)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(_hint)

	_credits_button = Button.new()
	_credits_button.theme_type_variation = &"LinkButtonFlat"
	_credits_button.add_theme_font_size_override("font_size", Look.SIZE_M)
	_credits_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_credits_button.position = Vector2(18, -50)
	_credits_button.pressed.connect(_open_credits)
	add_child(_credits_button)

	_version = Look.hand("v%s" % ProjectSettings.get_setting("application/config/version"), Look.SIZE_S, Color(Look.INK, 0.6))
	_version.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_version.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_version.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_version.position = Vector2(-20, -16)
	add_child(_version)

	Locale.language_changed.connect(func(_c: String) -> void: _refresh_texts())
	resized.connect(_place_corners)
	_refresh_texts()
	_place_corners.call_deferred()
	# 브라우저 검사용: 주소에 ?autostart 가 있으면 바로 새 게임(tests/web/smoke.py)
	if OS.has_feature("web") and str(JavaScriptBridge.eval("window.location.search", true)).contains("autostart"):
		_start.call_deferred(true)


func _refresh_texts() -> void:
	(_lang_buttons[Locale.language()] as Button).set_pressed_no_signal(true)
	_season.text = tr("봄")
	if not _starting:
		_hint.text = ""
		_build_actions()
	_credits_button.text = tr("만든 것과 라이선스")
	_credits_button.reset_size()
	_place_corners()


func _place_corners() -> void:
	_credits_button.position = Vector2(14, size.y - _credits_button.size.y - 12)
	_version.reset_size()
	_version.position = size - _version.size - Vector2(20, 16)


func _choose_language(code: String) -> void:
	AudioDirector.play_ui("ui_click")
	Locale.set_language(code)


func _open_credits() -> void:
	AudioDirector.play_ui("ui_click")
	var credits := Credits.new()
	credits.closed.connect(func() -> void: _credits_button.grab_focus.call_deferred())
	add_child(credits)


## 시작 단추: 저장이 있으면 "이어 하기(날짜)"와 "새 게임", 없으면 "시작하기".
func _build_actions(confirming_new := false) -> void:
	for c in _actions.get_children():
		c.queue_free()
	var primary: Button
	if confirming_new:
		var q := Look.body(tr("저장된 게임을 지우고 새로 시작할까요?"), Look.SIZE_L)
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_actions.add_child(q)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		_actions.add_child(row)
		primary = _action_button(tr("새로 시작"), func() -> void: _start(true), &"PrimaryButton")
		row.add_child(primary)
		row.add_child(_action_button(tr("취소"), func() -> void: _build_actions(), &""))
	elif SaveGame.has_save():
		primary = _action_button(tr("이어 하기"), func() -> void: _start(false), &"PrimaryButton")
		_actions.add_child(primary)
		var clock := SaveGame.peek_clock()
		if not clock.is_empty():
			var date := Look.hand(tr("{year}년차 {season} {day}일").format({
				"year": int(clock.get("year", 1)), "season": GameClock.season_name(int(clock.get("season", 0))), "day": int(clock.get("day", 1)),
			}), Look.SIZE_M, Look.INK_SOFT)
			date.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_actions.add_child(date)
		_actions.add_child(_action_button(tr("새 게임"), func() -> void: _build_actions(true), &""))
	else:
		primary = _action_button(tr("시작하기"), func() -> void: _start(true), &"PrimaryButton")
		_actions.add_child(primary)
	primary.grab_focus.call_deferred()


func _action_button(text: String, action: Callable, variation: StringName) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(240, 56)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if variation != &"":
		b.theme_type_variation = variation
	b.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		action.call())
	return b



func _start(fresh: bool) -> void:
	if _starting:
		return
	_starting = true
	AudioDirector.unlock()
	for c in _actions.get_children():
		c.queue_free()
	_hint.text = tr("불러오는 중…")
	# 다음 프레임에 전환해야 "불러오는 중" 글자가 먼저 그려진다.
	await get_tree().process_frame
	if fresh:
		World.new_game()
	else:
		World.begin_game()
