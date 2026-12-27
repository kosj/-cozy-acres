extends Control
## 화면에 뜨는 창: 확인 창, 상점(장부), 아침 정산(일력 + 출하 전표), 주민 수첩(줄 공책),
## 마을 사람 대화와 고르기(아래쪽 크라프트지 + 말하는 사람 색 이름표).
## 모양 규칙은 docs/ui-design.md. 창이 열려 있는 동안 게임을 멈추고(get_tree().paused), 이 노드만 계속 돈다.
## 마우스·터치(흉내 낸 마우스)로 버튼을 누를 수 있고, 키보드는 Enter/Esc 로 닫는다.
##
## 글: 호출하는 쪽이 넘기는 글(확인 문구, 대사, 고를 거리, 정산의 날짜·날씨)은 이미 번역된 글이다.
## 리소스 이름(물건·주민 이름, 역할)은 여기서 보여 줄 때 tr() 한다.

signal _closed(result: bool)
signal _chosen(index: int)
signal _menu_closed(picked: Variant)

const DIM_CENTER := Color(0.149, 0.208, 0.169, 0.45)
const DIM_TALK := Color(0.149, 0.208, 0.169, 0.18)
const DIM_NIGHT := Color(0.06, 0.07, 0.1, 0.92)
## 대사 글자가 하나씩 나오는 속도(초/글자).
const TYPE_SECONDS := 0.028
const TALK_MAX_WIDTH := 860.0
const SHOP_WIDTH := 660.0
const NOTEBOOK_WIDTH := 560.0
## 공책 줄 간격(테마 NotebookPanel 의 rule_spacing, rule_top 과 맞춘다)
const RULE := 34.0
const RULE_TOP := 84.0
const NOTE_PAD_TOP := 22.0

var _dim: ColorRect
var _open := false
## 대화창에서 글자가 다 나오기 전에 누르면 한 번에 다 보여 준다.
var _typing: Tween
var _talk_label: Label
## 상점이 열려 있을 때 돈·버튼 상태를 다시 그리는 함수
var _shop_refresh := Callable()
## 가방 창이 열려 있으면 가방 키로도 닫는다.
var _bag_open := false
var _journal_open := false
var _social_open := false
## 일지 목표 목록(패드·키보드 위아래로 굴린다)
var _journal_scroll: ScrollContainer


func _ready() -> void:
	add_to_group(&"dialogs")
	# 화면 정보(일력 종이 z 1~2, 알림 z 5)보다 위에 그린다.
	z_index = 8
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim = ColorRect.new()
	_dim.color = DIM_CENTER
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	_dim.gui_input.connect(_on_dim_input)
	add_child(_dim)
	# 창을 연 채 휴대폰을 돌리면 창 크기는 그대로인데 화면이 좁아진다. 다시 맞춘다.
	resized.connect(func() -> void:
		for c in get_children():
			if c is PanelContainer:
				_fit_panel(c))
	EventBus.open_shop.connect(open_shop)
	EventBus.show_day_summary.connect(show_day_summary)
	EventBus.show_year_review.connect(show_year_review)


func is_open() -> bool:
	return _open


# ---------------------------------------------------------------- 확인 창

## 예/아니오를 묻고 결과를 돌려준다. await dialogs.confirm(...)
## 글은 부르는 쪽에서 번역해 넘긴다. 버튼 글을 비우면 "확인"/"취소".
func confirm(text: String, ok_text: String = "", cancel_text: String = "") -> bool:
	if ok_text.is_empty():
		ok_text = tr("확인")
	if cancel_text.is_empty():
		cancel_text = tr("취소")
	var panel := _begin()
	var vbox := _vbox(panel, 420.0, 20)
	var label := Look.body("", 24)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text = _wrap(text, label, 24, 420.0)
	vbox.add_child(label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	vbox.add_child(row)
	var ok := _button(ok_text, func() -> void: _closed.emit(true), &"PrimaryButton")
	var cancel := _button(cancel_text, func() -> void: _closed.emit(false))
	row.add_child(ok)
	row.add_child(cancel)
	ok.grab_focus()
	var result: bool = await _closed
	_end(panel)
	return result


# ---------------------------------------------------------------- 상점: 크라프트지 장부

func open_shop() -> void:
	if _open:
		return
	var panel := _begin()
	var vbox := _vbox(panel, SHOP_WIDTH, 6)
	var late_note: Label = null

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	vbox.add_child(head)
	var title := Look.hand(tr("잡화점"), Look.SIZE_TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(InkIcon.new(InkIcon.Kind.COIN, 26.0))
	var money := Look.hand("", 28)
	head.add_child(money)

	var stock := ItemDB.shop_stock(GameClock.season, GameClock.day)
	var buttons: Array[Dictionary] = []
	if GameClock.season == GameClock.Season.WINTER:
		var note := Look.body(tr("온실에 심을 씨앗을 팔아요. 바깥 밭은 겨울에 쉬어요.") if Buildings.is_built(Buildings.GREENHOUSE)
			else tr("겨울에는 바깥 밭에 심을 씨앗이 없어요. 온실이 있으면 온실에 심을 씨앗을 팔아요."), Look.SIZE_S, Look.INK_SOFT)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(note)
	if stock.is_empty():
		var none := Look.body(tr("이번 계절에 파는 씨앗이 없어요."), Look.SIZE_M, Look.INK_SOFT)
		vbox.add_child(none)
	else:
		# 줄 머리: 물건 | 자라는 날 | 값 | 사기
		# 좁은 세로 화면에서는 날 칸을 빼고 이름 아래에 적는다(칸을 다 두면 이름이 한 글자만 보인다).
		var narrow := vbox.custom_minimum_size.x < 560.0
		var cols := _shop_row(narrow)
		vbox.add_child(cols)
		cols.get_child(0).add_child(Look.hand(tr("물건"), Look.SIZE_M, Look.INK_SOFT))
		_right(cols.get_child(1), Look.hand(tr("자라는 날"), Look.SIZE_L, Look.INK_SOFT))
		_right(cols.get_child(2), Look.hand(tr("값"), Look.SIZE_L, Look.INK_SOFT))
		var buy_head := Look.hand(tr("사기"), Look.SIZE_L, Look.INK_SOFT)
		buy_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		buy_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.get_child(3).add_child(buy_head)
		# 줄이 많으면(겨울 온실 씨앗, 휴대폰 화면) 목록만 굴린다.
		var rows := _scroll_area(panel, vbox, 6)
		var any_late := false
		for item in stock:
			rows.add_child(_Dashed.new())
			var crop := ItemDB.crop(item.crop_id)
			var row := _shop_row(narrow)
			rows.add_child(row)
			var name_box: HBoxContainer = row.get_child(0)
			var swatch := TextureRect.new()
			swatch.texture = item.icon
			swatch.custom_minimum_size = Vector2(38, 38) if narrow else Vector2(44, 44)
			swatch.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			swatch.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			name_box.add_child(swatch)
			var name_label := Look.body(tr(item.display_name), Look.SIZE_M if narrow else 20)
			name_label.clip_text = true
			name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var name_col := VBoxContainer.new()
			name_col.alignment = BoxContainer.ALIGNMENT_CENTER
			name_col.add_theme_constant_override("separation", -2)
			name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_col.add_child(name_label)
			name_box.add_child(name_col)
			# 이번 계절 안에 다 자라지 못하는 씨앗은 날수를 빨갛게(계절이 바뀌면 시든다). 한 해 봇 검사에서
			# 늦게 심어 시든 작물이 200포기였다. 겨울(온실 씨앗)과 다음 계절에도 자라는 작물은 빼고.
			var late := crop != null and GameClock.season != GameClock.Season.WINTER \
				and not crop.seasons.has((GameClock.season + 1) % 4) \
				and crop.total_days() > GameClock.DAYS_PER_SEASON - GameClock.day
			any_late = any_late or late
			var days := Look.body(tr("%d일") % crop.total_days() if crop else "", 20, Look.SEAL if late else Look.INK)
			if late:
				days.tooltip_text = tr("이번 계절 안에 다 자라지 못해요")
				days.mouse_filter = Control.MOUSE_FILTER_PASS
			if narrow and crop:
				days.text = tr("%d일이면 자라요") % crop.total_days()
				days.add_theme_font_size_override("font_size", Look.SIZE_S)
				if not late:
					days.add_theme_color_override("font_color", Look.INK_SOFT)
				name_col.add_child(days)
			else:
				_right(row.get_child(1), days)
			var price: HBoxContainer = row.get_child(2)
			price.add_child(InkIcon.new(InkIcon.Kind.COIN, 18.0))
			price.add_child(Look.hand(Look.number(ItemDB.shop_price(item)), 24))
			var buy: HBoxContainer = row.get_child(3)
			for n in [1, 5]:
				var b := _button(tr("%d개") % n, Callable())
				b.custom_minimum_size = Vector2(64 if narrow else 72, 46)
				b.pressed.connect(_on_buy_pressed.bind(item, n))
				buy.add_child(b)
				buttons.append({"button": b, "item": item, "count": n})
		vbox.add_child(_Dashed.new())
		if any_late:
			late_note = Look.body(tr("빨간 날수는 이번 계절 안에 다 자라지 못해요. 계절이 바뀌면 시들어요") + (" " + tr("(온실에서는 괜찮아요)") if Buildings.is_built(Buildings.GREENHOUSE) else ""), Look.SIZE_S, Look.SEAL)
			late_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			late_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			late_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var refresh := func() -> void:
		money.text = Look.number(PlayerState.money)
		for entry in buttons:
			var it: ItemData = entry["item"]
			var n: int = entry["count"]
			(entry["button"] as Button).disabled = PlayerState.money < ItemDB.shop_price(it) * n or not Inventory.can_add(it.id, n)
	refresh.call()
	_shop_refresh = refresh

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", 16)
	vbox.add_child(foot)
	if late_note:
		foot.add_child(late_note)
	var close := _button(tr("닫기"), func() -> void: _closed.emit(false))
	foot.add_child(close)
	var first: Button = close
	for entry in buttons:
		if not (entry["button"] as Button).disabled:
			first = entry["button"]
			break
	first.grab_focus()
	AudioDirector.play_ui("ui_open")
	await _closed
	_shop_refresh = Callable()
	AudioDirector.play_ui("ui_close")
	_end(panel)


func _on_buy_pressed(item: ItemData, count: int) -> void:
	AudioDirector.play_ui("ui_click")
	_buy(item, count, _shop_refresh if _shop_refresh.is_valid() else func() -> void: pass)


func _buy(item: ItemData, count: int, refresh: Callable) -> void:
	var price := ItemDB.shop_price(item) * count
	if not Inventory.can_add(item.id, count):
		EventBus.toast.emit(tr("가방이 가득 찼어요"))
		AudioDirector.play_ui("ui_error")
		return
	if not PlayerState.spend(price):
		EventBus.toast.emit(tr("돈이 모자라요"))
		AudioDirector.play_ui("ui_error")
		return
	Inventory.add_item(item.id, count)
	AudioDirector.play_ui("ui_purchase")
	EventBus.item_bought.emit(item.id, count)
	refresh.call()


## 상점 한 줄: [이름 칸(늘어남)] [자라는 날] [값] [사기 버튼]. 머리줄과 같은 너비라 세로로 맞는다.
## narrow 면 자라는 날 칸을 숨기고 값 칸을 줄인다.
func _shop_row(narrow := false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8 if narrow else 12)
	var name_box := HBoxContainer.new()
	name_box.add_theme_constant_override("separation", 8 if narrow else 12)
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_box)
	for w: float in [110.0, 66.0 if narrow else 96.0]:
		var cell := HBoxContainer.new()
		cell.alignment = BoxContainer.ALIGNMENT_END
		cell.add_theme_constant_override("separation", 6)
		cell.custom_minimum_size.x = w
		cell.visible = not (narrow and w == 110.0)
		row.add_child(cell)
	var buy := HBoxContainer.new()
	buy.add_theme_constant_override("separation", 8)
	buy.custom_minimum_size.x = 136.0 if narrow else 160.0
	row.add_child(buy)
	return row


func _right(cell: Node, label: Label) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.add_child(label)


# ---------------------------------------------------------------- 아침 정산: 일력 + 출하 전표

## 하루 정산 화면. 닫히면 EventBus.day_summary_closed 를 보낸다.
func show_day_summary(summary: Dictionary) -> void:
	var panel := _begin(&"none")
	_dim.color = DIM_NIGHT
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 26)
	panel.add_child(root)
	# 세로 화면에서는 일력 아래에 전표를 놓는다(나란히 두면 화면보다 넓어 글자가 작아진다).
	var row := BoxContainer.new()
	row.vertical = Platform.is_portrait()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 28)
	root.add_child(row)

	# 두 종이는 저마다 제 높이로 위쪽을 맞춘다.
	var page := _calendar_page(summary)
	page.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	page.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.add_child(page)
	var lines: Array = summary.get("lines", [])
	var receipt := _receipt(summary, lines)
	receipt.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(receipt)

	var go := _button(tr("하루 시작"), func() -> void: _closed.emit(true), &"PrimaryButton")
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.custom_minimum_size.x = 200.0
	root.add_child(go)
	go.grab_focus()
	if not lines.is_empty():
		_stamp_on(receipt)
		AudioDirector.play_ui("ui_coins")
	await _closed
	_end(panel)
	EventBus.day_summary_closed.emit()


