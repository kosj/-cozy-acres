class_name Tutorial
extends PanelContainer
## 처음 며칠 동안 왼쪽 위 "주민" 버튼 아래에 뜨는 "할 일" 카드.
## 한 번에 한 단계만 보여 주고, 해낸 순간 체크 표시와 소리를 낸 뒤 다음 단계로 넘어간다.
## 이미 해 둔 단계(카드가 뜨기 전에 밭을 갈았다 등)는 건너뛴다.
##
## HUD 가 장소마다 새로 만들어지므로 저장 대상으로 두고(save_key "tutorial"),
## 장소를 옮길 때는 SaveGame.stash / claim 으로 상태를 넘긴다.
## 튜토리얼 기록이 없는 옛 저장(7일 넘게 진행)은 다 끝난 것으로 본다.
## 저장 대상.

## 단계: id, 제목, 설명. 설명의 {use} {act} {seeds} 는 입력 방식·상황에 맞게 바뀐다.
const STEPS := [
	{"id": &"till", "title": "괭이로 밭 갈기", "text": "1번 칸 괭이를 들고 울타리 안 풀밭을 바라본 채 {use}."},
	{"id": &"plant", "title": "순무 씨앗 심기", "text": "5번 칸 순무 씨앗을 들고 갈아 둔 흙에 {use}."},
	{"id": &"water", "title": "물 주기", "text": "2번 칸 물뿌리개를 들고 씨앗 심은 흙에 {use}. 물이 떨어지면 연못에서 채워요."},
	{"id": &"plant_all", "title": "씨앗 모두 심기", "text": "남은 순무 씨앗 {seeds}개도 갈고, 심고, 물을 줘요."},
	{"id": &"sleep", "title": "하루 마치기", "text": "집 문 앞에서 {act}. '잠자기'를 고르면 하루가 끝나고, 물 받은 작물은 밤사이 자라요."},
	{"id": &"go_town", "title": "마을 가 보기", "text": "농장 남쪽 흙길 끝으로 나가면 들꽃 마을이에요."},
	{"id": &"talk", "title": "마을 사람과 인사하기", "text": "마을 사람 앞에서 {act}. 하루 한 번 이야기하면 조금씩 친해져요."},
	{"id": &"buy", "title": "씨앗 사기", "text": "잡화점 앞 미라에게 말을 걸어 '물건 사기'. 가게는 9시부터 17시까지 열어요."},
	{"id": &"harvest", "title": "순무 거두기", "text": "물을 매일 받은 순무는 심은 지 4일 뒤 아침에 다 자라요. 다 자란 순무 옆에서 {act}."},
	{"id": &"ship", "title": "출하 상자에 넣기", "text": "순무를 들고 집 앞 출하 상자에서 {act}. 넣은 물건은 밤사이 팔려요."},
	{"id": &"settle", "title": "아침 정산 보기", "text": "잠자고 일어나면 어제 판 값이 들어와요."},
	{"id": &"done", "title": "이제 자유롭게!", "text": "농사도, 마을 사람과의 우정도 마음 가는 대로 해요. 호감도는 왼쪽 위 '주민'에서 볼 수 있어요."},
]
const START_SEEDS := &"turnip_seeds"
const WIDTH := 300.0
## 해낸 단계의 체크 표시를 보여 주는 시간(초)
const CHECK_SECONDS := 1.0
## 마지막 카드("이제 자유롭게!")가 저절로 닫히는 시간(초)
const DONE_SECONDS := 12.0

signal step_changed(id: StringName)

var save_key := "tutorial"
var step := 0
var enabled := true
var finished := false
var collapsed := false
## 지금 단계와 상관없이 이미 해 본 일: till, plant, water, town, bought, harvested, shipped(값: 출하한 날 번호)
var flags := {}

