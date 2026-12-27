extends Node
## 장소(농장·마을) 사이 이동, 하루가 끝나는 순서, 날씨를 맡는다.
##
## 장소 씬은 _ready 에서 World.enter(self, id) 를 부른다. 그러면
##   - 이동해 온 경우 지정한 출발점(Spawns/<이름>)에 플레이어를 세우고
##   - 새 하루가 시작돼야 하면 GameClock.start_day() 를 부른다.
## 장소를 떠날 때 그 씬의 저장 대상(밭, 출하 상자 등)은 SaveGame.stash 로 맡겨 두었다가
## 다시 들어오면 각 노드가 SaveGame.claim 으로 되찾는다. 그래서 마을에 다녀와도 밭이 그대로다.
##
## 하루가 끝나면(잠자기·26시 쓰러짐) 어디에 있든 농장으로 돌아와
## 출하 정산 → 밤사이 작물 성장(비 오는 날은 자동 물주기, 계절이 바뀌면 시듦) → 기력 회복 → 정산 화면 → 저장 → 아침 순서로 진행한다.
## 저장 대상.

signal location_changed(id: StringName)
signal weather_changed(weather: StringName)

const LOCATIONS := {
	&"farm": "res://scenes/farm.tscn",
	&"town": "res://scenes/town.tscn",
}
const SUNNY := &"sunny"
const RAIN := &"rain"
## 겨울에만 온다. 밭을 적시지 않고 주민 일과도 그대로다(보기와 조명만 흐림).
const SNOW := &"snow"
const FADE_SECONDS := 0.35
## 한국어 원문. 화면에 보일 때는 weekday()로 옮긴다.
const WEEKDAYS := ["월", "화", "수", "목", "금", "토", "일"]

var save_key := "world"
## 지금 있는 장소 id.
var location: StringName = &""
var weather: StringName = SUNNY
var tomorrow: StringName = SUNNY
## 테스트용: 하루 정산 화면을 기다리지 않는다.
var auto_continue := false
## 첫 화면의 "새 게임"으로 막 시작했다: 첫 아침에 할아버지의 편지를 펼친다(Tutorial 이 쓰고 끈다).
## 검사처럼 장소 씬을 바로 불러오는 경우에는 펼치지 않는다.
var intro_pending := false
## 하루 중간 저장을 하는지. 첫 화면에서 시작한 게임만 켠다(검사처럼 장소 씬을 바로 불러오는 경우에는 파일을 남기지 않게).
var keeps_today := false
## 하루 중간 저장을 이어 하는 중: 장소에 들어가면 아침 대신 그 자리·시각에서 시작한다(enter 가 쓰고 비운다).
var _resume: Dictionary = {}
## 테스트용: 비우지 않으면 날씨를 이 값으로 고정한다.
var forced_weather: StringName = &""

var _current: Node
var _pending_spawn: StringName = &""
var _needs_day_start := true
var _busy := false
var _rng := RandomNumberGenerator.new()
var _fade: ColorRect
## 어두운 사이 가운데 뜨는 "불러오는 중" 카드
var _loading: LoadingCard
## 묶음이 다 오기 전에 출입구에 들어섰던 장소(준비되면 알려 주거나, 아직 길목에 서 있으면 바로 넘어간다)
var _asked_for: Dictionary = {}  # 장소 id -> 출발점 이름


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"saveable")
	_rng.randomize()
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.07, 0.09, 0.08, 0.0)  # 먹색 어둠(Look.INK 쪽으로 기운 검정)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	_loading = LoadingCard.new()
	layer.add_child(_loading)
	ContentPacks.pack_ready.connect(_on_pack_ready)
	EventBus.day_ended.connect(_on_day_ended)
	EventBus.time_changed.connect(_late_night_warning)
	# 게임 시간 두 시간(현실 1분쯤)마다 하던 자리를 남긴다. 탭을 가리거나 창을 닫을 때도(_notification).
	EventBus.time_changed.connect(func(m: int) -> void:
		if m % 120 == 0 and m > GameClock.DAY_START_MINUTES:
			keep_today())
	# 웹에는 앱이 뒤로 갔다는 알림(APPLICATION_FOCUS_OUT)이 오지 않는다. 탭을 가리거나 닫을 때를 브라우저에게 직접 듣는다.
	if OS.has_feature("web"):
		_on_hidden = JavaScriptBridge.create_callback(func(_args: Array) -> void: keep_today())
		JavaScriptBridge.get_interface("window").cozyAcresHidden = _on_hidden
		JavaScriptBridge.eval("""document.addEventListener('visibilitychange', function () {
			if (document.visibilityState === 'hidden') window.cozyAcresHidden();
		});
		window.addEventListener('pagehide', function () { window.cozyAcresHidden(); });""", true)


