class_name Tutorial
extends PanelContainer
## 처음 며칠 동안 왼쪽 위 "주민" 버튼에 매달려 뜨는 "할 일" 꼬리표.
## 한 번에 한 단계만 보여 주고, 해낸 순간 체크 표시와 소리를 낸 뒤 다음 단계로 넘어간다.
## 이미 해 둔 단계(카드가 뜨기 전에 밭을 갈았다 등)는 건너뛴다.
##
## HUD 가 장소마다 새로 만들어지므로 저장 대상으로 두고(save_key "tutorial"),
## 장소를 옮길 때는 SaveGame.stash / claim 으로 상태를 넘긴다.
## 튜토리얼 기록이 없는 옛 저장(7일 넘게 진행)은 다 끝난 것으로 본다.
## 저장 대상.
##
## 새 게임 첫 아침에는 할아버지의 편지(이 농장을 왜 맡았는지, 하루가 어떻게 도는지)를 먼저 펼친다.
## 기본 할 일을 다 마친 뒤에는 같은 꼬리표가 "새 소식"이 된다: 낚싯대·강아지·요리법·축제·마을 가꾸기·꽃다발처럼
## 새로 할 수 있게 된 일이 생기면 하나씩 띄우고, 해내면 체크 표시와 함께 닫는다(NEWS). 넘기기도 된다.

## 단계: id, 제목, 설명. 설명의 {use} {act} {seeds} 는 입력 방식·상황에 맞게 바뀐다.
const STEPS := [
	{"id": &"till", "title": "괭이로 밭 갈기", "text": "1번 칸 괭이를 들고 울타리 안 풀밭을 바라본 채 {use}."},
	{"id": &"plant", "title": "순무 씨앗 심기", "text": "5번 칸 순무 씨앗을 들고 갈아 둔 흙에 {use}."},
	{"id": &"water", "title": "물 주기", "text": "2번 칸 물뿌리개를 들고 씨앗 심은 흙에 {use}. 물이 떨어지면 연못 가에 서서 물뿌리개를 한 번 더 쓰면 가득 차요."},
	{"id": &"plant_all", "title": "씨앗 모두 심기", "text": "남은 순무 씨앗 {seeds}개도 갈고, 심고, 물을 줘요."},
	{"id": &"sleep", "title": "하루 마치기", "text": "집 문 앞에서 {act}. '잠자기'를 고르면 하루가 끝나고, 물 받은 작물은 밤사이 자라요."},
	{"id": &"mail", "title": "우체통 편지 읽기", "text": "집 오른쪽 우체통에 편지가 왔어요. 우체통 앞에서 {act}."},
	{"id": &"go_town", "title": "마을 가 보기", "text": "농장 남쪽 흙길 끝으로 나가면 들꽃 마을이에요."},
	{"id": &"talk", "title": "마을 사람과 인사하기", "text": "마을 사람 앞에서 {act}. 하루 한 번 이야기하면 조금씩 친해져요."},
	{"id": &"buy", "title": "씨앗 사기", "text": "잡화점 앞 미라에게 말을 걸어 '물건 사기'. 가게는 9시부터 17시까지 열어요."},
	{"id": &"harvest", "title": "순무 거두기", "text": "물을 매일 받은 순무는 심은 지 4일 뒤 아침에 다 자라요. 다 자란 순무 옆에서 {act}."},
	{"id": &"ship", "title": "출하 상자에 넣기", "text": "순무를 들고 집 앞 출하 상자에서 {act}. 넣은 물건은 밤사이 팔려요."},
	{"id": &"settle", "title": "아침 정산 보기", "text": "잠자고 일어나면 어제 판 값이 들어와요."},
	{"id": &"done", "title": "이제 자유롭게!", "text": "농사도, 마을 사람과의 우정도 마음 가는 대로 해요. 다음 목표는 왼쪽 위 '일지'에 있어요. 새로 할 수 있는 일이 생기면 이 쪽지로 알려 드릴게요."},
]
## 단계를 번호로 저장하던 옛 저장(편지 단계가 생기기 전)의 순서
const LEGACY_ORDER: Array[StringName] = [&"till", &"plant", &"water", &"plant_all", &"sleep", &"go_town", &"talk", &"buy", &"harvest", &"ship", &"settle", &"done"]

