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


## 첫 화면 배경: 해 질 녘 농장(게임 화면을 찍은 그림, tools 없이 tests/screenshot.gd --cam 으로 찍음).
const BACKGROUND := preload("res://assets/ui/title_bg.jpg")
## 배경을 천천히 밀고 당기는 한 번의 길이(초)
const PAN_SECONDS := 26.0

var _bg: TextureRect
var _card: PanelContainer
var _petals: CPUParticles2D


func _ready() -> void:
	# 첫 화면에 머무는 동안 소리 파일을 조금씩 미리 읽어 둔다(게임 중 처음 나는 소리에 멈칫하지 않게).
	AudioDirector.preload_all()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	# 배경 그림이 화면을 꽉 채운다(넘치는 쪽은 잘림). 조금 크게 두고 천천히 움직인다.
	_bg = TextureRect.new()
	_bg.texture = BACKGROUND
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	# 글이 읽히도록 아래쪽을 살짝 어둡게
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0.08, 0.06, 0.04, 0.0), Color(0.08, 0.06, 0.04, 0.45)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0.5, 0.0)
	gt.fill_to = Vector2(0.5, 1.0)
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_petals = _make_petals()
	add_child(_petals)

	# 크라프트지 카드 한 장에 일력·제목·언어·시작 단추
	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	var center := VBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 16)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(center)
	# 게임 안 일력과 같은 종이 한 장: 첫 봄의 첫날
	var page := PanelContainer.new()
	page.theme_type_variation = &"CalendarPage"
	page.custom_minimum_size = Vector2(84, 0)
	page.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", -8)
	page.add_child(pv)
	_season = Look.hand("", Look.SIZE_S)
	_season.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(_season)
	var one := Look.hand("1", 48)
	one.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(one)
	center.add_child(page)
	page.resized.connect(func() -> void:
		page.pivot_offset = page.size * 0.5
		page.rotation_degrees = -4.0)

	_title = Look.hand("Cozy Acres", 84)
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
	_credits_button.add_theme_font_size_override("font_size", Look.SIZE_M)
	_credits_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_credits_button.position = Vector2(18, -50)
	_credits_button.pressed.connect(_open_credits)
	add_child(_credits_button)

	_version = Look.hand("v%s" % ProjectSettings.get_setting("application/config/version"), Look.SIZE_S, Color(1, 1, 1, 0.8))
	_version.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_version.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_version.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_version.position = Vector2(-20, -16)
	add_child(_version)

	Locale.language_changed.connect(func(_c: String) -> void: _refresh_texts())
	resized.connect(_place_corners)
	resized.connect(_pan)
	_refresh_texts()
	_place_corners.call_deferred()
	_pan.call_deferred()
	# 웹: 첫 화면에서부터 마을 에셋 묶음을 뒤에서 받기 시작한다(휴대폰에서 곧장 마을로 가도 덜 기다리게).
	ContentPacks.ensure_all()
	# 웹: 이 화면이 그려진 뒤 페이지의 로딩 카드(web/shell.html)를 걷는다.
	if OS.has_feature("web"):
		_tell_page_ready.call_deferred()
	# 타이틀 곡: 웹은 브라우저가 첫 탭 전에는 소리를 막으므로 첫 입력(_input)에서 튼다.
	if not OS.has_feature("web"):
		_title_music()
	# 브라우저 검사용: 주소에 ?autostart 가 있으면 바로 새 게임(tests/web/smoke.py)
	if OS.has_feature("web") and str(JavaScriptBridge.eval("window.location.search", true)).contains("autostart"):
		_start.call_deferred(true)


func _tell_page_ready() -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	JavaScriptBridge.eval("window.cozyAcresReady && window.cozyAcresReady()", true)


func _title_music() -> void:
	AudioDirector.unlock()
	AudioDirector.play_music("mus_title", 1.0)


func _input(event: InputEvent) -> void:
	if AudioDirector.unlocked or _starting:
		return
	if (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed():
		_title_music()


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
	_credits_button.reset_size()
	_credits_button.position = Vector2(14, size.y - _credits_button.size.y - 12)
	_version.reset_size()
	_version.position = size - _version.size - Vector2(20, 16)
	# 가로 화면: 카드는 왼쪽(집이 가운데에 보이게). 세로 화면: 아래 가운데.
	_hint.visible = _hint.text != ""  # 빈 줄이 카드를 키우지 않게
	_card.reset_size()
	var cs := _card.get_combined_minimum_size()
	if size.x >= size.y * 1.2:
		_card.position = Vector2(maxf(24.0, size.x * 0.05), (size.y - cs.y) * 0.5)
	else:
		_card.position = Vector2((size.x - cs.x) * 0.5, size.y - cs.y - maxf(70.0, size.y * 0.06))
	# 낮은 화면(가로 휴대폰)에서는 카드가 왼쪽 아래까지 내려와 단추와 겹치므로 단추를 카드 오른쪽으로 비킨다.
	if Rect2(_card.position, cs).grow(6.0).intersects(Rect2(_credits_button.position, _credits_button.size)):
		_credits_button.position.x = _card.position.x + cs.x + 14.0
	_petals.position = Vector2(size.x * 0.5, -20.0)
	_petals.emission_rect_extents = Vector2(size.x * 0.6, 10.0)


## 배경을 아주 천천히 밀고 당긴다(켄 번스). 가로 화면에서는 집이 카드 옆으로 오도록 오른쪽으로 민다.
var _pan_tween: Tween


func _pan() -> void:
	if _pan_tween:
		_pan_tween.kill()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.pivot_offset = size * 0.5
	var wide := size.x >= size.y * 1.2
	var a := Vector2(size.x * (0.05 if wide else 0.0), 0.0)
	var b := Vector2(size.x * (0.025 if wide else -0.02), -size.y * 0.012)
	_bg.scale = Vector2.ONE * 1.1
	_bg.position = a
	_pan_tween = create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pan_tween.tween_property(_bg, "scale", Vector2.ONE * 1.14, PAN_SECONDS)
	_pan_tween.parallel().tween_property(_bg, "position", b, PAN_SECONDS)
	_pan_tween.tween_property(_bg, "scale", Vector2.ONE * 1.1, PAN_SECONDS)
	_pan_tween.parallel().tween_property(_bg, "position", a, PAN_SECONDS)


## 바람에 날리는 꽃잎 몇 장.
func _make_petals() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 18
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.direction = Vector2(0.6, 1.0)
	p.spread = 25.0
	p.gravity = Vector2(6.0, 14.0)
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 60.0
	p.angular_velocity_min = -60.0
	p.angular_velocity_max = 60.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var img := Image.create(14, 9, false, Image.FORMAT_RGBA8)
	for y in 9:
		for x in 14:
			var d := Vector2((x - 6.5) / 7.0, (y - 4.0) / 4.5)
			var a := clampf(1.0 - d.length_squared(), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.86, 0.9, minf(1.0, a * 2.0)))
	p.texture = ImageTexture.create_from_image(img)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.1, 0.85, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	return p