var _title: Label
var _body: Label
var _progress: Label
var _arrow: Label
var _check: _CheckMark
var _off_button: Button
var _content: VBoxContainer
var _busy := false


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)
	add_to_group(&"tutorial")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	var had_data := SaveGame._pending.has(save_key)
	SaveGame.claim(self)
	if not had_data and GameClock.total_days() >= 7:
		finished = true  # 튜토리얼이 생기기 전 저장으로 이어 하는 사람
	EventBus.tool_used.connect(_on_tool_used)
	EventBus.crop_planted.connect(func(_c: StringName, _cell: Vector2i) -> void: _flag(&"plant"))
	EventBus.crop_harvested.connect(func(_c: StringName, _cell: Vector2i) -> void: _flag(&"harvested"))
	EventBus.item_bought.connect(func(_id: StringName, _n: int) -> void: _flag(&"bought"))
	EventBus.item_shipped.connect(_on_item_shipped)
	EventBus.day_started.connect(func(_d: int) -> void: _check_now())
	EventBus.input_mode_changed.connect(func(_t: bool) -> void: _refresh_text())
	Inventory.changed.connect(_check_now)
	Relationships.changed.connect(func(_id: StringName, _p: int) -> void: _check_now())
	World.location_changed.connect(_on_location_changed)
	# 장소 씬이 World.enter 를 마친 뒤(같은 프레임 끝)에 상태를 본다.
	_check_now.call_deferred()
	_refresh()


# ---------------------------------------------------------------- 진행

func current_id() -> StringName:
	return STEPS[mini(step, STEPS.size() - 1)]["id"]


func is_active() -> bool:
	return enabled and not finished


## 안내를 끈다(되돌릴 수 없다는 확인은 버튼 쪽에서 받는다).
func turn_off() -> void:
	enabled = false
	_refresh()


func _flag(key: StringName, value: Variant = true) -> void:
	flags[key] = value
	_check_now()


func _on_tool_used(tool: int, cell: Vector2i, success: bool) -> void:
	if not success:
		return
	var grid := _grid()
	if tool == ItemData.Tool.HOE and grid and grid.is_tilled(cell):
		flags[&"till"] = true
	elif tool == ItemData.Tool.WATERING_CAN and grid and grid.state(cell).get("watered", false):
		flags[&"water"] = true
	_check_now()


func _on_item_shipped(id: StringName, _count: int) -> void:
	var item := ItemDB.item(id)
	if item and item.kind == ItemData.Kind.PRODUCE:
		flags[&"shipped"] = GameClock.total_days()
	_check_now()


func _on_location_changed(id: StringName) -> void:
	if id == &"town":
		flags[&"town"] = true
	_check_now()


## 지금 단계를 해냈는지 보고, 해냈으면 체크 표시 뒤 다음 단계로 넘어간다.
func _check_now() -> void:
	if not is_active() or _busy or not is_inside_tree():
		return
	if current_id() == &"done":
		_refresh()
		return
	if _satisfied(current_id()):
		_complete()
	else:
		_refresh_text()


func _satisfied(id: StringName) -> bool:
	var grid := _grid()
	match id:
		&"till":
			return flags.has(&"till") or (grid != null and _any_cell(grid, func(c: Dictionary) -> bool: return c["tilled"]))
		&"plant":
			return flags.has(&"plant") or (grid != null and _any_cell(grid, func(c: Dictionary) -> bool: return c["crop"] != &""))
		&"water":
			return flags.has(&"water") or (grid != null and _any_cell(grid, func(c: Dictionary) -> bool: return c["watered"]))
		&"plant_all":
			return Inventory.count_of(START_SEEDS) == 0 or GameClock.total_days() >= 1
		&"sleep":
			return GameClock.total_days() >= 1
		&"go_town":
			return flags.has(&"town") or World.location == &"town"
		&"talk":
			return not Relationships.met.is_empty()
		&"buy":
			return flags.has(&"bought")
		&"harvest":
			return flags.has(&"harvested")
		&"ship":
			return flags.has(&"shipped")
		&"settle":
			return flags.has(&"shipped") and GameClock.total_days() > int(flags[&"shipped"])
	return false