## 새 소식: 기본 할 일을 마친 뒤, 새로 할 수 있게 된 일을 하나씩 알려 준다. 앞에 있을수록 먼저 띄운다.
## 뜨는 조건은 _news_ready, 해낸 조건은 _news_done. 때를 놓치면 사라지는 것(축제)은 다음 기회에 다시 뜬다.
const NEWS := [
	{"id": &"n_festival", "title": "광장 축제 즐기기", "text": "오늘은 마을 광장 축제 날이에요. 광장의 이장 솔 앞에서 {act}. 함께 축제를 즐길 수 있어요."},
	{"id": &"n_journal", "title": "일지 펼쳐 보기", "text": "왼쪽 위 '일지'를 열어 봐요. 농장 목표를 이루면 상금을 받고, 작물·물고기 도감과 축제 일정도 있어요."},
	{"id": &"n_gift", "title": "주민에게 선물하기", "text": "줄 물건을 핫바에서 고른 채 주민 앞에서 {act}. 좋아하는 걸 주면 훨씬 빨리 친해져요. 한 사람에게 하루 한 번이에요."},
	{"id": &"n_board", "title": "게시판 부탁 들어주기", "text": "광장 게시판에 주민들 부탁이 붙었어요. 부탁한 물건을 가방에 넣고 게시판 앞에서 {act}. 돈과 우정을 함께 받아요."},
	{"id": &"n_fish", "title": "연못에서 낚시하기", "text": "낚싯대를 들고 연못 가에서 물을 바라본 채 {use}. 찌가 쑥 잠기면 한 번, 초록 칸에서 한 번 더 눌러요."},
	{"id": &"n_pet", "title": "강아지와 인사하기", "text": "집 앞 강아지에게 다가가 {act}. 이름을 지어 주고 하루 한 번 쓰다듬으면 정이 들어요."},
	{"id": &"n_cook", "title": "가마솥에서 요리하기", "text": "요리법을 받았어요! 집 왼쪽 가마솥 앞에서 {act}. 재료가 있으면 요리가 되고, 요리는 기력을 많이 채워 줘요."},
	{"id": &"n_bau", "title": "바우에게 물건 맡기기", "text": "나무와 돌이 모였어요. 마을 북동쪽 목수 바우에게 말을 걸면 스프링클러나 마당 꾸미기 물건을 만들어 줘요."},
	{"id": &"n_project", "title": "마을 가꾸기 돕기", "text": "이장 솔이 마을을 고칠 돈과 재료를 모아요. 솔에게 말을 걸고 '마을 가꾸기'를 골라 조금씩 보태요."},
	{"id": &"n_bouquet", "title": "꽃다발 건네기", "text": "아주 가까워진 사람이 생겼어요. 잡화점에서 꽃다발을 사 들고, 8하트가 된 미라·윤슬·도담 앞에서 {act}. 사귀게 되면 결혼도 할 수 있어요."},
	{"id": &"n_propose", "title": "청혼하기", "text": "사귀는 사람과 10하트가 됐어요. 바우가 만든 나무 기러기를 들고 그 사람 앞에서 {act}. 사흘 뒤 광장에서 혼례를 올려요."},
]
const START_SEEDS := &"turnip_seeds"
const WIDTH := 310.0
## 좁은 세로 화면에서 일력 옆에 들어가게 줄일 때의 가장 좁은 폭
const MIN_WIDTH := 232.0
## 꼬리표 폭에서 안쪽 글 폭을 뺀 값(왼쪽 구멍 자리 44px, 오른쪽 여백 16px)
const BODY_PAD := 60.0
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
## 지금 단계와 상관없이 이미 해 본 일: till, plant, water, town, bought, harvested, shipped(값: 출하한 날 번호),
## intro(할아버지 편지), journal(일지를 열었다), gift(선물했다), crafted(바우가 만들어 줬다)
var flags := {}
## 새 소식: 해냈거나 넘긴 것(id → true), 지금 띄운 것
var news_done := {}
var news_now: StringName = &""