## 붙잡아 두지 않으면 사라지는 브라우저 콜백
var _on_hidden: JavaScriptObject


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST]:
		keep_today()


# ---------------------------------------------------------------- 게임 시작

## 저장을 지우고 처음부터 시작한다.
func new_game() -> void:
	SaveGame.delete_slot()
	reset_state()
	intro_pending = true
	begin_game()


## 게임 상태를 처음으로 되돌린다(새 게임, 첫 화면으로 돌아갈 때). 저장 파일은 건드리지 않는다.
func reset_state() -> void:
	SaveGame.clear_pending()
	GameClock.reset()
	Inventory.reset()
	PlayerState.reset()
	Relationships.reset()
	Requests.reset()
	Journal.reset()
	Festivals.reset()
	Forage.reset()
	Fishing.reset()
	Mail.reset()
	Cooking.reset()
	Romance.reset()
	Pet.reset()
	Decorations.reset()
	TownProjects.reset()
	Buildings.reset()
	WinterDays.reset()
	Hints.reset()
	YearBook.reset()
	weather = SUNNY
	tomorrow = SUNNY
	location = &""
	_needs_day_start = true
	_resume = {}


## 하던 자리를 남긴다: 껐다 켜도 오늘 한 일이 그대로 있게. 하루가 넘어가거나 장소를 바꾸는 중에는 하지 않는다.
func keep_today() -> bool:
	if not keeps_today or _busy or not GameClock.running or not is_instance_valid(_current):
		return false
	var player := _current.get_node_or_null("Player") as Player
	if player == null:
		return false
	return SaveGame.save_today({
		"minutes": GameClock.minutes - GameClock.minutes % 10,
		"location": String(location),
		"x": player.global_position.x, "z": player.global_position.z,
		"face_x": player.facing.x, "face_z": player.facing.z,
	})


## 첫 화면으로 돌아간다. 하던 자리는 남겨 두고 간다.
func to_title() -> void:
	if _busy:
		return
	keep_today()
	keeps_today = false
	get_tree().paused = false
	reset_state()
	_current = null
	get_tree().change_scene_to_file("res://scenes/boot.tscn")


## 지금 장소를 다시 만든다(게임 중 언어를 바꿨을 때). 플레이어 자리·방향은 그대로 둔다.
func reload_location() -> void:
	if _busy or not is_instance_valid(_current):
		return
	_busy = true
	var player := _current.get_node_or_null("Player") as Player
	var pos := player.global_position if player else Vector3.ZERO
	var dir := player.facing if player else Vector3.BACK
	_swap(location, &"")
	await get_tree().process_frame
	var p := _current.get_node_or_null("Player") as Player if is_instance_valid(_current) else null
	if p:
		p.global_position = pos
		p.face_direction(dir)
		var cam := _current.get_node_or_null("CameraRig") as Node3D
		if cam:
			cam.global_position = pos
	get_tree().paused = false
	_busy = false