func _complete() -> void:
	var at := step
	_busy = true
	collapsed = false
	_check.visible = true
	_check.pop()
	AudioDirector.play_ui("ui_quest_done")
	_title.add_theme_color_override("font_color", Color(0.3, 0.55, 0.25))
	_refresh_layout()
	await get_tree().create_timer(CHECK_SECONDS, true, false, true).timeout
	if not is_inside_tree():
		return
	_title.remove_theme_color_override("font_color")
	_check.visible = false
	_busy = false
	if step != at:
		# 체크 표시를 보여 주는 사이에 저장을 불러왔다: 불러온 단계를 그대로 둔다.
		_check_now()
		return
	step += 1
	# 이미 해 둔 단계는 건너뛴다.
	while current_id() != &"done" and _satisfied(current_id()):
		step += 1
	step_changed.emit(current_id())
	_refresh()
	if current_id() == &"done":
		_finish_later()


func _finish_later() -> void:
	await get_tree().create_timer(DONE_SECONDS, true, false, true).timeout
	if is_inside_tree() and current_id() == &"done" and not finished:
		finished = true
		_refresh()


func _grid() -> FarmGrid:
	var scene := World.current_scene()
	if scene == null or not is_instance_valid(scene):
		return null
	return scene.get_node_or_null("FarmGrid") as FarmGrid


static func _any_cell(grid: FarmGrid, test: Callable) -> bool:
	for cell: Vector2i in grid.cells:
		if test.call(grid.cells[cell]):
			return true
	return false


# ---------------------------------------------------------------- 모습

func _build() -> void:
	position = Vector2(20, 88)
	custom_minimum_size.x = WIDTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.98, 0.94, 0.85, 0.92)
	style.set_corner_radius_all(14)
	style.set_border_width_all(3)
	style.border_color = Color(0.55, 0.42, 0.3, 0.9)
	style.content_margin_left = 16
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 12
	add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vbox)

	# 머리줄: "할 일 3/11" + 접기 화살표. 누르면 접고 편다.
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(head)
	var tag := Label.new()
	tag.text = "할 일"
	tag.add_theme_font_size_override("font_size", 17)
	tag.add_theme_color_override("font_color", Color(0.6, 0.42, 0.2))
	head.add_child(tag)
	_progress = Label.new()
	_progress.add_theme_font_size_override("font_size", 15)
	_progress.add_theme_color_override("font_color", Color(0.55, 0.47, 0.4))
	_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_progress)
	_arrow = Label.new()
	_arrow.add_theme_font_size_override("font_size", 15)
	_arrow.add_theme_color_override("font_color", Color(0.55, 0.47, 0.4))
	head.add_child(_arrow)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(title_row)
	_check = _CheckMark.new()
	_check.visible = false
	title_row.add_child(_check)
	# 제목은 짧아서 줄바꿈하지 않는다(줄바꿈 라벨은 폭이 정해지기 전 높이를 크게 잡아 카드가 길어진다).
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 21)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_title)

	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 4)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_content)
	# 한글은 글자 사이에서도 줄이 바뀌므로 띄어쓰기 단위로 직접 줄을 나눈다(_wrap_words).
	_body = Label.new()
	_body.custom_minimum_size.x = WIDTH - 32
	_body.add_theme_font_size_override("font_size", 17)
	_body.add_theme_color_override("font_color", Color(0.32, 0.25, 0.2))
	_content.add_child(_body)
	_off_button = Button.new()
	_off_button.text = "안내 끄기"
	_off_button.flat = true
	_off_button.focus_mode = Control.FOCUS_NONE
	_off_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_off_button.add_theme_font_size_override("font_size", 15)
	_off_button.add_theme_color_override("font_color", Color(0.55, 0.47, 0.4))
	_off_button.pressed.connect(_ask_turn_off)
	_content.add_child(_off_button)

	gui_input.connect(_on_gui_input)


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if current_id() == &"done":
			finished = true
		else:
			collapsed = not collapsed
		AudioDirector.play_ui("ui_click")
		_refresh()