var _title: Label
var _body: Label
var _progress: Label
var _arrow: Label
var _check: _CheckMark
var _off_button: Button
var _skip_button: Button
var _tag: Label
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
	for sig: Signal in [Mail.changed, Fishing.changed, Pet.changed, Cooking.changed, TownProjects.changed,
			Romance.changed, Festivals.changed, Requests.changed]:
		sig.connect(_check_now)
	PlayerState.crafted.connect(func(_id: StringName) -> void: _flag(&"crafted"))
	# 장소 씬이 World.enter 를 마친 뒤(같은 프레임 끝)에 상태를 본다.
	_check_now.call_deferred()
	_refresh()
	_open_intro_letter.call_deferred()


# ---------------------------------------------------------------- 진행

func current_id() -> StringName:
	if finished:
		return news_now
	return STEPS[mini(step, STEPS.size() - 1)]["id"]


func is_active() -> bool:
	return enabled and (not finished or news_now != &"")


## 지금 띄운 것이 새 소식인지(기본 할 일을 마친 뒤)
func is_news() -> bool:
	return finished and news_now != &""


## 다른 곳에서 알려 주는 일(일지를 열었다 등)
func note(key: StringName) -> void:
	_flag(key)


## 새 게임 첫 아침: 할아버지의 편지를 펼친다(한 번만). 우체통에도 남는다.
func _open_intro_letter() -> void:
	if not World.intro_pending or flags.has(&"intro") or step != 0 or finished or GameClock.total_days() != 0 or World.location != &"farm":
		return
	World.intro_pending = false
	flags[&"intro"] = true
	var i := Mail.deliver_now(&"grandpa")
	await get_tree().create_timer(0.7, true, false, true).timeout
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs == null or not is_inside_tree() or i < 0 or Mail.inbox.size() <= i or bool(dialogs.get("_open")):
		return
	await dialogs.call("_letter", i)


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
	if not enabled or _busy or not is_inside_tree():
		return
	if not Relationships.gifted_today.is_empty():
		flags[&"gift"] = true
	if finished:
		_check_news()
		return
	if current_id() == &"done":
		_refresh()
		return
	if _satisfied(current_id()):
		_complete()
	else:
		_refresh_text()


# ---------------------------------------------------------------- 새 소식

func _check_news() -> void:
	if news_now != &"":
		if _news_done(news_now):
			_complete()
			return
		if not _news_ready(news_now):
			# 때를 놓쳤다(축제가 끝났다 등): 내려 두고 다음 기회에 다시 띄운다.
			news_now = &""
	if news_now == &"":
		news_now = _pick_news()
		if news_now != &"":
			collapsed = false
			step_changed.emit(news_now)
			AudioDirector.play_ui("ui_notify")
	_refresh()


## 띄울 새 소식: 아직 안 한 것 중 지금 할 수 있는 첫 번째. 이미 해 둔 것은 조용히 지운다.
func _pick_news() -> StringName:
	for n: Dictionary in NEWS:
		var id: StringName = n["id"]
		if news_done.has(id):
			continue
		if _news_done(id):
			news_done[id] = true
			continue
		if _news_ready(id):
			return id
	return &""


func _news_ready(id: StringName) -> bool:
	match id:
		&"n_festival":
			return Festivals.is_on() and not Festivals.has_played()
		&"n_journal":
			return true
		&"n_gift":
			return not Relationships.met.is_empty()
		&"n_board":
			return not Requests.active.is_empty()
		&"n_fish":
			return Fishing.rod_given
		&"n_pet":
			return Pet.adopted
		&"n_cook":
			return not Cooking.known.is_empty()
		&"n_bau":
			return Relationships.has_met(&"bau") and Inventory.count_of(&"wood") >= 10 and Inventory.count_of(&"stone") >= 5
		&"n_project":
			return TownProjects.unlocked() and TownProjects.current() != &""
		&"n_bouquet":
			return Romance.bouquet_on_sale() and Romance.partner == &"" and not Romance.is_married()
		&"n_propose":
			return Romance.partner != &"" and not Romance.engaged and Relationships.hearts(Romance.partner) >= Romance.PROPOSE_HEARTS
	return false