## 첫 화면에서 부른다. 저장이 있으면 불러와 농장 아침에서(하루 중간 저장이면 하던 자리에서) 시작한다.
func begin_game() -> void:
	_resume = {}
	var start := &"farm"
	if SaveGame.load_slot():
		_resume = SaveGame.session
	else:
		weather = _roll_weather(1)
		tomorrow = _roll_weather(2)
	_needs_day_start = _resume.is_empty()
	_pending_spawn = &"wake"
	if not _resume.is_empty():
		GameClock.minutes = clampi(int(_resume.get("minutes", 0)), GameClock.DAY_START_MINUTES, GameClock.DAY_END_MINUTES - 10)
		# 첫날 할아버지의 편지를 읽기 전에 껐으면 다시 펼친다(읽었으면 Tutorial 이 거른다).
		intro_pending = true
		var was := StringName(str(_resume.get("location", "")))
		var pack := ContentPacks.pack_for_location(was)
		if was != start and LOCATIONS.has(was):
			# 웹에서 마을 묶음을 아직 받지 못했으면 농장 집 앞에서 잇는다(시각과 한 일은 그대로).
			if pack == &"" or ContentPacks.is_ready(pack):
				start = was
			else:
				_resume.erase("x")
	keeps_today = true
	# 첫 장소도 어두운 화면에서 셰이더를 미리 컴파일한 뒤 밝힌다.
	_fade.color.a = 1.0
	await _show_loading()
	var next: Node = (ResKeep.load_kept(LOCATIONS[start]) as PackedScene).instantiate()
	var old := get_tree().current_scene
	get_tree().root.add_child(next)
	get_tree().current_scene = next
	if old:
		old.queue_free()
	await get_tree().process_frame
	await Warmup.sweep(next)
	_loading.vanish()
	await _fade_to(0.0)
	if SaveGame.recovered:
		SaveGame.recovered = false
		EventBus.toast.emit(tr("저장 파일이 망가져서 하루 전 저장으로 되돌렸어요"))


## 장소 씬이 _ready 끝에서 부른다.
func enter(scene: Node, id: StringName) -> void:
	_current = scene
	location = id
	if _pending_spawn != &"":
		_place_player(_pending_spawn)
		_pending_spawn = &""
	var resuming := not _resume.is_empty()
	if resuming:
		_stand_where_left(_resume)
		_resume = {}
	location_changed.emit(id)
	# 브라우저 검사(tests/web/smoke.py)가 이 줄을 기다린다.
	print("[World] %s 들어옴" % id)
	# 웹: 페이지의 로딩 카드가 아직 덮고 있으면 걷는다(첫 화면을 건너뛴 ?autostart 등). 이미 걷었으면 아무 일 없음.
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.cozyAcresReady && window.cozyAcresReady()", true)
	# 웹: 농장이 뜨면 마을 에셋 묶음을 뒤에서 받기 시작한다.
	ContentPacks.ensure_all()
	# 브라우저 검사용: 주소에 ?walk_town 이 있으면 묶음을 받은 뒤 농장 길목으로 걸어 들어가 마을에 간다(tests/web/smoke.py).
	if id == &"farm" and OS.has_feature("web") and str(JavaScriptBridge.eval("window.location.search", true)).contains("walk_town"):
		_walk_to_town.call_deferred()
	# 끊김 재기(?probe=초 또는 -- --probe=초): 봇이 놀며 프레임 시간을 잰다(src/core/perf_probe.gd).
	if get_node_or_null("PerfProbe") == null:
		var probe_seconds := PerfProbe.requested_seconds()
		if probe_seconds > 0.0:
			var probe := PerfProbe.new()
			probe.seconds = probe_seconds
			add_child(probe)
	if _needs_day_start:
		_needs_day_start = false
		GameClock.start_day()
	elif resuming:
		GameClock.resume_day()