func _choose_language(code: String) -> void:
	AudioDirector.play_ui("ui_click")
	Locale.set_language(code)


func _open_credits() -> void:
	AudioDirector.play_ui("ui_click")
	var credits := Credits.new()
	credits.closed.connect(func() -> void: _credits_button.grab_focus.call_deferred())
	add_child(credits)


func _ask_new() -> void:
	_ask(tr("저장된 게임을 지우고 새로 시작할까요?"), tr("새로 시작"), func() -> void: _start(true))


## 시작 단추 자리에 물음과 [하기] [취소]를 놓는다.
func _ask(question: String, yes: String, action: Callable) -> void:
	_clear_actions()
	var q := Look.body(question, Look.SIZE_L)
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_actions.add_child(q)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	_actions.add_child(row)
	var primary := _action_button(yes, action, &"PrimaryButton")
	row.add_child(primary)
	row.add_child(_action_button(tr("취소"), _build_actions, &""))
	primary.grab_focus.call_deferred()
	_place_corners.call_deferred()


## 카드 높이를 바로 잴 수 있게 옛 단추를 먼저 떼어 낸다.
func _clear_actions() -> void:
	for c in _actions.get_children():
		_actions.remove_child(c)
		c.queue_free()


## 시작 단추: 저장이 있으면 "이어 하기(날짜)"와 "새 게임", 없으면 "시작하기". 그 아래 백업 불러오기.
func _build_actions() -> void:
	_clear_actions()
	var primary: Button
	if SaveGame.has_save():
		primary = _action_button(tr("이어 하기"), func() -> void: _start(false), &"PrimaryButton")
		_actions.add_child(primary)
		var clock := SaveGame.peek_clock()
		if not clock.is_empty():
			var when := tr("{year}년차 {season} {day}일").format({
				"year": int(clock.get("year", 1)), "season": GameClock.season_name(int(clock.get("season", 0))), "day": int(clock.get("day", 1)),
			})
			# 하루 중간에 남긴 저장이면 몇 시부터 이어지는지도 적는다.
			if clock.has("minutes"):
				when += "  %02d:%02d" % [int(clock["minutes"]) / 60 % 24, int(clock["minutes"]) % 60]
			var date := Look.hand(when, Look.SIZE_M, Look.INK_SOFT)
			date.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_actions.add_child(date)
		_actions.add_child(_action_button(tr("새 게임"), _ask_new, &""))
	else:
		primary = _action_button(tr("시작하기"), func() -> void: _start(true), &"PrimaryButton")
		_actions.add_child(primary)
	var load_file := _action_button(tr("저장 파일 불러오기"), _import, &"LinkButtonFlat")
	load_file.custom_minimum_size.y = 40.0
	_actions.add_child(load_file)
	if SaveGame.is_broken():
		_hint.text = tr("저장 파일이 망가져 읽을 수 없어요.\n백업해 둔 파일이 있으면 불러와 주세요.")
	primary.grab_focus.call_deferred()
	_place_corners.call_deferred()


## 백업해 둔 저장 파일을 골라 이어 한다. 하던 저장이 있으면 바꿔도 되는지 먼저 묻는다.
func _import() -> void:
	SaveGame.pick_file(func(text: String) -> void:
		if _starting or not is_inside_tree():
			return
		if SaveGame.parse(text).is_empty():
			_hint.text = tr("Cozy Acres 저장 파일이 아니에요.")
			_place_corners.call_deferred()
			return
		_hint.text = ""
		if SaveGame.has_save():
			_ask(tr("지금 저장을 이 파일로 바꿀까요?"), tr("바꾸기"), _use_file.bind(text))
		else:
			_use_file(text))


func _use_file(text: String) -> void:
	_hint.text = tr("저장 파일을 불러왔어요.") if SaveGame.import_text(text) else tr("저장하지 못했어요. 저장 공간이 남아 있는지 확인해 주세요")
	_build_actions()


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
	_hint.visible = true
	# 다음 프레임에 전환해야 "불러오는 중" 글자가 먼저 그려진다.
	await get_tree().process_frame
	if fresh:
		World.new_game()
	else:
		World.begin_game()