func _news_done(id: StringName) -> bool:
	match id:
		&"n_festival":
			return Festivals.is_on() and Festivals.has_played()
		&"n_journal":
			return flags.has(&"journal")
		&"n_gift":
			return flags.has(&"gift")
		&"n_board":
			return Requests.done_count > 0
		&"n_fish":
			return not Fishing.records.is_empty()
		&"n_pet":
			return Pet.named() and Pet.affection > 0
		&"n_cook":
			return Cooking.kinds_cooked() > 0
		&"n_bau":
			return flags.has(&"crafted")
		&"n_project":
			return not TownProjects.given.is_empty() or not TownProjects.finished.is_empty()
		&"n_bouquet":
			return Romance.partner != &"" or Romance.is_married()
		&"n_propose":
			return Romance.engaged or Romance.is_married()
	return true


func _news_entry(id: StringName) -> Dictionary:
	for n: Dictionary in NEWS:
		if n["id"] == id:
			return n
	return STEPS[STEPS.size() - 1]


## 이 새 소식은 넘긴다(다시 띄우지 않는다).
func skip_news() -> void:
	if news_now == &"":
		return
	news_done[news_now] = true
	news_now = &""
	AudioDirector.play_ui("ui_click")
	_check_news()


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
		&"mail":
			return Mail.inbox.any(func(l: Dictionary) -> bool: return l["read"] and l["id"] != &"grandpa")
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
	if is_news():
		news_done[news_now] = true
	_busy = true
	collapsed = false
	_check.visible = true
	_check.pop()
	AudioDirector.play_ui("ui_quest_done")
	_title.add_theme_color_override("font_color", Look.SPROUT)
	_refresh_layout()
	await get_tree().create_timer(CHECK_SECONDS, true, false, true).timeout
	if not is_inside_tree():
		return
	_title.add_theme_color_override("font_color", Look.INK)
	_check.visible = false
	_busy = false
	if finished:
		if news_now != &"":
			news_done[news_now] = true
		news_now = &""
		_check_news()
		return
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
		_check_news()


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
	# 주민 수첩 버튼에 노끈으로 매달린 꼬리표
	position = Vector2(26, 98)
	custom_minimum_size.x = WIDTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = &"TagPanel"

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vbox)

	# 머리줄: "할 일 3/11" + 접기 화살표. 누르면 접고 편다.
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(head)
	_tag = Look.hand(tr("할 일"), Look.SIZE_M, Look.INK_SOFT)
	head.add_child(_tag)
	_progress = Look.hand("", Look.SIZE_S, Look.INK_SOFT)
	_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_progress)
	_arrow = Look.hand("", Look.SIZE_S, Look.INK_SOFT)
	head.add_child(_arrow)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(title_row)
	_check = _CheckMark.new()
	_check.visible = false
	title_row.add_child(_check)
	# 제목은 짧아서 줄바꿈하지 않는다(줄바꿈 라벨은 폭이 정해지기 전 높이를 크게 잡아 카드가 길어진다).
	_title = Look.hand("", 25)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_title)

	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 2)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_content)
	# 한글은 글자 사이에서도 줄이 바뀌므로 띄어쓰기 단위로 직접 줄을 나눈다(_wrap_words).
	_body = Look.body("", Look.SIZE_S + 2)
	_body.custom_minimum_size.x = WIDTH - BODY_PAD
	_content.add_child(_body)
	_off_button = Button.new()
	_off_button.text = tr("안내 끄기")
	_off_button.theme_type_variation = &"LinkButtonFlat"
	_off_button.focus_mode = Control.FOCUS_NONE
	_off_button.pressed.connect(_ask_turn_off)
	# 링크 줄: 새 소식이면 "넘기기"도
	var links := HBoxContainer.new()
	links.alignment = BoxContainer.ALIGNMENT_END
	links.add_theme_constant_override("separation", 14)
	links.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(links)
	_skip_button = Button.new()
	_skip_button.text = tr("넘기기")
	_skip_button.theme_type_variation = &"LinkButtonFlat"
	_skip_button.focus_mode = Control.FOCUS_NONE
	_skip_button.pressed.connect(skip_news)
	links.add_child(_skip_button)
	links.add_child(_off_button)

	gui_input.connect(_on_gui_input)