## 하루 중간 저장에 적힌 자리에 플레이어를 세운다. 자리가 없으면(농장으로 대신 온 경우) 출발점 그대로 둔다.
func _stand_where_left(where: Dictionary) -> void:
	var player := _current.get_node_or_null("Player") as Player
	if player == null or not where.has("x") or not where.has("z"):
		return
	var pos := Vector3(float(where["x"]), player.global_position.y, float(where["z"]))
	player.global_position = pos
	player.velocity = Vector3.ZERO
	var dir := Vector3(float(where.get("face_x", 0.0)), 0.0, float(where.get("face_z", 1.0)))
	if dir.length() > 0.1:
		player.face_direction(dir.normalized())
	var cam := _current.get_node_or_null("CameraRig") as Node3D
	if cam:
		cam.global_position = pos


func current_scene() -> Node:
	return _current


func is_busy() -> bool:
	return _busy


## 밤이 깊으면 알린다: 자정, 새벽 1시, 1시 30분. 26시(새벽 2시)가 되면 쓰러진다.
func _late_night_warning(m: int) -> void:
	var text := ""
	match m:
		24 * 60:
			text = tr("벌써 자정이에요. 새벽 2시가 되기 전에 잠자리에 드세요")
		25 * 60:
			text = tr("새벽 1시예요. 졸음이 쏟아져요")
		25 * 60 + 30:
			text = tr("눈이 감겨요… 30분 안에 자지 않으면 쓰러져요")
	if text != "":
		EventBus.toast.emit(text)
		AudioDirector.play_ui("ui_notify")


func is_raining() -> bool:
	return weather == RAIN


func is_snowing() -> bool:
	return weather == SNOW


## 하늘이 흐린 정도(조명용): 비 1, 눈 0.7, 맑음 0.
func overcast() -> float:
	return 1.0 if weather == RAIN else (0.7 if weather == SNOW else 0.0)


## 요일 짧은 이름(고른 언어로). 예: "월" / "Mon"
func weekday() -> String:
	return tr(WEEKDAYS[weekday_index()])


## 0 = 월요일 … 6 = 일요일. 1일이 월요일이다.
func weekday_index() -> int:
	return (GameClock.day - 1) % 7


func weather_name(w: StringName = &"") -> String:
	if w == &"":
		w = weather
	if w == RAIN:
		return tr("비")
	if w == SNOW:
		return tr("눈")
	return tr("맑음")


# ---------------------------------------------------------------- 장소 이동

## 출입구(LocationExit)가 부른다. 화면을 어둡게 하고 장소를 바꾼 뒤 다시 밝힌다.
## 그 장소의 에셋 묶음(웹의 마을)이 아직 다 오지 않았으면 화면을 막고 기다리지 않는다: 진행률만 알려 주고
## 농장에서 계속 놀게 둔 뒤, 다 오면 알려 준다(그때까지 길목에 서 있으면 바로 넘어간다).
func travel(to: StringName, spawn: StringName) -> void:
	if _busy or not LOCATIONS.has(to) or not GameClock.running:
		return
	var pack := ContentPacks.pack_for_location(to)
	if pack != &"" and not ContentPacks.is_ready(pack):
		_not_ready_yet(to, spawn, pack)
		return
	_busy = true
	get_tree().paused = true
	EventBus.prompt_changed.emit("")
	await _fade_to(1.0)
	await _show_loading()
	_swap(to, spawn)
	await get_tree().process_frame
	# 화면이 어두운 동안 장소 전체를 한 번 훑어 그려 셰이더를 미리 컴파일한다(걷다가 처음 보이는 순간 멈추지 않게).
	await Warmup.sweep(_current)
	get_tree().paused = false
	_loading.vanish()
	await _fade_to(0.0)
	_busy = false
	keep_today()


func _not_ready_yet(to: StringName, spawn: StringName, pack: StringName) -> void:
	var failed := ContentPacks.has_failed(pack)
	ContentPacks.ensure(pack)
	_asked_for[to] = spawn
	if failed:
		EventBus.toast.emit(tr("마을을 받지 못해 다시 받고 있어요. 준비되면 알려 드릴게요"))
	else:
		EventBus.toast.emit(tr("마을을 준비하는 중이에요 (%d%%). 준비되면 알려 드릴게요") % int(ContentPacks.progress(pack) * 100.0))