func _ask_turn_off() -> void:
	AudioDirector.play_ui("ui_click")
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs == null:
		turn_off()
		return
	var ok: bool = await dialogs.confirm("안내를 끌까요?\n다시 켤 수 없어요.", "끄기", "계속 보기")
	if ok:
		turn_off()


func _refresh() -> void:
	visible = is_active()
	if not visible:
		return
	_refresh_text()
	_refresh_layout()


func _refresh_text() -> void:
	if _title == null:
		return
	var s: Dictionary = STEPS[mini(step, STEPS.size() - 1)]
	_title.text = s["title"]
	_body.text = _wrap_words(_fill(s["text"]), _body, WIDTH - 32)
	var total := STEPS.size() - 1
	_progress.text = "  %d/%d" % [mini(step + 1, total), total] if current_id() != &"done" else "  다 했어요"
	_arrow.text = "▾" if collapsed else "▴"


func _refresh_layout() -> void:
	_content.visible = not collapsed
	_off_button.visible = current_id() != &"done"
	reset_size()


## 띄어쓰기 단위로 줄을 나눈다. 낱말이 칸보다 길 때만 그 안에서 자른다.
static func _wrap_words(text: String, label: Label, width: float) -> String:
	var font := label.get_theme_font("font")
	var size := label.get_theme_font_size("font_size")
	var lines := PackedStringArray()
	var line := ""
	for word in text.split(" ", false):
		var trial := word if line.is_empty() else line + " " + word
		if line.is_empty() or font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
			line = trial
		else:
			lines.append(line)
			line = word
	if not line.is_empty():
		lines.append(line)
	return "\n".join(lines)


func _fill(text: String) -> String:
	var touch := Platform.is_touch
	return text.format({
		"use": "사용 버튼을 눌러요" if touch else "왼쪽 클릭(또는 C)",
		"act": "행동 버튼을 눌러요" if touch else "오른쪽 클릭(또는 E)",
		"seeds": Inventory.count_of(START_SEEDS),
	})


# ---------------------------------------------------------------- 저장

func to_dict() -> Dictionary:
	var f := {}
	for k: StringName in flags:
		f[String(k)] = flags[k]
	return {"step": step, "enabled": enabled, "finished": finished, "collapsed": collapsed, "flags": f}


func from_dict(d: Dictionary) -> void:
	step = clampi(int(d.get("step", 0)), 0, STEPS.size() - 1)
	enabled = bool(d.get("enabled", true))
	finished = bool(d.get("finished", false))
	collapsed = bool(d.get("collapsed", false))
	flags.clear()
	var src: Dictionary = d.get("flags", {})
	for k: String in src:
		flags[StringName(k)] = src[k]
	_refresh()


## 단계를 해냈을 때 튀어나오는 초록 체크 표시.
class _CheckMark:
	extends Control

	const SIZE := 26.0

	func _init() -> void:
		custom_minimum_size = Vector2(SIZE, SIZE)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		pivot_offset = Vector2(SIZE, SIZE) * 0.5

	func pop() -> void:
		scale = Vector2(0.2, 0.2)
		var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(self, "scale", Vector2(1.15, 1.15), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "scale", Vector2.ONE, 0.12)

	func _draw() -> void:
		var c := Vector2(SIZE, SIZE) * 0.5
		draw_circle(c, SIZE * 0.5, Color(0.42, 0.68, 0.32))
		var pts := PackedVector2Array([c + Vector2(-6.5, 0.5), c + Vector2(-2.0, 5.0), c + Vector2(7.0, -5.0)])
		draw_polyline(pts, Color(1, 1, 1), 3.0, true)