## 오른쪽에 room 만큼만 자리가 있다(세로 휴대폰에서는 일력이 바로 옆에 온다). HUD 가 화면 크기가 바뀔 때마다 부른다.
func fit_width(room: float) -> void:
	var w := clampf(room, MIN_WIDTH, WIDTH)
	if is_equal_approx(w, custom_minimum_size.x):
		return
	custom_minimum_size.x = w
	_body.custom_minimum_size.x = w - BODY_PAD
	_refresh()


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if current_id() == &"done" and not finished:
			finished = true
			_check_news()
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
	var ok: bool = await dialogs.confirm(tr("안내를 끌까요?\n다시 켤 수 없어요."), tr("끄기"), tr("계속 보기"))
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
	var s: Dictionary = _news_entry(news_now) if is_news() else STEPS[mini(step, STEPS.size() - 1)]
	_title.text = tr(s["title"])
	_body.text = _wrap_words(_fill(tr(s["text"])), _body, custom_minimum_size.x - BODY_PAD)
	var total := STEPS.size() - 1
	if is_news():
		_tag.text = tr("새 소식")
		_progress.text = ""
	else:
		_tag.text = tr("할 일")
		_progress.text = "  %d/%d" % [mini(step + 1, total), total] if current_id() != &"done" else "  " + tr("다 했어요")
	_arrow.text = "▼" if collapsed else "▲"


func _refresh_layout() -> void:
	_content.visible = not collapsed
	_off_button.visible = current_id() != &"done"
	_skip_button.visible = is_news()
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
	var use := tr("사용 버튼을 눌러요") if touch else tr("왼쪽 클릭(또는 C)")
	var act := tr("행동 버튼을 눌러요") if touch else tr("오른쪽 클릭(또는 E)")
	if Platform.is_pad:
		use = tr("X 단추를 눌러요")
		act = tr("A 단추를 눌러요")
	return text.format({
		"use": use,
		"act": act,
		"seeds": Inventory.count_of(START_SEEDS),
	})


# ---------------------------------------------------------------- 저장

func to_dict() -> Dictionary:
	var f := {}
	for k: StringName in flags:
		f[String(k)] = flags[k]
	return {"step": step, "step_id": String(STEPS[mini(step, STEPS.size() - 1)]["id"]), "enabled": enabled,
		"finished": finished, "collapsed": collapsed, "flags": f,
		"news_done": news_done.keys().map(func(k: StringName) -> String: return String(k)), "news_now": String(news_now)}


func from_dict(d: Dictionary) -> void:
	# 단계는 이름으로 찾는다(단계가 늘어도 이어지게). 이름이 없는 옛 저장은 옛 순서의 번호로.
	var sid := StringName(d.get("step_id", ""))
	if sid == &"":
		sid = LEGACY_ORDER[clampi(int(d.get("step", 0)), 0, LEGACY_ORDER.size() - 1)]
	step = 0
	for i in STEPS.size():
		if STEPS[i]["id"] == sid:
			step = i
	enabled = bool(d.get("enabled", true))
	finished = bool(d.get("finished", false))
	collapsed = bool(d.get("collapsed", false))
	flags.clear()
	var src: Dictionary = d.get("flags", {})
	for k: String in src:
		flags[StringName(k)] = src[k]
	news_done.clear()
	for k: String in d.get("news_done", []):
		news_done[StringName(k)] = true
	news_now = StringName(d.get("news_now", ""))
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
		draw_circle(c, SIZE * 0.5, Look.SPROUT)
		draw_arc(c, SIZE * 0.5, 0.0, TAU, 32, Look.INK, 1.5, true)
		var pts := PackedVector2Array([c + Vector2(-6.5, 0.5), c + Vector2(-2.0, 5.0), c + Vector2(7.0, -5.0)])
		draw_polyline(pts, Look.PAGE, 3.0, true)