## 묶음이 다 왔다: 기다리던 장소가 있으면 알려 주고, 아직 그 길목에 서 있으면 바로 넘어간다.
func _on_pack_ready(pack: StringName) -> void:
	for to: StringName in _asked_for.keys():
		if ContentPacks.pack_for_location(to) != pack:
			continue
		var spawn: StringName = _asked_for[to]
		_asked_for.erase(to)
		if not GameClock.running or location == to:
			continue
		var exit := _exit_with_player(to)
		if exit and not _busy:
			travel(to, spawn)
		else:
			EventBus.toast.emit(tr("마을 준비가 끝났어요. 이제 마을에 갈 수 있어요"))


## 플레이어가 지금 들어서 있는, to 로 가는 출입구
func _exit_with_player(to: StringName) -> LocationExit:
	if not is_instance_valid(_current):
		return null
	var player := _current.get_node_or_null("Player") as Node3D
	if player == null:
		return null
	for c in _current.get_children():
		if c is LocationExit and c.to == to and (c as LocationExit).overlaps_body(player):
			return c
	return null


func _swap(to: StringName, spawn: StringName) -> void:
	var parent: Node = get_tree().root
	var was_current := true
	if is_instance_valid(_current):
		parent = _current.get_parent()
		was_current = _current == get_tree().current_scene
		SaveGame.stash(_current)
		parent.remove_child(_current)
		_current.queue_free()
	_current = null
	_pending_spawn = spawn
	# 장소 씬은 한 번 읽으면 붙잡아 둔다(오갈 때마다 다시 읽지 않게).
	var next: Node = (ResKeep.load_kept(LOCATIONS[to]) as PackedScene).instantiate()
	parent.add_child(next)
	if was_current:
		get_tree().current_scene = next


## 브라우저 검사용(?walk_town): 출입구 바로 앞에 서서 아래로 걸어 마을로 간다. 출입구·묶음·마을 씬을 실제 흐름대로 지난다.
func _walk_to_town() -> void:
	while not ContentPacks.is_ready(&"town") and not ContentPacks.has_failed(&"town"):
		await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(1.0).timeout
	var player := _current.get_node_or_null("Player") as Node3D if is_instance_valid(_current) else null
	if player == null or location != &"farm":
		return
	# 새 게임 첫 아침의 할아버지 편지가 펼쳐져 있으면 사람이 "다 읽었어요"를 누르듯 닫는다.
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs and dialogs.get("_open"):
		dialogs.emit_signal("_menu_closed", -1)
		await get_tree().create_timer(0.3).timeout
	player.global_position = Vector3(8.5, 0.0, 24.5)
	print("[World] 마을 길목으로 걷는 중")
	Input.action_press(&"move_down")
	await get_tree().create_timer(2.0).timeout
	Input.action_release(&"move_down")


func _place_player(spawn: StringName) -> void:
	if not is_instance_valid(_current):
		return
	var marker := _current.get_node_or_null("Spawns/%s" % spawn) as Node3D
	var player := _current.get_node_or_null("Player") as Player
	if marker == null or player == null:
		return
	player.global_position = marker.global_position
	player.velocity = Vector3.ZERO
	player.face_direction(marker.global_basis.z)
	var cam := _current.get_node_or_null("CameraRig") as Node3D
	if cam:
		cam.global_position = marker.global_position


## 어두운 화면 가운데 "불러오는 중" 카드를 바로 띄우고, 한 번 그려질 때까지 기다린다
## (곧 이어지는 장소 읽기가 프레임을 붙잡아도 카드가 보이게).
func _show_loading() -> void:
	_loading.appear(true)
	# 다음 프레임 처리 직전이면 앞 프레임이 그려진 뒤다(헤드리스에서도 멈추지 않게 frame_post_draw 대신).
	await get_tree().process_frame
	await get_tree().process_frame
	# 카드가 화면을 가린 동안 웹 소리를 미리 Sample 로 바꿔 둔다(처음 틀 때 멈칫하지 않게).
	AudioDirector.register_pending_samples()