# ---------------------------------------------------------------- 한 해 돌아보기

## 계절마다 축제 놀이를 잘했을 때 붙는 이름(잘한 정도는 Festivals.GREAT)
const FESTIVAL_HONORS := ["춤꾼", "수박씨 장사", "품평회 스타", "소원을 띄움"]


## 새해 아침: 지난해에 한 일 한 장(YearBook.review).
func show_year_review(r: Dictionary) -> void:
	var panel := _begin(&"PagePanel")
	_dim.color = DIM_NIGHT
	var tall := Platform.is_portrait()
	var vbox := _vbox(panel, 720.0, 10)
	var width := vbox.custom_minimum_size.x
	vbox.add_child(Look.hand(tr("%d년차를 돌아보며") % int(r["year"]), Look.SIZE_TITLE))
	var title := Look.hand("", 26, Look.SEAL)
	title.text = _wrap(tr("지난해의 이름: %s") % tr(String(r["title"])), title, 26, width - _Stamp.SIZE)
	vbox.add_child(title)
	vbox.add_child(_Rule.new())

	var cols := BoxContainer.new()
	cols.vertical = tall
	cols.add_theme_constant_override("separation", 14 if tall else 30)
	vbox.add_child(cols)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	cols.add_child(list)
	for row: Array in [[tr("출하로 번 돈"), Look.money(int(r["earned"]))], [tr("보낸 작물"), tr("모두 %d개") % int(r["crops"])],
			[tr("낚은 물고기"), tr("%d마리") % int(r["fish"])], [tr("주운 채집물"), tr("모두 %d개") % int(r["forage"])],
			[tr("만든 요리"), tr("%d그릇") % int(r["dishes"])], [tr("들어준 부탁"), tr("%d번") % int(r["requests"])],
			[tr("이룬 목표"), tr("%d가지") % int(r["goals"])]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		list.add_child(h)
		h.add_child(Look.body(row[0], 20))
		h.add_child(_Leader.new())
		h.add_child(Look.hand(row[1], 24))

	# 그해의 사진 세 장: 가장 많이 보낸 작물, 가장 큰 물고기, 가장 가까운 이웃
	var photos := HBoxContainer.new()
	photos.add_theme_constant_override("separation", 12)
	photos.alignment = BoxContainer.ALIGNMENT_CENTER
	cols.add_child(photos)
	var crop: StringName = r["top_crop"]
	if crop != &"":
		var it := ItemDB.item(crop)
		photos.add_child(_year_photo(it.icon, tr("으뜸 작물"), "%s ×%d" % [tr(it.display_name), int(r["top_count"])]))
	var fish: StringName = r["big_fish"]
	if fish != &"":
		var it := ItemDB.item(fish)
		photos.add_child(_year_photo(it.icon, tr("가장 큰 물고기"), "%s %dcm" % [tr(it.display_name), int(r["big_cm"])]))
	var friend: StringName = r["friend"]
	if friend != &"":
		var path := "res://assets/ui/portraits/%s.png" % friend
		var face: Texture2D = load(path) if ResourceLoader.exists(path) else null
		photos.add_child(_year_photo(face, tr("가장 가까운 이웃"), "%s ♥%d" % [tr(Relationships.npc(friend).display_name), int(r["hearts"])]))

	vbox.add_child(_Rule.new())
	var fests := GridContainer.new()
	fests.columns = 2 if tall else 4
	fests.add_theme_constant_override("h_separation", 18)
	fests.add_theme_constant_override("v_separation", 4)
	vbox.add_child(fests)
	var scores: Array = r["festivals"]
	for season in 4:
		var s: Variant = scores[season]
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		fests.add_child(cell)
		cell.add_child(Look.body(Festivals.name_of(Festivals.of_season(season)), Look.SIZE_S, Look.INK_SOFT))
		var word := tr("못 갔어요")
		if s != null:
			word = tr(FESTIVAL_HONORS[season]) if s is float and float(s) >= Festivals.GREAT else tr("함께했어요")
		cell.add_child(Look.hand(word, 22, Look.INK_SOFT if s == null else Look.INK))

	var note := Look.hand("", 22, Look.INK_SOFT)
	note.text = _wrap(tr("한 해 농사를 다 지어 봤으니 이제 진짜 농부로구나. 새해에도 땅이 너를 반길 거다. - 할아버지"), note, 22, width)
	vbox.add_child(note)
	var go := _button(tr("%d년차 시작") % (int(r["year"]) + 1), func() -> void: _closed.emit(true), &"PrimaryButton")
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.custom_minimum_size.x = 200.0
	vbox.add_child(go)
	go.grab_focus()
	_stamp_on(panel, tr("%d년차") % int(r["year"]))
	AudioDirector.play_ui("ui_quest_done")
	await _closed
	_end(panel)
	EventBus.year_review_closed.emit()


## 테두리 사진 한 장과 아래 글 두 줄
func _year_photo(texture: Texture2D, caption: String, what: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.custom_minimum_size.x = 104.0
	var card := PanelContainer.new()
	var st := PaperStyle.new()
	st.fill = Look.KRAFT_LIGHT
	st.corner = 3.0
	st.wobble = 0.6
	st.seed = absi(hash(caption)) % 50
	for side in ["left", "right", "top", "bottom"]:
		st.set("content_margin_" + side, 6)
	card.add_theme_stylebox_override("panel", st)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var pic := TextureRect.new()
	pic.texture = texture
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(98, 98)
	card.add_child(pic)
	v.add_child(card)
	for pair: Array in [[caption, Look.SIZE_S, Look.INK_SOFT], [what, Look.SIZE_M, Look.INK]]:
		var l := Look.body("", pair[1], pair[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.text = _wrap(pair[0], l, pair[1], 118.0)
		v.add_child(l)
	return v


## 왼쪽 큰 일력 한 장: 계절, 오늘 날짜 숫자, 요일, 오늘·내일 날씨, (쓰러졌으면) 쪽지.
func _calendar_page(summary: Dictionary) -> PanelContainer:
	var page := PanelContainer.new()
	page.theme_type_variation = &"CalendarPage"
	page.custom_minimum_size.x = 210.0
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	page.add_child(v)
	var season := Look.hand(tr("{year}년차 {season}").format({"year": GameClock.year, "season": GameClock.season_name()}), Look.SIZE_L, Look.INK_SOFT)
	season.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(season)
	var num := Look.hand(str(GameClock.day), 104)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(num)
	var wd := World.weekday_index()
	var day_name := Look.hand(_weekday_full(wd), Look.SIZE_XL, Look.weekday_color(wd))
	day_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(day_name)
	var gap := Control.new()
	gap.custom_minimum_size.y = 14.0
	v.add_child(gap)
	if summary.has("weather"):
		v.add_child(_weather_row(tr("오늘"), String(summary["weather"])))
		v.add_child(_weather_row(tr("내일"), String(summary.get("tomorrow", ""))))
	if summary.get("passed_out", false):
		var note := tr("너무 늦게 자서 쓰러졌어요.") + "\n" + tr("기력이 절반만 찼어요.")
		if int(summary.get("lost", 0)) > 0:
			note += "\n" + tr("%s를 잃어버렸어요.") % Look.money(int(summary["lost"]))
		var faint := Look.body("", 16, Look.SEAL)
		faint.text = _wrap(note, faint, 16, 186.0)
		var pad := MarginContainer.new()
		pad.add_theme_constant_override("margin_top", 12)
		pad.add_theme_constant_override("margin_left", 4)
		pad.add_theme_constant_override("margin_right", 4)
		pad.add_child(faint)
		v.add_child(pad)
	return page


func _weather_row(when: String, weather: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	var kind := InkIcon.Kind.SUN
	for w: StringName in [World.RAIN, World.SNOW]:
		if weather == World.weather_name(w) or tr(weather) == World.weather_name(w):
			kind = InkIcon.weather_kind(w, false)
	h.add_child(InkIcon.new(kind, 24.0))
	h.add_child(Look.hand(when, Look.SIZE_L, Look.INK_SOFT))
	h.add_child(Look.body(tr(weather), Look.SIZE_M))
	return h


func _weekday_full(index: int) -> String:
	match index:
		0:
			return tr("월요일")
		1:
			return tr("화요일")
		2:
			return tr("수요일")
		3:
			return tr("목요일")
		4:
			return tr("금요일")
		5:
			return tr("토요일")
	return tr("일요일")


## 오른쪽 출하 전표: 물건 줄(점선 이끌기), 합계, 가진 돈.
func _receipt(summary: Dictionary, lines: Array) -> PanelContainer:
	var receipt := PanelContainer.new()
	receipt.theme_type_variation = &"ReceiptPanel"
	receipt.custom_minimum_size.x = 380.0
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	receipt.add_child(v)
	v.add_child(Look.hand(tr("출하 전표"), 30))
	# 오른쪽 위에 도장이 찍히므로 그 자리를 비워 두고 줄을 나눈다.
	var sub := Look.body("", 15, Look.INK_SOFT)
	sub.text = _wrap(tr("어제 출하 상자에 넣은 물건"), sub, 15, receipt.custom_minimum_size.x - 52.0 - _Stamp.SIZE)
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6.0
	v.add_child(gap)
	if lines.is_empty():
		var none := Look.body("", Look.SIZE_M, Look.INK_SOFT)
		none.text = _wrap(tr("어제는 출하한 물건이 없어요."), none, Look.SIZE_M, 320.0)
		v.add_child(none)
	else:
		for line: Dictionary in lines:
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 6)
			v.add_child(h)
			h.add_child(Look.body("%s ×%d" % [tr(String(line["name"])), int(line["count"])], 20))
			h.add_child(_Leader.new())
			h.add_child(Look.body(Look.money(int(line["subtotal"])), 20))
		v.add_child(_Rule.new())
		var total := HBoxContainer.new()
		v.add_child(total)
		var tl := Look.hand(tr("합계"), 28)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		total.add_child(tl)
		total.add_child(Look.hand(Look.money(int(summary.get("total", 0))), 30))
	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 8.0
	v.add_child(gap2)
	var have := HBoxContainer.new()
	have.add_theme_constant_override("separation", 6)
	v.add_child(have)
	var hl := Look.body(tr("가진 돈"), Look.SIZE_M, Look.INK_SOFT)
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	have.add_child(hl)
	have.add_child(InkIcon.new(InkIcon.Kind.COIN, 20.0))
	have.add_child(Look.hand(Look.money(int(summary.get("money", 0))), 26))
	return receipt


## 전표 오른쪽 위에 빨간 "출하" 도장을 한 번 찍는다(창이 열릴 때 한 번만 움직인다).
func _stamp_on(receipt: PanelContainer, text: String = "") -> void:
	var stamp := _Stamp.new()
	stamp.text = text if text != "" else tr("출하")
	stamp.top_level = true
	stamp.z_index = z_index + 1  # 부모를 벗어나 그려지므로 창(z 8)보다 위라고 따로 알려 준다
	stamp.modulate.a = 0.0
	receipt.add_child(stamp)
	var place := func() -> void:
		stamp.global_position = receipt.global_position + Vector2(receipt.size.x - _Stamp.SIZE - 6.0, -10.0)
	receipt.item_rect_changed.connect(place)
	await get_tree().process_frame
	if not is_instance_valid(stamp):
		return
	place.call()
	stamp.scale = Vector2(1.3, 1.3)
	var tw := create_tween().set_parallel()
	tw.tween_property(stamp, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(stamp, "modulate:a", 1.0, 0.12)


# ---------------------------------------------------------------- 주민 수첩: 줄 공책

## 마을 사람별 호감도와 오늘 대화·이번 주 선물.
func open_social() -> void:
	if _open:
		return
	var panel := _begin(&"NotebookPanel")
	var vbox := _vbox(panel, NOTEBOOK_WIDTH - 76.0 - 28.0, 0)
	# 제목은 첫 줄(RULE_TOP) 위 빈칸에 쓴다.
	var title := Look.hand(tr("주민 수첩"), 32)
	title.custom_minimum_size.y = RULE_TOP - NOTE_PAD_TOP
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var ids := Relationships.npcs.keys()
	ids.sort()
	for id: StringName in ids:
		vbox.add_child(_social_row(id))
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.custom_minimum_size.y = RULE + 20.0
	vbox.add_child(foot)
	var close := _button(tr("닫기"), func() -> void: _closed.emit(false))
	close.size_flags_vertical = Control.SIZE_SHRINK_END
	foot.add_child(close)
	close.grab_focus()
	AudioDirector.play_ui("ui_open")
	_social_open = true
	await _closed
	_social_open = false
	AudioDirector.play_ui("ui_close")
	_end(panel)


## 공책 두 줄에 한 사람: 첫 줄 이름·역할과 오늘 한 일, 둘째 줄 하트. 글자는 줄 위에 앉는다.
## 이름과 역할을 한 줄에 두어 역할이 아래 사람 이름에 붙어 보이지 않게 한다.
func _social_row(id: StringName) -> VBoxContainer:
	var npc := Relationships.npc(id)
	var met := Relationships.has_met(id)
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)

	var first := _note_line(row)
	var dot := _Dot.new()
	dot.color = npc.color
	first.add_child(dot)
	var name_label := Look.hand(tr(npc.display_name) if met else "???", 28)
	first.add_child(_on_rule(name_label))
	first.add_child(_on_rule(Look.body(tr(npc.role), 16, Look.INK_SOFT), true))

	var second := _note_line(row)
	if not met:
		first.add_child(_on_rule(Look.body(tr("아직 만나지 않았어요"), 16, Look.INK_SOFT)))
		return row

	# 오늘 이야기했는지(말풍선 + 체크), 이번 주 선물 수(선물 상자 + 1/2)
	var talked := Relationships.talked_today.has(id)
	var talk := HBoxContainer.new()
	talk.add_theme_constant_override("separation", 0)
	talk.tooltip_text = tr("오늘 이야기했어요") if talked else tr("오늘은 아직 이야기하지 않았어요")
	var bubble := InkIcon.new(InkIcon.Kind.TALK, 26.0)
	bubble.filled = talked
	if not talked:
		bubble.modulate.a = 0.4
	talk.add_child(bubble)
	var check := InkIcon.new(InkIcon.Kind.CHECK, 20.0)
	check.modulate.a = 1.0 if talked else 0.0
	talk.add_child(check)
	first.add_child(_on_rule(talk))
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 10.0
	first.add_child(spacer)
	var gift := HBoxContainer.new()
	gift.add_theme_constant_override("separation", 4)
	gift.tooltip_text = tr("이번 주에 준 선물")
	gift.add_child(InkIcon.new(InkIcon.Kind.GIFT, 26.0))
	gift.add_child(Look.hand("%d/%d" % [Relationships.gifts_this_week(id), Balance.data.gifts_per_week], 24))
	first.add_child(_on_rule(gift))

	var hearts := HeartRow.new()
	hearts.heart_size = 17.0
	hearts.value = Relationships.hearts_f(id)
	second.add_child(_on_rule(hearts))
	return row


## 공책 한 줄(높이 RULE). 안의 것들이 줄보다 커도 줄 높이는 그대로라 아래 줄이 밀리지 않는다.
func _note_line(parent: Container) -> HBoxContainer:
	var holder := Control.new()
	holder.custom_minimum_size.y = RULE
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.grow_vertical = Control.GROW_DIRECTION_BEGIN
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(h)
	return h


## 줄 위에 앉힌다: 글자는 글자 아랫선(baseline)이 공책 줄 2px 위에, 그림은 줄 3px 위에 오게 한다.
func _on_rule(item: Control, expand := false) -> MarginContainer:
	var m := MarginContainer.new()
	m.size_flags_vertical = Control.SIZE_SHRINK_END
	if expand:
		m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lift := 3
	if item is Label:
		var font := item.get_theme_font("font")
		var fs := item.get_theme_font_size("font_size")
		lift = 2 - int(round(font.get_descent(fs)))
	m.add_theme_constant_override("margin_bottom", lift)
	m.add_child(item)
	return m


# ---------------------------------------------------------------- 마을 사람 대화

## 아래쪽 대화창. 누르면(클릭·탭·행동 키) 글자를 다 보이고, 한 번 더 누르면 닫힌다.
## hearts_before 를 주면 하트가 그 값에서 지금 값으로 차오른다.
func show_dialogue(npc: NpcData, text: String, hearts_before: float = -1.0) -> void:
	if _open:
		return
	var panel := _begin_talk(npc)
	var vbox := _talk_header(panel, npc, hearts_before)
	_talk_label = Look.body("", 24)
	_talk_label.text = _wrap(text, _talk_label, 24, vbox.custom_minimum_size.x - 8.0)
	_talk_label.custom_minimum_size = Vector2(0, 84)
	_talk_label.visible_ratio = 0.0
	vbox.add_child(_talk_label)
	var hint := Look.body("▼", 16, Look.INK)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vbox.add_child(hint)
	# 대화창 어디를 눌러도 넘어간다. 창이 누름을 가로채면 창 바깥을 눌러야만 넘어갔다(휴대폰에서 막힌다).
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c: Control in panel.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_typing = create_tween()
	var letters := _talk_label.text
	_said = 0
	_typing.tween_method(func(ratio: float) -> void: _type_to(ratio, letters, npc), 0.0, 1.0, maxf(text.length() * TYPE_SECONDS, 0.15))
	AudioDirector.play_ui("ui_dialog_blip")
	await _closed
	_typing = null
	_talk_label = null
	_end(panel)


## 대화창에 고를 거리를 늘어놓고 고른 번호를 돌려준다. 닫으면 -1.
func choose(npc: NpcData, text: String, options: PackedStringArray) -> int:
	if _open:
		return -1
	var panel := _begin_talk(npc)
	var vbox := _talk_header(panel, npc, -1.0)
	var label := Look.body("", 24)
	label.text = _wrap(text, label, 24, vbox.custom_minimum_size.x - 8.0)
	vbox.add_child(label)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	vbox.add_child(list)
	var first: Button
	for i in options.size():
		var b := _button(options[i], func() -> void: _chosen.emit(i), &"ChoiceButton")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		list.add_child(b)
		if first == null:
			first = b
	if first:
		first.grab_focus()
	AudioDirector.play_ui("ui_dialog_blip")
	var closer := func(_ok: bool) -> void: _chosen.emit(-1)
	_closed.connect(closer)
	var index: int = await _chosen
	_closed.disconnect(closer)
	_end(panel)
	return index


## 글자가 ratio 만큼 찍힌 모습. SAY_EVERY 글자마다 그 주민의 웅얼거림을 한 번 낸다.
func _type_to(ratio: float, letters: String, npc: NpcData) -> void:
	if not is_instance_valid(_talk_label):
		return
	_talk_label.visible_ratio = ratio
	var shown := int(ratio * letters.length())
	if shown < _said + SAY_EVERY:
		return
	# 방금 찍힌 글자들 가운데 모음이 있는 첫 글자(띄어쓰기·문장 부호에서는 쉰다)
	for i in range(_said, shown):
		if AudioDirector.vowel_of(letters[i]) != "":
			AudioDirector.say_letter(letters[i], npc)
			break
	_said = shown


## 웅얼거림 사이 글자 수(0.028초 × 4 ≒ 0.11초마다 한 번)
const SAY_EVERY := 4
var _said := 0


func _begin_talk(npc: NpcData) -> PanelContainer:
	var panel := _begin()
	_dim.color = DIM_TALK
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	# 아래 가장자리에서 조금 띄우고, 세로 화면에서는 터치 버튼 위로 올린다.
	panel.offset_bottom = -(300.0 if Platform.is_portrait() else 28.0)
	panel.offset_top = panel.offset_bottom
	var shift := _portrait(panel, npc)
	_name_tab(panel, npc, shift)
	return panel


## 말하는 사람 얼굴: 흰 테두리 사진 한 장이 대화창 왼쪽 위에 비스듬히 꽂혀 있다.
## 그림은 assets/ui/portraits/<id>.png. 없으면 아무것도 안 하고 0 을 돌려준다(이름표를 옮길 거리).
func _portrait(panel: PanelContainer, npc: NpcData) -> float:
	var path := "res://assets/ui/portraits/%s.png" % npc.id
	if not ResourceLoader.exists(path):
		return 0.0
	var small := get_viewport_rect().size.y < 560.0
	var side := 112.0 if small else 168.0
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := PaperStyle.new()
	st.fill = Look.PAGE
	st.corner = 3.0
	st.wobble = 0.6
	st.seed = 5
	st.content_margin_left = 7
	st.content_margin_right = 7
	st.content_margin_top = 7
	st.content_margin_bottom = 7
	card.add_theme_stylebox_override("panel", st)
	var pic := TextureRect.new()
	pic.texture = load(path)
	pic.custom_minimum_size = Vector2(side, side)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(pic)
	add_child(card)
	card.rotation_degrees = -3.0
	var place := func() -> void:
		if is_instance_valid(card):
			card.reset_size()
			card.pivot_offset = card.size * 0.5
			card.position = panel.position + Vector2(18.0, -card.size.y + 30.0)
	panel.item_rect_changed.connect(place)
	panel.tree_exiting.connect(card.queue_free)
	place.call_deferred()
	# 들어올 때 살짝 올라오며 나타난다
	card.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(card, "modulate:a", 1.0, 0.18)
	return side + 14.0 + 18.0


## 말하는 사람 색 이름표. 대화창 종이 뒤에 그려서 윗부분만 보인다(서류철 견출지처럼).
func _name_tab(panel: PanelContainer, npc: NpcData, shift: float = 0.0) -> void:
	var tab := PanelContainer.new()
	tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := PaperStyle.new()
	st.fill = npc.color
	st.corner = 8.0
	st.shadow = Color(0, 0, 0, 0)
	st.wobble = 0.5
	st.seed = 11
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 2
	st.content_margin_bottom = 16
	tab.add_theme_stylebox_override("panel", st)
	tab.add_child(Look.hand(tr(npc.display_name), 28, Look.text_on(npc.color)))
	add_child(tab)
	move_child(tab, panel.get_index())
	var place := func() -> void:
		if is_instance_valid(tab):
			tab.reset_size()
			tab.position = panel.position + Vector2(30.0 + shift, -tab.size.y + 16.0)
	panel.item_rect_changed.connect(place)
	panel.tree_exiting.connect(tab.queue_free)
	place.call_deferred()


func _talk_header(panel: PanelContainer, npc: NpcData, hearts_before: float) -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.custom_minimum_size.x = minf(TALK_MAX_WIDTH, get_viewport_rect().size.x - 48.0) - 52.0
	panel.add_child(vbox)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(row)
	var hearts := HeartRow.new()
	hearts.heart_size = 17.0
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


## 일지에서는 위아래(패드 십자키·스틱, 방향키)로 목표 목록을 굴린다. 포커스 이동보다 먼저 받는다.
func _input(event: InputEvent) -> void:
	if not _journal_open or _journal_scroll == null:
		return
	var dir := 0
	if event.is_action_pressed(&"ui_down", true):
		dir = 1
	elif event.is_action_pressed(&"ui_up", true):
		dir = -1
	if dir != 0:
		_journal_scroll.scroll_vertical += dir * 64
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		# 창이 없을 때 메뉴 키(Esc)는 메뉴를 연다.
		if event.is_action_pressed(&"menu") and not World.is_busy() and GameClock.running:
			get_viewport().set_input_as_handled()
			open_menu()
		return
	if _talk_label and (event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"use_tool")):
		_advance()
		get_viewport().set_input_as_handled()
		return
	# 메뉴 키(Esc·Start)나 패드 B(ui_cancel)로 창을 닫는다. 가방·일지·수첩은 연 키로도 닫는다.
	if event.is_action_pressed(&"menu") or event.is_action_pressed(&"ui_cancel") or (_bag_open and event.is_action_pressed(&"bag")) or (_journal_open and event.is_action_pressed(&"journal")) or (_social_open and event.is_action_pressed(&"notebook")):
		_closed.emit(false)
		_menu_closed.emit(null)
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- 가방

## 가방 24칸(맨 윗줄 8칸이 핫바). 칸을 누르고 다른 칸을 누르면 자리를 바꾼다.
## bin 을 주면 출하 모드: 칸을 누르면 그 칸을 통째로 출하 상자에 넣는다.
func open_bag(bin: Node = null) -> void:
	if _open:
		return
	var ship := bin != null
	var panel := _begin(&"PagePanel")
	_bag_open = true
	var vbox := _vbox(panel, 640.0, 10)
	var head := HBoxContainer.new()
	vbox.add_child(head)
	var title := Look.hand(tr("출하 상자") if ship else tr("가방"), Look.SIZE_TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var money_row := HBoxContainer.new()
	money_row.add_theme_constant_override("separation", 6)
	money_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(money_row)
	money_row.add_child(InkIcon.new(InkIcon.Kind.COIN, 20.0))
	var money := Look.hand("", 26)
	money_row.add_child(money)
	var hint := Look.body(tr("누르면 그 칸을 통째로 넣어요. 돈은 내일 아침에 들어와요.") if ship else tr("칸을 고른 뒤 다른 칸을 누르면 자리를 바꿔요. 맨 윗줄은 손에 드는 칸이에요."), Look.SIZE_S, Look.INK_SOFT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(hint)

	var cell := clampf((vbox.custom_minimum_size.x - 7 * 6.0) / 8.0, 44.0, 70.0)
	var grids: Array[GridContainer] = []
	for row in 2:
		var g := GridContainer.new()
		g.columns = 8
		g.add_theme_constant_override("h_separation", 6)
		g.add_theme_constant_override("v_separation", 6)
		vbox.add_child(g)
		grids.append(g)
		if row == 0:
			vbox.add_child(_Dashed.new())
	var buttons: Array[Button] = []
	var picked := [-1]
	var info := Look.body("", Look.SIZE_M)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.y = 30
	# 람다는 지역 변수를 만들 때 값으로 잡으므로, 나중에 채울 새로 고침 함수는 배열에 담아 넘긴다.
	var refresh := [Callable()]
	for i in Inventory.SIZE:
		var b := _bag_slot(cell)
		(grids[0] if i < Inventory.HOTBAR_SIZE else grids[1]).add_child(b)
		buttons.append(b)
		b.pressed.connect(func() -> void:
			if ship:
				if bin.call("ship_slot", i):
					refresh[0].call()
				return
			if picked[0] < 0:
				if Inventory.item_at(i) != null:
					picked[0] = i
					AudioDirector.play_ui("ui_click")
			else:
				if picked[0] != i:
					Inventory.swap(picked[0], i)
					AudioDirector.play_ui("ui_hotbar_select")
				picked[0] = -1
			refresh[0].call())
		b.focus_entered.connect(func() -> void: refresh[0].call())
		b.mouse_entered.connect(func() -> void:
			b.grab_focus())

	vbox.add_child(info)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	actions.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(actions)
	var eat := _button(tr("먹기"), func() -> void:
		var target := _bag_focus(buttons, picked[0])
		if target >= 0 and PlayerState.eat(target):
			refresh[0].call())
	var ship_all := _button(tr("작물 모두 넣기"), func() -> void:
		for i in Inventory.sellable_slots():
			if Inventory.item_at(i).kind == ItemData.Kind.PRODUCE:
				bin.call("ship_slot", i)
		refresh[0].call())
	var close := _button(tr("닫기"), func() -> void: _menu_closed.emit(null))
	if ship:
		actions.add_child(ship_all)
	else:
		actions.add_child(eat)
	actions.add_child(close)

	refresh[0] = func() -> void:
		var focus := _bag_focus(buttons, picked[0])
		for i in buttons.size():
			_bag_fill(buttons[i], i, i == picked[0], ship)
		if ship:
			money.text = "+" + Look.number(int(bin.call("pending_total")))
		else:
			money.text = Look.number(PlayerState.money)
		var it := Inventory.item_at(focus) if focus >= 0 else null
		var parts := PackedStringArray()
		if it:
			parts.append(tr(it.display_name))
			if it.sell_price > 0 and it.kind != ItemData.Kind.TOOL:
				parts.append(tr("팔면 %sG") % Look.number(it.sell_price))
			var gain := PlayerState.eat_energy(it)
			if gain > 0:
				parts.append(tr("먹으면 기력 +%d") % gain)
		info.text = "  ·  ".join(parts)
		eat.disabled = it == null or PlayerState.eat_energy(it) <= 0
		var any_produce := Inventory.sellable_slots().any(func(i: int) -> bool: return Inventory.item_at(i).kind == ItemData.Kind.PRODUCE)
		ship_all.disabled = not any_produce
	refresh[0].call()
	buttons[clampi(Inventory.selected, 0, buttons.size() - 1)].grab_focus()
	AudioDirector.play_ui("ui_open")
	await _menu_closed
	_bag_open = false
	_end(panel)
	AudioDirector.play_ui("ui_close")


## 보관 상자: 위는 상자 36칸, 아래는 가방 24칸. 칸을 누르면 그 칸이 통째로 반대쪽으로 간다.
func open_chest(chest: Node) -> void:
	if _open:
		return
	var panel := _begin(&"PagePanel")
	_bag_open = true
	var vbox := _vbox(panel, 640.0, 8)
	var head := HBoxContainer.new()
	vbox.add_child(head)
	var title := Look.hand(tr("보관 상자"), Look.SIZE_XL)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var hint := Look.body(tr("칸을 누르면 상자와 가방 사이로 옮겨요"), Look.SIZE_S, Look.INK_SOFT)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(hint)
	var cell := clampf((vbox.custom_minimum_size.x - 8 * 6.0) / 9.0, 40.0, 60.0)
	var top := GridContainer.new()
	top.columns = 9
	top.add_theme_constant_override("h_separation", 6)
	top.add_theme_constant_override("v_separation", 6)
	vbox.add_child(top)
	vbox.add_child(_Dashed.new())
	vbox.add_child(Look.hand(tr("가방"), Look.SIZE_M, Look.INK_SOFT))
	var bottom := GridContainer.new()
	bottom.columns = 8
	bottom.add_theme_constant_override("h_separation", 6)
	bottom.add_theme_constant_override("v_separation", 6)
	vbox.add_child(bottom)
	var refresh := [Callable()]
	var chest_buttons: Array[Button] = []
	var bag_buttons: Array[Button] = []
	for i in (chest.get("slots") as Array).size():
		var b := _bag_slot(cell)
		top.add_child(b)
		chest_buttons.append(b)
		b.pressed.connect(func() -> void:
			if chest.take_to_bag(i):
				AudioDirector.play_ui("ui_hotbar_select")
			refresh[0].call())
		b.mouse_entered.connect(b.grab_focus)
	for i in Inventory.SIZE:
		var b := _bag_slot(cell)
		bottom.add_child(b)
		bag_buttons.append(b)
		b.pressed.connect(func() -> void:
			var it := Inventory.item_at(i)
			if it and it.kind == ItemData.Kind.TOOL:
				EventBus.toast.emit(tr("도구는 가방에 두세요"))
				AudioDirector.play_ui("ui_error")
				return
			if chest.put_from_bag(i):
				AudioDirector.play_ui("ui_hotbar_select")
			refresh[0].call())
		b.mouse_entered.connect(b.grab_focus)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	actions.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(actions)
	actions.add_child(_button(tr("같은 물건 넣기"), func() -> void:
		if chest.put_matching() > 0:
			AudioDirector.play_ui("ui_hotbar_select")
		refresh[0].call()))
	actions.add_child(_button(tr("닫기"), func() -> void: _menu_closed.emit(null)))
	refresh[0] = func() -> void:
		for i in chest_buttons.size():
			var b := chest_buttons[i]
			var it: ItemData = chest.item_at(i)
			var pic: TextureRect = b.get_node("Picture")
			pic.texture = it.icon if it else null
			(b.get_node("Count") as Label).text = str(chest.count_at(i)) if it and it.is_stackable() else ""
		for i in bag_buttons.size():
			_bag_fill(bag_buttons[i], i, false, false)
	refresh[0].call()
	bag_buttons[0].grab_focus()
	AudioDirector.play_ui("ui_open")
	await _menu_closed
	_bag_open = false
	_end(panel)
	AudioDirector.play_sfx("sfx_chest_open", -6.0)


## 지금 보는 칸: 고른 칸이 있으면 그 칸, 아니면 초점이 있는 칸.
func _bag_focus(buttons: Array[Button], picked: int) -> int:
	if picked >= 0:
		return picked
	var f := get_viewport().gui_get_focus_owner()
	return buttons.find(f)


func _bag_slot(cell: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(cell, cell)
	b.clip_contents = true
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Look.PAGE if state != "hover" else Look.PAGE.lerp(Look.KRAFT_LIGHT, 0.5)
		sb.set_border_width_all(2)
		sb.border_color = Color(Look.INK, 0.55)
		sb.set_corner_radius_all(6)
		b.add_theme_stylebox_override(state, sb)
	# 키보드·패드로 고르는 칸: 굵은 먹 테두리(고른 칸의 빨간 테두리와 겹쳐도 보이게 바깥으로)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_border_width_all(3)
	focus.border_color = Look.INK
	focus.set_corner_radius_all(8)
	focus.set_expand_margin_all(3)
	b.add_theme_stylebox_override("focus", focus)
	var pic := TextureRect.new()
	pic.name = "Picture"
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.position = Vector2(5, 4)
	pic.size = Vector2(cell - 10, cell - 10)
	b.add_child(pic)
	var count := Look.hand("", Look.SIZE_M)
	count.name = "Count"
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count.add_theme_color_override("font_outline_color", Look.PAGE)
	count.add_theme_constant_override("outline_size", 6)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.position = Vector2(0, cell - 24)
	count.size = Vector2(cell - 4, 22)
	b.add_child(count)
	return b


func _bag_fill(b: Button, i: int, picked: bool, ship: bool) -> void:
	var it := Inventory.item_at(i)
	var pic: TextureRect = b.get_node("Picture")
	var count: Label = b.get_node("Count")
	pic.texture = it.icon if it else null
	var sellable := it != null and it.sell_price > 0 and it.kind != ItemData.Kind.TOOL
	pic.modulate = Color(1, 1, 1, 0.35) if ship and it != null and not sellable else Color.WHITE
	if it == null:
		count.text = ""
	elif it.tool == ItemData.Tool.WATERING_CAN:
		count.text = str(PlayerState.water)
	elif it.is_stackable():
		count.text = str(Inventory.count_at(i))
	else:
		count.text = ""
	for state in ["normal", "hover", "pressed"]:
		var sb: StyleBoxFlat = b.get_theme_stylebox(state)
		sb.border_color = Look.SEAL if picked else Color(Look.INK, 0.55)
		sb.set_border_width_all(4 if picked else 2)
		var bg := Look.PAGE.lerp(Look.KRAFT_LIGHT, 0.35) if i < Inventory.HOTBAR_SIZE else Look.PAGE
		sb.bg_color = bg.lerp(Look.KRAFT_LIGHT, 0.5) if state == "hover" else bg


# ---------------------------------------------------------------- 농장 일지

## 도감에서 아직 못 낚은 물고기가 언제 나오는지(계절·때·날씨)
func _fish_hint(id: StringName) -> String:
	var f: Dictionary = Fishing.FISH.get(id, {})
	if f.is_empty():
		return ""
	if id == &"golden_carp":
		return tr("언제든 아주 드물게")
	var names := [tr("봄"), tr("여름"), tr("가을"), tr("겨울")]
	var seasons := PackedStringArray()
	for s: int in f["seasons"]:
		seasons.append(names[s])
	var when := "·".join(seasons)
	if f.get("rain", false):
		when += " " + tr("비 오는 날")
	elif f.get("rain_any", false):
		when += " " + tr("밤이나 비 오는 날")
	elif int(f["hours"][1]) <= 12:
		when += " " + tr("아침")
	elif int(f["hours"][1]) <= 18:
		when += " " + tr("낮")
	return when


## 농장 일지: 왼쪽은 목표(이루면 바로 보상), 오른쪽은 작물 출하 도감.
func open_journal() -> void:
	if _open:
		return
	get_tree().call_group(&"tutorial", &"note", &"journal")
	var panel := _begin(&"PagePanel")
	# 낮고 넓은 화면(가로 휴대폰)에서는 도감을 옆으로 넓혀 높이를 줄인다.
	var low := get_viewport_rect().size.y < 640.0
	var vbox := _vbox(panel, 1080.0 if low else 900.0, 10)
	var head := HBoxContainer.new()
	vbox.add_child(head)
	var title := Look.hand(tr("농장 일지"), Look.SIZE_TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(Look.body(tr("출하로 번 돈 %sG") % Look.number(Journal.total_earned), Look.SIZE_M, Look.INK_SOFT))
	# 세로 화면에서는 목표 위, 도감·일정 아래로 쌓는다(가로로 두면 화면 밖으로 넘친다).
	var portrait := Platform.is_portrait()
	var cols: BoxContainer = VBoxContainer.new() if portrait else HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14 if portrait else 26)
	vbox.add_child(cols)

	var goals := VBoxContainer.new()
	goals.add_theme_constant_override("separation", 2)
	goals.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(goals)
	goals.add_child(Look.hand(tr("목표"), Look.SIZE_L, Look.INK_SOFT))
	# 목표가 많아 화면을 넘으므로 목록만 굴린다(이룬 것은 아래로).
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 330.0 if portrait else (340.0 if low else 440.0)
	goals.add_child(scroll)
	_journal_scroll = scroll
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var order: Array = Journal.GOALS.keys().filter(func(g: StringName) -> bool: return not Journal.done.has(g))
	order.append_array(Journal.GOALS.keys().filter(func(g: StringName) -> bool: return Journal.done.has(g)))
	for id: StringName in order:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		list.add_child(row)
		var ok := Journal.done.has(id)
		var mark := InkIcon.new(InkIcon.Kind.CHECK if ok else InkIcon.Kind.KEY, 20.0)
		if not ok:
			mark.modulate.a = 0.35
		row.add_child(mark)
		var label := Look.body(tr(Journal.GOALS[id][0]), Look.SIZE_M, Look.INK_SOFT if ok else Look.INK)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var t := Journal.target(id)
		if not ok and t > 1:
			row.add_child(Look.body("%s/%s" % [Look.number(mini(Journal.progress(id), t)), Look.number(t)], Look.SIZE_S, Look.INK_SOFT))
		row.add_child(InkIcon.new(InkIcon.Kind.COIN, 16.0))
		row.add_child(Look.hand(Look.number(Journal.reward(id)), 20, Look.INK_SOFT if ok else Look.INK))

	var book := VBoxContainer.new()
	book.add_theme_constant_override("separation", 6)
	cols.add_child(book)
	var items := Journal.crop_items()
	var forage := Forage.all_items()
	var fish := Fishing.all_fish()
	book.add_child(Look.hand(tr("도감: 작물 %d/%d · 채집 %d/%d · 물고기 %d/%d") % [Journal.shipped.size(), items.size(), Forage.found.size(), forage.size(), Fishing.kinds(), fish.size()], Look.SIZE_M, Look.INK_SOFT))
	var grid := GridContainer.new()
	# 가로 화면은 높이가 빠듯해 6칸(30가지 → 5줄)으로 둔다.
	grid.columns = clampi(int((vbox.custom_minimum_size.x + 6.0) / 54.0), 5, 10) if portrait else (8 if low else 6)
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	book.add_child(grid)
	var name_line := Look.body("", Look.SIZE_S, Look.INK_SOFT)
	name_line.custom_minimum_size.x = grid.columns * 54.0
	name_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var entries: Array = []
	for it in items:
		entries.append([it, int(Journal.shipped.get(it.id, 0)), true])
	for id: StringName in forage:
		entries.append([ItemDB.item(id), int(Forage.found.get(id, 0)), false])
	for id: StringName in fish:
		entries.append([ItemDB.item(id), Fishing.count_of(id), &"fish"])
	for e: Array in entries:
		var it: ItemData = e[0]
		var n: int = e[1]
		var cell := _bag_slot(48.0)
		cell.focus_mode = Control.FOCUS_ALL
		var pic: TextureRect = cell.get_node("Picture")
		pic.texture = it.icon
		pic.modulate = Color.WHITE if n > 0 else Color(0.1, 0.12, 0.1, 0.35)
		(cell.get_node("Count") as Label).text = Look.number(n) if n > 0 else ""
		var text := ""
		if typeof(e[2]) == TYPE_STRING_NAME:
			# 물고기: 낚은 수와 가장 큰 기록, 못 낚았으면 언제 나오는지 힌트
			text = (tr(it.display_name) + "  ·  " + tr("%s마리, 가장 큰 것 %dcm") % [Look.number(n), Fishing.best_of(it.id)]) if n > 0 else tr("아직 낚지 않았어요") + "  ·  " + _fish_hint(it.id)
		else:
			var done_text := tr("%s개 출하") if e[2] else tr("%s개 주움")
			text = (tr(it.display_name) + "  ·  " + done_text % Look.number(n)) if n > 0 else (tr("아직 출하하지 않았어요") if e[2] else tr("아직 줍지 않았어요"))
		cell.focus_entered.connect(func() -> void: name_line.text = text)
		cell.mouse_entered.connect(func() -> void: name_line.text = text)
		grid.add_child(cell)
	book.add_child(name_line)
	# 이번 계절 남은 일정
	book.add_child(Look.hand(tr("이번 계절 일정"), Look.SIZE_L, Look.INK_SOFT))
	for e: Array in Journal.upcoming(4 if low else 5):
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 8)
		var when := tr("오늘") if int(e[0]) == GameClock.day else tr("{day}일").format({"day": int(e[0])})
		var d := Look.hand(when, 20, Look.SEAL if int(e[0]) == GameClock.day else Look.INK)
		d.custom_minimum_size.x = 44
		r.add_child(d)
		var t := Look.body(e[1], Look.SIZE_S)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size.x = 200
		r.add_child(t)
		book.add_child(r)

	var close := _button(tr("닫기"), func() -> void: _menu_closed.emit(null))
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	vbox.add_child(close)
	close.grab_focus()
	_journal_open = true
	AudioDirector.play_ui("ui_open")
	await _menu_closed
	_journal_open = false
	_journal_scroll = null
	_end(panel)
	AudioDirector.play_ui("ui_close")


# ---------------------------------------------------------------- 게시판

## 마을 게시판: 주민 부탁을 보고 물건을 건넨다(Requests).
func open_board() -> void:
	if _open:
		return
	var panel := _begin(&"PagePanel")
	var vbox := _vbox(panel, 560.0, 10)
	vbox.add_child(Look.hand(tr("마을 게시판"), Look.SIZE_TITLE))
	var first: Button = null
	# 큰 주문까지 붙으면 길어지므로 목록만 굴린다.
	var page := vbox
	vbox = _scroll_area(panel, page, 10)
	if not Requests.big.is_empty():
		first = _big_order(vbox)
	if Requests.active.is_empty():
		if not Requests.big.is_empty():
			vbox.add_child(_Dashed.new())
		var none := Look.body(tr("지금은 붙은 부탁이 없어요. 1·8·15·22일에 새 부탁이 붙어요."), Look.SIZE_M, Look.INK_SOFT)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(none)
	for i in Requests.active.size():
		var r: Dictionary = Requests.active[i]
		var npc := Relationships.npc(r["npc"])
		var item := ItemDB.item(r["item"])
		if npc == null or item == null:
			continue
		vbox.add_child(_Dashed.new())
		# 첫 줄: 누가, 무슨 말로
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 12)
		vbox.add_child(head)
		head.add_child(Look.hand(tr(npc.display_name), Look.SIZE_L, npc.color.darkened(0.25)))
		var line := Look.body(Requests.line_of(r), Look.SIZE_S, Look.INK_SOFT)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(line)
		# 둘째 줄: 물건·기한, 보상, 건네기
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		vbox.add_child(row)
		var icon := TextureRect.new()
		icon.texture = item.icon
		icon.custom_minimum_size = Vector2(40, 40)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", -2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		var have := Inventory.count_of(r["item"])
		col.add_child(Look.body(tr("%s %d개 (가진 것 %d)") % [tr(item.display_name), r["count"], have], Look.SIZE_M))
		var left := Requests.days_left(r)
		col.add_child(Look.body(tr("기한 %d일 남음") % left, Look.SIZE_S, Look.SEAL if left <= 2 else Look.INK_SOFT))
		row.add_child(InkIcon.new(InkIcon.Kind.COIN, 18.0))
		row.add_child(Look.hand(Look.number(Requests.reward_of(r)), 24))
		var give := _button(tr("건네기"), func() -> void: _menu_closed.emit(i))
		give.disabled = not Requests.can_deliver(r)
		give.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(give)
		if first == null and not give.disabled:
			first = give
	page.add_child(_Dashed.new())
	var close := _button(tr("닫기"), func() -> void: _menu_closed.emit(-1))
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	page.add_child(close)
	(first if first else close).grab_focus()
	AudioDirector.play_ui("ui_open")
	var picked: Variant = await _menu_closed
	_end(panel)
	if picked is int and picked == BIG_PICK:
		_give_big()
	elif picked is int and picked >= 0 and picked < Requests.active.size():
		var r: Dictionary = Requests.active[picked]
		var npc := Relationships.npc(r["npc"])
		var reward := Requests.reward_of(r)
		if Requests.deliver(picked):
			AudioDirector.play_ui("ui_quest_done")
			EventBus.toast.emit(tr("%s의 부탁을 들어줬어요! +%sG") % [tr(npc.display_name), Look.number(reward)])
	else:
		AudioDirector.play_ui("ui_close")


const BIG_PICK := 1000


## 게시판 맨 위의 큰 주문: 세 가지를 얼마나 모았는지와 선물. 지금 건넬 것이 있으면 그 단추를 돌려준다.
func _big_order(vbox: VBoxContainer) -> Button:
	var big := Requests.big
	var npc := Relationships.npc(big["npc"])
	vbox.add_child(_Dashed.new())
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	vbox.add_child(head)
	head.add_child(Look.hand(tr("이번 계절의 큰 주문"), Look.SIZE_L, Look.SEAL))
	var left := Requests.big_days_left()
	var due := Look.body(tr("기한 %d일 남음") % left, Look.SIZE_S, Look.SEAL if left <= 5 else Look.INK_SOFT)
	due.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	due.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	due.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(due)
	var line := Look.body("%s: %s" % [tr(npc.display_name), Requests.big_line()], Look.SIZE_S, Look.INK_SOFT)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(line)
	for p: Dictionary in big["parts"]:
		var item := ItemDB.item(p["item"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		vbox.add_child(row)
		row.add_child(_item_icon(item, 34.0))
		var name_label := Look.body(tr(item.display_name), Look.SIZE_M)
		name_label.custom_minimum_size.x = 130.0
		row.add_child(name_label)
		var bar := ProgressBar.new()
		bar.max_value = int(p["count"])
		bar.value = int(p["got"])
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(60, 14)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		var full := int(p["got"]) >= int(p["count"])
		var count := Look.body("%d/%d" % [p["got"], p["count"]], Look.SIZE_M, Look.SPROUT.darkened(0.3) if full else Look.INK)
		count.custom_minimum_size.x = 58.0
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(count)
		var have := Look.body(tr("다 모음") if full else tr("가진 것 %d") % Inventory.count_of(p["item"]), Look.SIZE_S, Look.INK_SOFT)
		have.custom_minimum_size.x = 84.0
		have.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(have)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	vbox.add_child(foot)
	var gift := ItemDB.item(Requests.big_gift())
	foot.add_child(_item_icon(gift, 44.0))
	var gift_label := Look.body(tr("선물: %s") % tr(gift.display_name), Look.SIZE_M)
	gift_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(gift_label)
	foot.add_child(InkIcon.new(InkIcon.Kind.COIN, 18.0))
	foot.add_child(Look.hand(Look.number(Requests.big_reward()), 24))
	var ready := Requests.big_ready()
	var give := _button(tr("%d개 건네기") % ready if ready > 0 else tr("건네기"), func() -> void: _menu_closed.emit(BIG_PICK))
	give.disabled = ready == 0
	give.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(give)
	return give if ready > 0 else null


func _item_icon(item: ItemData, size: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = item.icon
	icon.custom_minimum_size = Vector2(size, size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return icon


func _give_big() -> void:
	var npc := Relationships.npc(Requests.big["npc"])
	var reward := Requests.big_reward()
	var n := Requests.give_big()
	if n == 0:
		return
	if Requests.big.is_empty():
		AudioDirector.play_ui("ui_quest_done")
		EventBus.toast.emit(tr("큰 주문을 다 채웠어요! +%sG") % Look.number(reward))
		EventBus.toast.emit(tr("%s의 선물은 내일 아침 편지로 와요") % tr(npc.display_name))
	else:
		AudioDirector.play_ui("ui_coins")
		EventBus.toast.emit(tr("큰 주문에 %d개를 보탰어요") % n)


## 바우의 물건 만들기(PlayerState.CRAFTS). 만들고 나면 창이 그대로 남아 더 만들 수 있다.
func open_crafts(npc: NpcData) -> void:
	while not _open:
		var picked: Variant = await _crafts_page(npc)
		if not (picked is StringName):
			AudioDirector.play_ui("ui_close")
			return
		if PlayerState.craft(picked):
			AudioDirector.play_sfx("sfx_tool_upgrade")
			EventBus.toast.emit(tr("%s을(를) 하나 만들었어요") % tr(ItemDB.item(picked).display_name))


func _crafts_page(npc: NpcData) -> Variant:
	var panel := _begin(&"PagePanel")
	var vbox := _vbox(panel, 580.0, 10)
	vbox.add_child(Look.hand(tr("물건 만들기"), Look.SIZE_TITLE))
	var sub := Look.body(tr("%s에게 돈과 재료를 주면 만들어 줘요.") % tr(npc.display_name), Look.SIZE_S, Look.INK_SOFT)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(sub)
	var first: Button = null
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = minf(92.0 * PlayerState.CRAFTS.size(), get_viewport_rect().size.y - 280.0)
	vbox.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	for id: StringName in PlayerState.CRAFTS:
		var c: Dictionary = PlayerState.CRAFTS[id]
		var item := ItemDB.item(id)
		if item == null:
			continue
		if list.get_child_count() > 0:
			list.add_child(_Dashed.new())
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		list.add_child(row)
		var icon := TextureRect.new()
		icon.texture = item.icon
		icon.custom_minimum_size = Vector2(48, 48)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		row.add_child(col)
		col.add_child(Look.hand("%s  (%s)" % [tr(item.display_name), tr("가진 것 %d") % Inventory.count_of(id)], Look.SIZE_L))
		var what := Look.body(tr(c["text"]), Look.SIZE_S, Look.INK_SOFT)
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(what)
		var right := VBoxContainer.new()
		right.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(right)
		var price := HBoxContainer.new()
		price.add_theme_constant_override("separation", 6)
		price.alignment = BoxContainer.ALIGNMENT_END
		right.add_child(price)
		price.add_child(InkIcon.new(InkIcon.Kind.COIN, 18.0))
		price.add_child(Look.hand(Look.number(c["cost"]), 24, Look.INK if PlayerState.money >= int(c["cost"]) else Look.SEAL))
		for mat_id: StringName in c["items"]:
			var mat := ItemDB.item(mat_id)
			var need := int(c["items"][mat_id])
			var have := Inventory.count_of(mat_id)
			var mi := TextureRect.new()
			mi.texture = mat.icon
			mi.custom_minimum_size = Vector2(24, 24)
			mi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			mi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			price.add_child(mi)
			price.add_child(Look.hand("%d/%d" % [have, need], 24, Look.INK if have >= need else Look.SEAL))
		var go := _button(tr("만들기"), func() -> void: _menu_closed.emit(id))
		go.disabled = not PlayerState.can_craft(id)
		go.size_flags_horizontal = Control.SIZE_SHRINK_END
		right.add_child(go)
		if first == null and not go.disabled:
			first = go
	vbox.add_child(_Dashed.new())
	var close := _button(tr("닫기"), func() -> void: _menu_closed.emit(null))
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	vbox.add_child(close)
	(first if first else close).grab_focus()
	AudioDirector.play_ui("ui_open")
	var picked: Variant = await _menu_closed
	_end(panel)
	return picked


## 바우의 건물 짓기: 돈과 재료를 맡기면 며칠 밤 뒤 다 지어진다(Buildings.LIST, 지금은 온실).
func open_buildings(npc: NpcData) -> void:
	if _open:
		return
	var panel := _begin(&"PagePanel")
	var vbox := _vbox(panel, 580.0, 10)
	vbox.add_child(Look.hand(tr("건물 짓기"), Look.SIZE_TITLE))
	var sub := Look.body(tr("%s에게 돈과 재료를 맡기면 며칠 뒤 다 지어 줘요.") % tr(npc.display_name), Look.SIZE_S, Look.INK_SOFT)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(sub)
	var first: Button = null
	for id: StringName in Buildings.LIST:
		var b: Dictionary = Buildings.LIST[id]
		vbox.add_child(_Dashed.new())
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		vbox.add_child(row)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		row.add_child(col)
		col.add_child(Look.hand(tr(b["name"]), Look.SIZE_L))
		var what := Look.body(tr(b["text"]), Look.SIZE_S, Look.INK_SOFT)
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(what)
		var right := VBoxContainer.new()
		right.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(right)
		if Buildings.is_built(id):
			right.add_child(Look.hand(tr("다 지었어요"), Look.SIZE_M, Look.SEAL))
			continue
		if Buildings.is_pending(id):
			right.add_child(Look.hand(tr("짓는 중 (%d밤 남음)") % Buildings.days_left(id), Look.SIZE_M, Look.SEAL))
			continue
		var price := HBoxContainer.new()
		price.add_theme_constant_override("separation", 6)
		price.alignment = BoxContainer.ALIGNMENT_END
		right.add_child(price)
		price.add_child(InkIcon.new(InkIcon.Kind.COIN, 18.0))
		price.add_child(Look.hand(Look.number(b["cost"]), 24, Look.INK if PlayerState.money >= int(b["cost"]) else Look.SEAL))
		var mats := HBoxContainer.new()
		mats.add_theme_constant_override("separation", 6)
		mats.alignment = BoxContainer.ALIGNMENT_END
		right.add_child(mats)
		for mat_id: StringName in b["items"]:
			var mat := ItemDB.item(mat_id)
			var need := int(b["items"][mat_id])
			var have := Inventory.count_of(mat_id)
			var mi := TextureRect.new()
			mi.texture = mat.icon
			mi.custom_minimum_size = Vector2(24, 24)
			mi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			mi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			mats.add_child(mi)
			mats.add_child(Look.hand("%d/%d" % [have, need], 24, Look.INK if have >= need else Look.SEAL))
		var go := _button(tr("맡기기"), func() -> void: _menu_closed.emit(id))
		go.disabled = not Buildings.can_order(id)
		go.size_flags_horizontal = Control.SIZE_SHRINK_END
		right.add_child(go)
		if first == null and not go.disabled:
			first = go
	var tip := Look.body(tr("나무와 돌은 잡화점에서도 팔아요."), Look.SIZE_S, Look.INK_SOFT)
	vbox.add_child(tip)
	vbox.add_child(_Dashed.new())
	var close := _button(tr("닫기"), func() -> void: _menu_closed.emit(null))
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	vbox.add_child(close)
	(first if first else close).grab_focus()
	AudioDirector.play_ui("ui_open")
	var picked: Variant = await _menu_closed
	_end(panel)
	if picked is StringName and Buildings.order(picked):
		AudioDirector.play_sfx("sfx_tool_upgrade")
		var b: Dictionary = Buildings.LIST[picked]
		EventBus.toast.emit(tr("바우가 %s을(를) 짓기 시작했어요. %d밤 뒤면 다 지어요") % [tr(b["name"]), int(b["days"])])
	else:
		AudioDirector.play_ui("ui_close")


## 바우의 도구 손보기: 돈과 재료를 내고 도구를 한 단계 올린다(PlayerState.UPGRADES, UPGRADES_3).
func open_upgrades(npc: NpcData) -> void:
	if _open:
		return
	var panel := _begin(&"PagePanel")
	var vbox := _vbox(panel, 580.0, 10)
	vbox.add_child(Look.hand(tr("도구 손보기"), Look.SIZE_TITLE))
	var sub := Look.body(tr("%s에게 돈과 재료를 맡기면 바로 손봐 줘요.") % tr(npc.display_name), Look.SIZE_S, Look.INK_SOFT)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(sub)
	var page := vbox
	vbox = _scroll_area(panel, page, 10)
	var first: Button = null
	for id: StringName in PlayerState.UPGRADES:
		# 다음에 손볼 내용(2단계 → 3단계면 "한 번 더"). 다 손봤으면 마지막 단계의 설명을 보여 준다.
		var level := PlayerState.tool_level(id)
		var done := level >= PlayerState.MAX_TOOL_LEVEL
		var u: Dictionary = PlayerState.upgrade_spec(id, level) if done else PlayerState.next_upgrade(id)
		var item := ItemDB.item(id)
		var mat := ItemDB.item(u.get("mat", &""))
		if item == null or mat == null:
			continue
		vbox.add_child(_Dashed.new())
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		vbox.add_child(row)
		var icon := TextureRect.new()
		icon.texture = item.icon
		icon.custom_minimum_size = Vector2(48, 48)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		row.add_child(col)
		var title := tr(item.display_name)
		if level >= 2 and not done:
			title = tr("%s 한 번 더") % title
		col.add_child(Look.hand(title, Look.SIZE_L))
		var what := Look.body(tr(u["text"]), Look.SIZE_S, Look.INK_SOFT)
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(what)
		var right := VBoxContainer.new()
		right.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(right)
		if done:
			right.add_child(Look.hand(tr("다 손봤어요"), Look.SIZE_M, Look.SEAL))
			continue
		var cost := PlayerState.upgrade_cost(id)
		var price := HBoxContainer.new()
		price.add_theme_constant_override("separation", 6)
		price.alignment = BoxContainer.ALIGNMENT_END
		right.add_child(price)
		price.add_child(InkIcon.new(InkIcon.Kind.COIN, 18.0))
		price.add_child(Look.hand(Look.number(cost), 24, Look.INK if PlayerState.money >= cost else Look.SEAL))
		var need := PlayerState.materials_needed(id)
		if need > 0:
			var mat_icon := TextureRect.new()
			mat_icon.texture = mat.icon
			mat_icon.custom_minimum_size = Vector2(24, 24)
			mat_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			mat_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			price.add_child(mat_icon)
			var have := Inventory.count_of(u["mat"])
			price.add_child(Look.hand("%d/%d" % [have, need], 24, Look.INK if have >= need else Look.SEAL))
		var go := _button(tr("맡기기"), func() -> void: _menu_closed.emit(id))
		go.disabled = not PlayerState.can_upgrade(id)
		go.size_flags_horizontal = Control.SIZE_SHRINK_END
		right.add_child(go)
		if first == null and not go.disabled:
			first = go
	page.add_child(_Dashed.new())
	var close := _button(tr("닫기"), func() -> void: _menu_closed.emit(null))
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	page.add_child(close)
	(first if first else close).grab_focus()
	AudioDirector.play_ui("ui_open")
	var picked: Variant = await _menu_closed
	_end(panel)
	if picked is StringName and PlayerState.UPGRADES.has(picked) and PlayerState.upgrade_tool(picked):
		AudioDirector.play_ui("ui_quest_done")
		var spec := PlayerState.upgrade_spec(picked, PlayerState.tool_level(picked))
		EventBus.toast.emit(tr("%s을(를) 손봤어요! %s") % [tr(ItemDB.item(picked).display_name), tr(spec["text"])])
	else:
		AudioDirector.play_ui("ui_close")


# ---------------------------------------------------------------- 메뉴

## 쉬는 동안 여는 메뉴: 계속하기, 설정, 조작 안내, 저장 백업, 라이선스, 첫 화면으로.
func open_menu() -> void:
	if _open:
		return
	var panel := _begin()
	var vbox := _vbox(panel, 420.0, 12)
	vbox.add_child(Look.hand(tr("메뉴"), Look.SIZE_XL))
	var resume := _button(tr("계속하기"), func() -> void: _menu_closed.emit(null), &"PrimaryButton")
	vbox.add_child(resume)
	vbox.add_child(_button(tr("설정"), _menu_then.bind("settings")))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vbox.add_child(row)
	for spec in [[tr("조작 안내"), "controls"], [tr("주민 수첩"), "social"]]:
		var b := _button(spec[0], _menu_then.bind(spec[1]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	vbox.add_child(row2)
	for spec in [[tr("저장 파일 백업"), "backup"], [tr("만든 것과 라이선스"), "credits"]]:
		var b := _button(spec[0], _menu_then.bind(spec[1]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row2.add_child(b)
	var title := _button(tr("처음 화면으로"), _menu_then.bind("title"), &"LinkButtonFlat")
	title.size_flags_horizontal = Control.SIZE_SHRINK_END
	vbox.add_child(title)
	resume.grab_focus()
	AudioDirector.play_ui("ui_open")
	var picked: Variant = await _menu_closed
	AudioDirector.play_ui("ui_close")
	_end(panel)
	match picked:
		"settings":
			open_settings()
		"controls":
			open_controls()
		"social":
			open_social()
		"backup":
			World.keep_today()  # 지금까지 한 일도 백업에 담는다
			if not SaveGame.export_to_download():
				EventBus.toast.emit(tr("백업하지 못했어요. 잠시 뒤에 다시 해 보세요"))
			elif OS.has_feature("web"):
				EventBus.toast.emit(tr("저장 파일을 내려받았어요"))
			else:
				EventBus.toast.emit(tr("문서 폴더에 %s 파일로 남겼어요") % SaveGame.EXPORT_NAME)
		"credits":
			_open_credits()
		"title":
			var ok: bool = await confirm(tr("처음 화면으로 갈까요?\n하던 자리는 저장돼서 나중에 이어 할 수 있어요."), tr("처음 화면으로"), tr("계속하기"))
			if ok:
				World.to_title()


## 설정: 화질, 언어, 화면, 길 안내, 하루 길이, 진동, 소리. 닫으면 메뉴로 돌아간다.
func open_settings() -> void:
	if _open:
		return
	var panel := _begin()
	var vbox := _vbox(panel, 460.0, 12)
	vbox.add_child(Look.hand(tr("설정"), Look.SIZE_XL))
	var page := vbox
	vbox = _scroll_area(panel, page, 12)

	# 화질
	var q_row := _setting_row(vbox, tr("화질"))
	var current_q := Quality.chosen()
	for spec in [["auto", tr("자동")], ["low", tr("낮음")], ["medium", tr("보통")], ["high", tr("높음")]]:
		var key: String = spec[0]
		q_row.add_child(_toggle(spec[1], current_q == key, func() -> void: Quality.choose(key), q_row))
	# 언어: 바꾸면 메뉴를 닫고 지금 장소를 다시 그린다.
	var l_row := _setting_row(vbox, tr("언어"))
	for code: String in Locale.LANGUAGES:
		l_row.add_child(_toggle(Locale.LANGUAGES[code], Locale.language() == code, func() -> void:
			if Locale.language() == code:
				return
			Locale.set_language(code)
			_menu_closed.emit("language")  # 메뉴로 돌아가지 않는다
			World.reload_location(), l_row))
	# 화면: 창 ↔ 전체 화면(웹에서는 버튼을 누를 때만 브라우저가 허락한다)
	var f_row := _setting_row(vbox, tr("화면"))
	var full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	f_row.add_child(_toggle(tr("창"), not full, func() -> void: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED), f_row))
	f_row.add_child(_toggle(tr("전체 화면"), full, func() -> void: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN), f_row))
	# 글자 크기: 자동은 휴대폰처럼 작은 화면에서만 키운다(Platform.ui_zoom). 바꾸면 화면 전체를 다시 배치한다.
	var t_row := _setting_row(vbox, tr("글자 크기"))
	for spec in [["auto", tr("자동")], ["normal", tr("보통")], ["large", tr("크게")]]:
		var key: String = spec[0]
		t_row.add_child(_toggle(spec[1], Platform.text_size == key, func() -> void: Platform.set_text_size(key), t_row))
	# 길 안내: 할 일이 있는 곳까지 땅 위 화살표(PathGuide)
	var g_row := _setting_row(vbox, tr("길 안내"))
	g_row.add_child(_toggle(tr("켬"), PathGuide.is_enabled(), func() -> void: PathGuide.set_enabled(true), g_row))
	g_row.add_child(_toggle(tr("끔"), not PathGuide.is_enabled(), func() -> void: PathGuide.set_enabled(false), g_row))
	# 하루 길이: 6시~26시가 현실 몇 분인지(GameClock.DAY_LENGTHS)
	var d_row := _setting_row(vbox, tr("하루 길이"))
	for spec in [["long", tr("길게")], ["normal", tr("보통")], ["short", tr("짧게")]]:
		var key: String = spec[0]
		var label := tr("%s %d분") % [spec[1], roundi(GameClock.day_minutes(key))]
		d_row.add_child(_toggle(label, GameClock.day_length() == key, func() -> void: GameClock.set_day_length(key), d_row))
	# 진동: 터치 기기와 패드에서만 느껴지므로 그때만 보인다(Platform.buzz)
	if Platform.is_touch or Platform.is_pad:
		var b_row := _setting_row(vbox, tr("진동"))
		b_row.add_child(_toggle(tr("켬"), Platform.vibration, func() -> void:
			Platform.vibration = true
			Platform.buzz(0.6, 40), b_row))
		b_row.add_child(_toggle(tr("끔"), not Platform.vibration, func() -> void: Platform.vibration = false, b_row))
	# 소리: 효과음(도구·발소리·UI), 배경음(환경음·음악)
	for spec in [["sfx", tr("효과음")], ["bg", tr("배경음")]]:
		var group: String = spec[0]
		var v_row := _setting_row(vbox, spec[1])
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = AudioDirector.group_volume(group)
		slider.custom_minimum_size = Vector2(220, 28)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(func(v: float) -> void: AudioDirector.set_group_volume(group, v))
		if group == "sfx":
			# 손을 뗄 때 들어 보게 한다
			slider.drag_ended.connect(func(_c: bool) -> void: AudioDirector.play_ui("ui_click"))
		v_row.add_child(slider)

	var back := _button(tr("메뉴로"), _menu_then.bind("menu"), &"PrimaryButton")
	page.add_child(back)
	back.grab_focus()
	AudioDirector.play_ui("ui_open")
	var picked: Variant = await _menu_closed
	AudioDirector.play_ui("ui_close")
	_end(panel)
	if picked != "language":
		open_menu()


func _menu_then(what: String) -> void:
	_menu_closed.emit(what)


## 이름 + 고르기 칸이 한 줄에 놓인 설정 줄
func _setting_row(parent: Container, label: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var name := Look.hand(label, Look.SIZE_L, Look.INK_SOFT)
	name.custom_minimum_size.x = 92
	row.add_child(name)
	return row


## 형광펜으로 고른 것을 표시하는 고르기 단추. 같은 줄에서 하나만 켜진다.
func _toggle(text: String, on: bool, action: Callable, row: HBoxContainer) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = &"ChoiceButton"
	b.toggle_mode = true
	b.button_pressed = on
	b.add_theme_font_override("font", Look.hand_font(Look.SIZE_L))
	b.add_theme_font_size_override("font_size", Look.SIZE_L)
	b.add_theme_stylebox_override("focus", get_theme_stylebox("focus", "Button"))
	if row.has_meta(&"group"):
		b.button_group = row.get_meta(&"group")
	else:
		var g := ButtonGroup.new()
		row.set_meta(&"group", g)
		b.button_group = g
	b.pressed.connect(func() -> void:
		AudioDirector.play_ui("ui_click")
		action.call())
	return b


## 조작 안내: 무엇을 | 어떻게
func open_controls() -> void:
	if _open:
		return
	var panel := _begin()
	var vbox := _vbox(panel, 520.0, 14)
	vbox.add_child(Look.hand(tr("조작 안내"), Look.SIZE_XL))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(grid)
	var rows: Array
	if Platform.is_pad:
		rows = [
			[tr("걷기"), tr("왼쪽 스틱")],
			[tr("도구 쓰기"), "X"],
			[tr("이어서 하기"), tr("누른 채로 걷기(갈기, 물 주기, 심기, 수확)")],
			[tr("말 걸기, 수확, 출하"), "A"],
			[tr("도구 바꾸기"), "LB / RB, ← →"],
			[tr("가방"), "Y"],
			[tr("주민 수첩"), "Back"],
			[tr("농장 일지"), tr("십자 키 ↑")],
			[tr("메뉴"), "Start"],
			[tr("창 닫기"), "B"],
		]
	elif Platform.is_touch:
		rows = [
			[tr("걷기"), tr("화면 왼쪽을 누른 채 끌기")],
			[tr("도구 쓰기"), tr("사용 버튼")],
			[tr("이어서 하기"), tr("누른 채로 걷기(갈기, 물 주기, 심기, 수확)")],
			[tr("말 걸기, 수확, 출하"), tr("행동 버튼(지금 할 수 있는 일이 적혀 있어요)")],
			[tr("도구 바꾸기"), tr("도구 버튼, 또는 아래 칸 누르기")],
			[tr("가방, 주민 수첩, 농장 일지"), tr("왼쪽 위 버튼")],
			[tr("메뉴"), tr("왼쪽 위 메뉴 버튼")],
		]
	else:
		rows = [
			[tr("걷기"), "W A S D / ↑ ↓ ← →"],
			[tr("도구 쓰기"), tr("왼쪽 클릭, C")],
			[tr("이어서 하기"), tr("누른 채로 걷기(갈기, 물 주기, 심기, 수확)")],
			[tr("말 걸기, 수확, 출하"), tr("오른쪽 클릭, E, Space")],
			[tr("도구 바꾸기"), tr("숫자 1–8, Tab·Q, 아래 칸 누르기")],
			[tr("가방"), "I, B"],
			[tr("주민 수첩"), "N"],
			[tr("농장 일지"), "J"],
			[tr("가까이 보기, 멀리 보기"), tr("마우스 휠")],
			[tr("메뉴"), "Esc"],
		]
	for r in rows:
		grid.add_child(Look.hand(r[0], Look.SIZE_L, Look.INK_SOFT))
		grid.add_child(Look.body(r[1], Look.SIZE_M))
	var close := _button(tr("닫기"), func() -> void: _closed.emit(false))
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	vbox.add_child(close)
	close.grab_focus()
	await _closed
	_end(panel)


func _open_credits() -> void:
	_open = true
	get_tree().paused = true
	var credits := Credits.new()
	add_child(credits)
	await credits.closed
	_open = false
	get_tree().paused = false


# ---------------------------------------------------------------- 고르기

## 제목 아래 단추 몇 개 중 하나를 고르는 작은 창. 고른 번호(닫으면 -1).
func pick(title: String, options: PackedStringArray, note: String = "") -> int:
	if _open:
		return -1
	var panel := _begin(&"PagePanel")
	var vbox := _vbox(panel, 420.0, 12)
	var head := Look.hand(title, Look.SIZE_XL)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(head)
	if note != "":
		var n := Look.body(note, Look.SIZE_S, Look.INK_SOFT)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(n)
	var first: Button = null
	for i in options.size():
		var b := _button(options[i], func() -> void: _menu_closed.emit(i))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vbox.add_child(b)
		if first == null:
			first = b
	var close := _button(tr("닫기"), func() -> void: _menu_closed.emit(-1))
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	vbox.add_child(close)
	(first if first else close).grab_focus()
	AudioDirector.play_ui("ui_open")
	var picked: Variant = await _menu_closed
	_end(panel)
	return int(picked) if picked is int else -1


# ---------------------------------------------------------------- 편지함

## 우체통: 받은 편지 목록 → 고르면 편지 한 장(첨부는 처음 열 때 받는다).
func open_mail() -> void:
	while not _open:
		var picked: Variant = await _mail_list()
		if not (picked is int) or int(picked) < 0:
			AudioDirector.play_ui("ui_close")
			return
		await _letter(int(picked))


func _mail_list() -> Variant:
	var panel := _begin(&"PagePanel")
	var vbox := _vbox(panel, 600.0, 8)
	vbox.add_child(Look.hand(tr("우체통"), Look.SIZE_TITLE))
	var first: Button = null
	if Mail.inbox.is_empty():
		var none := Look.body(tr("아직 받은 편지가 없어요. 아침마다 우체부 도담이 편지를 넣어 줘요."), Look.SIZE_M, Look.INK_SOFT)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(none)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = minf(64.0 * mini(Mail.inbox.size(), 6), get_viewport_rect().size.y - 300.0)
	vbox.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	for i in Mail.inbox.size():
		var l: Dictionary = Mail.inbox[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 58)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.text = "%s  %s — %s" % ["●" if not l["read"] else "○", Mail.title_of(l), Mail.from_of(l)]
		# 긴 제목은 뒤를 줄인다(좁은 화면에서 창이 화면보다 넓어지지 않게)
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if Mail.has_attachment(i):
			# 함께 온 것(돈·물건·요리법)이 남은 편지는 오른쪽에 선물 그림
			var g := InkIcon.new(InkIcon.Kind.GIFT, 22.0)
			g.mouse_filter = Control.MOUSE_FILTER_IGNORE
			g.anchor_left = 1.0
			g.anchor_right = 1.0
			g.anchor_top = 0.5
			g.anchor_bottom = 0.5
			g.offset_left = -36.0
			g.offset_right = -14.0
			g.offset_top = -11.0
			g.offset_bottom = 11.0
			b.add_child(g)
		b.pressed.connect(_on_button.bind(func() -> void: _menu_closed.emit(i)))
		list.add_child(b)
		if first == null:
			first = b
	vbox.add_child(_Dashed.new())
	var close := _button(tr("닫기"), func() -> void: _menu_closed.emit(-1))
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	vbox.add_child(close)
	(first if first else close).grab_focus()
	AudioDirector.play_ui("ui_open")
	var picked: Variant = await _menu_closed
	_end(panel)
	return picked


func _letter(i: int) -> void:
	var l: Dictionary = Mail.inbox[i]
	var got := Mail.open_letter(i)
	var panel := _begin(&"PagePanel")
	var vbox := _vbox(panel, 560.0, 10)
	var head := Look.hand(Mail.title_of(l), Look.SIZE_XL)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(head)
	vbox.add_child(_Dashed.new())
	var body := Look.body("", Look.SIZE_M)
	body.text = _wrap(Mail.body_of(l), body, Look.SIZE_M, vbox.custom_minimum_size.x)
	vbox.add_child(body)
	var sign := Look.hand("— %s" % Mail.from_of(l), Look.SIZE_L, Look.INK_SOFT)
	sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vbox.add_child(sign)
	if got != "":
		vbox.add_child(_Dashed.new())
		var g := Look.body(tr("함께 온 것: %s") % got, Look.SIZE_M, Look.SPROUT)
		g.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(g)
		AudioDirector.play_ui("ui_quest_done")
	elif Mail.has_attachment(i):
		var g := Look.body(tr("가방이 가득해서 함께 온 물건을 아직 못 꺼냈어요."), Look.SIZE_S, Look.SEAL)
		g.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(g)
	var back := _button(tr("다 읽었어요"), func() -> void: _menu_closed.emit(-1))
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	vbox.add_child(back)
	back.grab_focus()
	AudioDirector.play_sfx("sfx_letter_open", -4.0, 0.0)
	await _menu_closed
	_end(panel)


# ---------------------------------------------------------------- 요리

## 집 옆 가마솥: 아는 요리법과 재료. 만들고 나면 창이 그대로 남아 더 만들 수 있다.
func open_cooking() -> void:
	while not _open:
		var picked: Variant = await _cooking_page()
		if not (picked is StringName):
			AudioDirector.play_ui("ui_close")
			return
		if Cooking.cook(picked):
			AudioDirector.play_sfx("sfx_cook")
			if Cooking.last_extra:
				EventBus.toast.emit(tr("%s을(를) 두 개 만들었어요! 윤슬의 비법 덕분이에요") % Cooking.name_of(picked))
			else:
				EventBus.toast.emit(tr("%s을(를) 만들었어요!") % Cooking.name_of(picked))


func _cooking_page() -> Variant:
	var panel := _begin(&"PagePanel")
	var vbox := _vbox(panel, 620.0, 8)
	vbox.add_child(Look.hand(tr("가마솥 요리"), Look.SIZE_TITLE))
	var sub := Look.body(tr("아는 요리 %d/%d · 요리법은 주민들이 편지로 알려 줘요. 한 번 만드는 데 30분이 지나요.") % [Cooking.known.size(), Cooking.RECIPES.size()], Look.SIZE_S, Look.INK_SOFT)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(sub)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = minf(78.0 * Cooking.RECIPES.size(), get_viewport_rect().size.y - 280.0)
	vbox.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	var first: Button = null
	for r: StringName in Cooking.RECIPES:
		var item := ItemDB.item(r)
		if item == null:
			continue
		var known := Cooking.knows(r)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		list.add_child(row)
		var icon := TextureRect.new()
		icon.texture = item.icon
		icon.custom_minimum_size = Vector2(52, 52)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.modulate = Color.WHITE if known else Color(0.2, 0.2, 0.2, 0.55)
		row.add_child(icon)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		row.add_child(col)
		col.add_child(Look.hand(tr(item.display_name) if known else tr("모르는 요리"), Look.SIZE_L))
		var mats := HBoxContainer.new()
		mats.add_theme_constant_override("separation", 4)
		col.add_child(mats)
		if known:
			var need: Dictionary = Cooking.RECIPES[r]
			for m: StringName in need:
				var mat := ItemDB.item(m)
				var mi := TextureRect.new()
				mi.texture = mat.icon if mat else null
				mi.custom_minimum_size = Vector2(22, 22)
				mi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				mi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				mats.add_child(mi)
				var have := Inventory.count_of(m)
				mats.add_child(Look.body("%s %d/%d" % [tr(mat.display_name) if mat else String(m), have, int(need[m])], Look.SIZE_S, Look.INK if have >= int(need[m]) else Look.SEAL))
			mats.add_child(Look.body("  " + tr("기력 +%d") % item.energy, Look.SIZE_S, Look.SPROUT))
		else:
			mats.add_child(Look.body(tr("아직 요리법을 몰라요"), Look.SIZE_S, Look.INK_SOFT))
		var go := _button(tr("만들기"), func() -> void: _menu_closed.emit(r))
		go.disabled = not Cooking.can_cook(r)
		go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(go)
		if first == null and not go.disabled:
			first = go
	vbox.add_child(_Dashed.new())
	var close := _button(tr("닫기"), func() -> void: _menu_closed.emit(null))
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	vbox.add_child(close)
	(first if first else close).grab_focus()
	AudioDirector.play_ui("ui_open")
	var picked: Variant = await _menu_closed
	_end(panel)
	return picked


# ---------------------------------------------------------------- 마을 가꾸기

## 이장 솔에게 마을 가꾸기 돈·재료를 맡긴다(TownProjects). 맡기고 나면 창이 그대로 남는다.
func open_projects(npc: NpcData) -> void:
	while not _open:
		var id := TownProjects.current()
		var picked: Variant = await _projects_page(npc, id)
		if not (picked is String) or id == &"":
			AudioDirector.play_ui("ui_close")
			return
		var n := 0
		match picked:
			"1000":
				n = TownProjects.give_money(id, 1000)
			"10000":
				n = TownProjects.give_money(id, 10000)
			"all":
				n = TownProjects.give_money(id, TownProjects.money_left(id))
			"items":
				n = TownProjects.give_items(id)
		if n > 0:
			AudioDirector.play_ui("ui_coins" if picked != "items" else "ui_click")


func _projects_page(npc: NpcData, id: StringName) -> Variant:
	var panel := _begin(&"PagePanel")
	var vbox := _vbox(panel, 580.0, 10)
	vbox.add_child(Look.hand(tr("마을 가꾸기"), Look.SIZE_TITLE))
	var sub := Look.body(tr("%s에게 돈과 재료를 조금씩 맡기면 마을을 고쳐요. 다 모이면 다음 날 아침 마을이 바뀌어요.") % tr(npc.display_name), Look.SIZE_S, Look.INK_SOFT)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(sub)
	for done: StringName in TownProjects.ORDER:
		if TownProjects.finished.has(done):
			var done_row := HBoxContainer.new()
			done_row.add_theme_constant_override("separation", 6)
			done_row.add_child(InkIcon.new(InkIcon.Kind.CHECK, 18.0))
			done_row.add_child(Look.body(TownProjects.name_of(done), Look.SIZE_M, Look.SPROUT))
			vbox.add_child(done_row)
	var first: Button = null
	if id == &"":
		vbox.add_child(Look.body(tr("마을 가꾸기를 모두 마쳤어요. 고마워요!"), Look.SIZE_M))
	else:
		var p: Dictionary = TownProjects.LIST[id]
		vbox.add_child(_Dashed.new())
		vbox.add_child(Look.hand(TownProjects.name_of(id), Look.SIZE_XL))
		var what := Look.body(tr(p["text"]), Look.SIZE_S, Look.INK_SOFT)
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(what)
		var money_row := HBoxContainer.new()
		money_row.add_theme_constant_override("separation", 6)
		vbox.add_child(money_row)
		money_row.add_child(InkIcon.new(InkIcon.Kind.COIN, 18.0))
		var given := int(p["money"]) - TownProjects.money_left(id)
		money_row.add_child(Look.hand("%s / %s" % [Look.number(given), Look.number(int(p["money"]))], Look.SIZE_L))
		for item_id: StringName in p["items"]:
			var it := ItemDB.item(item_id)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			vbox.add_child(row)
			var mi := TextureRect.new()
			mi.texture = it.icon if it else null
			mi.custom_minimum_size = Vector2(24, 24)
			mi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			mi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			row.add_child(mi)
			var need := int(p["items"][item_id])
			row.add_child(Look.body("%s %d / %d  (%s)" % [tr(it.display_name) if it else String(item_id), need - TownProjects.items_left(id, item_id), need, tr("가진 것 %d") % Inventory.count_of(item_id)], Look.SIZE_M))
		var buttons := HFlowContainer.new()
		buttons.add_theme_constant_override("h_separation", 8)
		buttons.add_theme_constant_override("v_separation", 8)
		vbox.add_child(buttons)
		var left := TownProjects.money_left(id)
		for opt: Array in [["1000", tr("1,000G 맡기기"), 1000], ["10000", tr("10,000G 맡기기"), 10000], ["all", tr("남은 돈 다 맡기기"), left]]:
			var key: String = opt[0]
			var b := _button(opt[1], func() -> void: _menu_closed.emit(key))
			b.disabled = left <= 0 or PlayerState.money <= 0 or (key != "all" and PlayerState.money < mini(int(opt[2]), left)) or (key == "all" and PlayerState.money < left)
			buttons.add_child(b)
			if first == null and not b.disabled:
				first = b
		var can_items := false
		for item_id: StringName in p["items"]:
			if TownProjects.items_left(id, item_id) > 0 and Inventory.count_of(item_id) > 0:
				can_items = true
		var bi := _button(tr("재료 맡기기"), func() -> void: _menu_closed.emit("items"))
		bi.disabled = not can_items
		buttons.add_child(bi)
		if first == null and not bi.disabled:
			first = bi
	vbox.add_child(_Dashed.new())
	var close := _button(tr("닫기"), func() -> void: _menu_closed.emit(null))
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	vbox.add_child(close)
	(first if first else close).grab_focus()
	AudioDirector.play_ui("ui_open")
	var picked: Variant = await _menu_closed
	_end(panel)
	return picked


# ---------------------------------------------------------------- 공용

## 창 하나를 연다. variation: 테마 종이 이름(비우면 크라프트지, &"none" 이면 바탕 없음).
func _begin(variation: StringName = &"") -> PanelContainer:
	_open = true
	get_tree().paused = true
	EventBus.prompt_changed.emit("")
	_dim.visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	if variation == &"none":
		panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	elif variation != &"":
		panel.theme_type_variation = variation
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.resized.connect(_fit_panel.bind(panel))
	add_child(panel)
	return panel


## 창이 화면보다 크면(글자를 키운 휴대폰 화면의 수첩·돌아보기 등) 들어갈 만큼만 줄여 그린다.
func _fit_panel(panel: PanelContainer) -> void:
	var room := get_viewport_rect().size - Vector2(12, 12)
	var k := minf(1.0, minf(room.x / maxf(panel.size.x, 1.0), room.y / maxf(panel.size.y, 1.0)))
	# 대화창처럼 아래에 붙은 창은 아래 가운데를, 나머지는 한가운데를 붙잡고 줄인다.
	panel.pivot_offset = panel.size * Vector2(0.5, panel.anchor_top)
	panel.scale = Vector2.ONE * k


## 창 안에서 길어질 수 있는 부분을 굴리는 칸으로 만든다. 내용이 다 들어가면 굴림 막대 없이 그대로 보이고,
## 화면보다 길어질 때만 남는 높이에 맞춰 줄인다. 돌려주는 칸에 내용을 넣는다.
func _scroll_area(panel: PanelContainer, page: VBoxContainer, separation: int) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	# 단추 둘레 초점 테두리가 잘리지 않을 자리. 오른쪽은 굴림 막대가 있을 때만 더 비운다.
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		pad.add_theme_constant_override(side, 6)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", separation)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_child(inner)
	scroll.add_child(pad)
	page.add_child(scroll)
	var fit := _fit_scroll.bind(panel, scroll, pad)
	pad.minimum_size_changed.connect(fit)
	page.minimum_size_changed.connect(fit)
	return inner


func _fit_scroll(panel: PanelContainer, scroll: ScrollContainer, pad: MarginContainer) -> void:
	var want := pad.get_combined_minimum_size().y
	var others := panel.get_combined_minimum_size().y - scroll.get_combined_minimum_size().y
	var room := get_viewport_rect().size.y - 16.0 - others
	var tall := maxf(minf(want, room), minf(want, 150.0))
	if not is_equal_approx(scroll.custom_minimum_size.y, tall):
		scroll.custom_minimum_size.y = tall
	var side := 16 if want > tall + 1.0 else 6
	if pad.get_theme_constant("margin_right") != side:
		pad.add_theme_constant_override("margin_right", side)


func _end(panel: Control) -> void:
	panel.queue_free()
	_dim.visible = false
	_dim.color = DIM_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_open = false
	get_tree().paused = false


func _vbox(panel: PanelContainer, width: float = 440.0, separation: int = 16) -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", separation)
	# 좁은 세로 화면에서는 화면 너비에 맞춘다.
	vbox.custom_minimum_size.x = minf(width, get_viewport_rect().size.x - 100.0)
	panel.add_child(vbox)
	return vbox


func _button(text: String, on_press: Callable, variation: StringName = &"") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(110, 50)
	if variation != &"":
		b.theme_type_variation = variation
	if on_press.is_valid():
		b.pressed.connect(_on_button.bind(on_press))
	return b


func _on_button(on_press: Callable) -> void:
	AudioDirector.play_ui("ui_click")
	on_press.call()


## 띄어쓰기 단위로 줄을 나눈다(Look.wrap).
static func _wrap(text: String, label: Label, size: int, width: float) -> String:
	return Look.wrap(Locale.josa(text), label.get_theme_font("font"), size, width)


## 장부 줄 사이 점선.
class _Dashed:
	extends Control

	func _init() -> void:
		custom_minimum_size.y = 10.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var x := 0.0
		var y := size.y * 0.5
		while x < size.x:
			draw_line(Vector2(x, y), Vector2(minf(x + 7.0, size.x), y), Color(Look.INK, 0.5), 1.5)
			x += 12.0


## 전표의 이름과 값 사이를 잇는 점들.
class _Leader:
	extends Control

	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var y := size.y * 0.68
		var x := 6.0
		while x < size.x - 4.0:
			draw_circle(Vector2(x, y), 1.3, Color(Look.INK, 0.55))
			x += 8.0


## 전표 합계 위 실선.
class _Rule:
	extends Control

	func _init() -> void:
		custom_minimum_size.y = 12.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_line(Vector2(0, size.y * 0.5), Vector2(size.x, size.y * 0.5), Look.INK, 1.5)


## 공책 여백(빨간 줄 왼쪽)에 찍는 주민 색 동그라미. 자기 칸 밖 왼쪽에 그린다.
class _Dot:
	extends Control

	var color := Color.WHITE

	func _init() -> void:
		custom_minimum_size = Vector2(0, 34)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		# 내용 칸은 x=76 에서 시작하고 여백선은 x=56 에 있다. 동그라미는 여백 한가운데(x≈30)에 둔다.
		var c := Vector2(-46.0, size.y - 14.0)
		draw_circle(c, 9.0, color)
		draw_arc(c, 9.0, 0.0, TAU, 24, Look.INK, 1.5, true)


## 빨간 도장: 비스듬한 겹동그라미 안에 손글씨.
class _Stamp:
	extends Control

	const SIZE := 108.0
	var text := ""

	func _init() -> void:
		size = Vector2(SIZE, SIZE)
		pivot_offset = size * 0.5
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var ink := Color(Look.SEAL, 0.85)
		var c := size * 0.5
		draw_set_transform(c, deg_to_rad(-12.0))
		draw_arc(Vector2.ZERO, SIZE * 0.46, 0.0, TAU, 48, ink, 3.5, true)
		draw_arc(Vector2.ZERO, SIZE * 0.38, 0.0, TAU, 48, ink, 1.5, true)
		var fs := 34
		var font := Look.hand_font(fs)
		while fs > 14 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > SIZE * 0.66:
			fs -= 2
			font = Look.hand_font(fs)
		var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, Vector2(-ts.x * 0.5, font.get_ascent(fs) * 0.38), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
		draw_set_transform(Vector2.ZERO)
