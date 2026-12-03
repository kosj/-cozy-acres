class_name CalendarBlock
extends HBoxContainer
## 오른쪽 위 날짜·시각 묶음. 왼쪽은 한 장씩 뜯는 일력(계절, 날짜 숫자, 요일),
## 오른쪽은 크라프트 쪽지(시각, 날씨, 돈, 기력).
## 날짜가 바뀌면 지난 장이 철에서 뜯겨 떨어진다(이 UI에서 저절로 움직이는 유일한 것).

const PAGE_WIDTH := 92.0
const TEAR_SECONDS := 0.7

var _page: PanelContainer
var _season: Label
var _day: Label
var _weekday: Label
var _time: Label
var _weather: InkIcon
var _money: Label
var _energy: ProgressBar
var _energy_fill: StyleBoxFlat
var _shown_day := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", -8)
	alignment = BoxContainer.ALIGNMENT_END

	_page = _make_page()
	_page.z_index = 1
	add_child(_page)

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBox = card.get_theme_stylebox("panel").duplicate()
	style.content_margin_left = 22
	style.content_margin_right = 16
	style.content_margin_top = 8
	style.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", style)
	add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	_time = Look.hand("06:00", 40)
	_time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_time)
	_weather = InkIcon.new(InkIcon.Kind.SUN, 30.0)
	top.add_child(_weather)

	var money_row := HBoxContainer.new()
	money_row.add_theme_constant_override("separation", 6)
	money_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(money_row)
	money_row.add_child(InkIcon.new(InkIcon.Kind.COIN, 22.0))
	_money = Look.hand("0", Look.SIZE_L)
	money_row.add_child(_money)

	var energy_row := HBoxContainer.new()
	energy_row.add_theme_constant_override("separation", 8)
	energy_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(energy_row)
	energy_row.add_child(Look.hand(tr("기력"), Look.SIZE_S + 1))
	_energy = ProgressBar.new()
	_energy.show_percentage = false
	_energy.custom_minimum_size = Vector2(110, 14)
	_energy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_energy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_energy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_energy_fill = (_energy.get_theme_stylebox("fill") as StyleBoxFlat).duplicate()
	_energy.add_theme_stylebox_override("fill", _energy_fill)
	energy_row.add_child(_energy)

	EventBus.time_changed.connect(func(_m: int) -> void:
		_time.text = GameClock.format_time()
		_refresh_weather())
	EventBus.day_started.connect(func(_d: int) -> void: _refresh_date(true))
	World.weather_changed.connect(func(_w: StringName) -> void: _refresh_weather())
	EventBus.money_changed.connect(func(total: int) -> void: _money.text = Look.number(total))
	PlayerState.energy_changed.connect(_on_energy_changed)

	_time.text = GameClock.format_time()
	_money.text = Look.number(PlayerState.money)
	_on_energy_changed(PlayerState.energy, PlayerState.max_energy)
	_refresh_date(false)
	_refresh_weather()


## 일력 한 장. 뜯겨 나가는 장도 같은 모양으로 만든다.
func _make_page() -> PanelContainer:
	var page := PanelContainer.new()
	page.theme_type_variation = &"CalendarPage"
	page.custom_minimum_size.x = PAGE_WIDTH
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(v)
	for spec in [["Season", Look.SIZE_S], ["Day", 52], ["Weekday", Look.SIZE_M]]:
		var l := Look.hand("", spec[1])
		l.name = spec[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	if _season == null:
		_season = v.get_node("Season")
		_day = v.get_node("Day")
		_weekday = v.get_node("Weekday")
	return page


func _fill_page(page: PanelContainer) -> void:
	var v := page.get_child(0)
	var index := (GameClock.day - 1) % 7
	(v.get_node("Season") as Label).text = _season_name()
	(v.get_node("Day") as Label).text = str(GameClock.day)
	var wd := v.get_node("Weekday") as Label
	wd.text = World.weekday()
	wd.add_theme_color_override("font_color", Look.weekday_color(index))


static func _season_name() -> String:
	if GameClock.has_method(&"season_name"):
		return GameClock.call(&"season_name")
	return TranslationServer.translate(GameClock.SEASON_NAMES[GameClock.season])


func _refresh_date(animate: bool) -> void:
	var key := GameClock.total_days()
	if animate and _shown_day >= 0 and key != _shown_day and is_inside_tree():
		_tear_off()
	_shown_day = key
	_fill_page(_page)


## 지난 장을 똑같이 하나 만들어 철 왼쪽 위를 축으로 돌리며 떨어뜨린다.
func _tear_off() -> void:
	var old := _make_page()
	_fill_page(old)
	old.top_level = true
	old.z_index = 2
	add_child(old)
	old.global_position = _page.global_position
	old.size = _page.size
	old.pivot_offset = Vector2(4, 4)
	var tw := old.create_tween().set_parallel(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(old, "rotation", -0.6, TEAR_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(old, "global_position:y", old.global_position.y + 70.0, TEAR_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(old, "modulate:a", 0.0, TEAR_SECONDS * 0.6).set_delay(TEAR_SECONDS * 0.4)
	tw.chain().tween_callback(old.queue_free)
	# 일력이 바뀌는 순간만 지난 장을 넘긴 자리에서 새 장이 살짝 들썩인다.
	_page.pivot_offset = Vector2(_page.size.x * 0.5, 0)
	_page.scale = Vector2(1.0, 0.96)
	_page.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(_page, "scale", Vector2.ONE, 0.25)


func _refresh_weather() -> void:
	_weather.kind = InkIcon.weather_kind(World.weather, DayLighting.night_amount(GameClock.get_day_fraction()) > 0.5)


func _on_energy_changed(current: int, maximum: int) -> void:
	_energy.max_value = maximum
	_energy.value = current
	var ratio := float(current) / float(maxi(maximum, 1))
	_energy_fill.bg_color = Look.SEAL if ratio < 0.2 else (Look.BRASS if ratio < 0.5 else Look.SPROUT)