## 지금 "불러오는 중" 카드가 떠 있는지(검사용)
func loading_shown() -> bool:
	return _loading.is_showing()


func _fade_to(alpha: float) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", alpha, FADE_SECONDS)
	await tw.finished


# ---------------------------------------------------------------- 하루 끝

func _on_day_ended(_finished_day: int) -> void:
	# GameClock 은 이미 날짜를 넘긴 상태다(계절이 바뀌었으면 새 계절).
	_busy = true
	if location != &"farm" or not is_instance_valid(_current):
		get_tree().paused = true
		await _fade_to(1.0)
		await _show_loading()
		_swap(&"farm", &"wake")
		await get_tree().process_frame
		await Warmup.sweep(_current)
		get_tree().paused = false
		_loading.hide()
		_fade.color.a = 0.0
	var farm := _current
	# 26시에 쓰러지면 가진 돈 일부를 잃는다(정산 전 돈 기준).
	var lost := 0
	if GameClock.passed_out:
		lost = Balance.data.pass_out_penalty(PlayerState.money)
		PlayerState.add_money(-lost)
	var sales: Dictionary = farm.call("settle_shipping")
	PlayerState.add_money(sales["total"])
	Journal.add_sales(int(sales["total"]))

	weather = forced_weather if forced_weather != &"" else tomorrow
	tomorrow = _roll_weather(GameClock.day + 1)
	farm.call("advance_night", is_raining())
	PlayerState.rest(GameClock.passed_out, GameClock.ended_at_minutes)
	weather_changed.emit(weather)

	if not auto_continue:
		EventBus.show_day_summary.emit({
			"date": "%s (%s)" % [GameClock.format_date(), weekday()],
			"lines": sales["lines"],
			"total": sales["total"],
			"passed_out": GameClock.passed_out,
			"lost": lost,
			"money": PlayerState.money,
			"weather": weather_name(weather),
			"tomorrow": weather_name(tomorrow),
		})
		await EventBus.day_summary_closed
	if YearBook.is_new_year():
		if not auto_continue:
			EventBus.show_year_review.emit(YearBook.review())
			await EventBus.year_review_closed
		YearBook.begin_year()
	SaveGame.save()
	_place_player(&"wake")
	_busy = false
	GameClock.start_day()


## 그 날(day: 이번 계절 안의 날짜) 날씨를 정한다. 계절 첫날은 늘 맑다.
func _roll_weather(day: int) -> StringName:
	if forced_weather != &"":
		return forced_weather
	if day > GameClock.DAYS_PER_SEASON or day == 1:
		return SUNNY
	var fixed: Dictionary = Balance.data.first_spring_weather
	if GameClock.year == 1 and GameClock.season == GameClock.Season.SPRING and fixed.has(day):
		return fixed[day]
	if GameClock.season == GameClock.Season.WINTER:
		return SNOW if _rng.randf() < Balance.data.snow_chance else SUNNY
	# 축제 날은 비가 오지 않는다(난수는 똑같이 뽑아 다른 날 날씨가 바뀌지 않게 한다).
	var roll := _rng.randf()
	if Festivals.is_day(GameClock.season, day):
		return SUNNY
	return RAIN if roll < Balance.data.rain_chance[GameClock.season] else SUNNY


## 테스트·디버그용: 오늘 날씨를 바로 바꾼다.
func set_weather(w: StringName) -> void:
	weather = w
	weather_changed.emit(w)


# ---------------------------------------------------------------- 저장

func to_dict() -> Dictionary:
	return {"weather": String(weather), "tomorrow": String(tomorrow), "rng_state": _rng.state}


func from_dict(d: Dictionary) -> void:
	weather = StringName(d.get("weather", SUNNY))
	tomorrow = StringName(d.get("tomorrow", SUNNY))
	if d.has("rng_state"):
		_rng.state = int(d["rng_state"])
	weather_changed.emit(weather)
