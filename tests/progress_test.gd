extends Node
## 성장·목표 검사: 마을 게시판 부탁(Requests), 바우의 도구 손보기(PlayerState.UPGRADES), 계절 대사.
##   godot --headless --path . res://tests/progress_test.tscn

var _failures: PackedStringArray = []
var _farm: Node3D
var _player: Player
var _grid: Node


func _ready() -> void:
	Locale.set_language("ko", false)
	Inventory.reset()
	PlayerState.reset()
	Relationships.reset()
	Requests.reset()
	World.forced_weather = World.SUNNY
	World.weather = World.SUNNY
	World.auto_continue = true
	Platform.is_touch = true  # 마우스 위치가 대상 칸 고르기에 끼어들지 않게 한다

	_test_requests()
	_test_winter_requests()
	_test_upgrade_rules()
	_test_seasonal_dialogue()
	_test_heart_events()
	_test_late_heart_events()
	_test_third_upgrades()
	_test_bag_rules()
	_test_journal()
	_test_festivals()
	_test_year_book()
	_test_hints()

	_farm = load("res://scenes/farm.tscn").instantiate()
	add_child(_farm)
	await _frames(5)
	_player = _farm.get_node("Player")
	_grid = _farm.get_node("FarmGrid")
	await _test_upgraded_tools()
	await _test_bag_window()
	await _test_chest_and_sprinklers()
	await _test_forage()
	await _test_fishing()
	await _test_greenhouse()
	await _test_winter_days()
	await _test_journal_scroll()
	_test_music_choice()
	await _test_carry()
	await _test_guide_farm()
	await _test_event_in_town()
	await _test_guide_town()
	_finish()


func _set_date(season: int, day: int) -> void:
	GameClock.year = 2
	GameClock.season = season as GameClock.Season
	GameClock.day = day


func _test_requests() -> void:
	Requests.reset()
	_set_date(0, 1)
	GameClock.year = 1
	Requests.on_new_day()
	_expect(Requests.active.is_empty(), "첫해 봄 1일(튜토리얼)에는 부탁이 붙지 않는다")
	GameClock.year = 2
	Requests.on_new_day()
	_expect(Requests.active.size() == 1, "봄 1일에 부탁이 하나 붙는다 (%d)" % Requests.active.size())
	_set_date(0, 2)
	Requests.on_new_day()
	_expect(Requests.active.size() == 1, "붙이는 날이 아니면 더 붙지 않는다")
	_set_date(0, 8)
	Requests.on_new_day()
	_expect(Requests.active.size() == 2, "8일에 하나 더 붙는다 (%d)" % Requests.active.size())
	var npcs := {}
	for r in Requests.active:
		npcs[r["npc"]] = true
		_expect(ItemDB.item(r["item"]) != null, "부탁 물건이 있는 아이템 (%s)" % r["item"])
		_expect(int(r["count"]) >= 2 and int(r["reward"]) >= 100, "개수·보상이 알맞다 (%d개, %dG)" % [r["count"], r["reward"]])
		_expect(not Requests.line_of(r).is_empty(), "부탁 문구가 있다")
		if r["npc"] != &"bau":
			var product := ItemDB.item(r["item"])
			_expect(product.kind == ItemData.Kind.PRODUCE, "봄에는 작물이나 봄나물을 부탁한다 (%s)" % r["item"])
	_expect(npcs.size() == Requests.active.size(), "한 사람이 부탁을 둘 붙이지 않는다")

	# 같은 날짜면 같은 부탁(저장·불러오기 뒤에도 같다)
	var again := Requests.make_request(GameClock.total_days())
	var saved := Requests.to_dict()
	Requests.from_dict(saved)
	_expect(Requests.to_dict() == saved, "부탁 저장·불러오기 왕복")
	_expect(again == Requests.make_request(GameClock.total_days()), "같은 날 만든 부탁은 늘 같다")

	# 건네기: 물건이 모자라면 안 되고, 있으면 돈·호감도를 받는다
	var r0: Dictionary = Requests.active[0]
	_expect(not Requests.can_deliver(r0), "물건이 없으면 건넬 수 없다")
	Inventory.add_item(r0["item"], int(r0["count"]))
	_expect(Requests.can_deliver(r0), "물건이 있으면 건넬 수 있다")
	var money0 := PlayerState.money
	var hearts0 := Relationships.hearts_f(r0["npc"])
	_expect(Requests.deliver(0), "부탁을 들어준다")
	_expect(PlayerState.money == money0 + int(r0["reward"]), "보상 돈을 받는다 (+%d)" % (PlayerState.money - money0))
	_expect(Relationships.hearts_f(r0["npc"]) > hearts0, "부탁한 사람과 친해진다 (%.2f → %.2f)" % [hearts0, Relationships.hearts_f(r0["npc"])])
	_expect(Inventory.count_of(r0["item"]) == 0, "건넨 물건이 가방에서 빠진다")
	_expect(Requests.active.size() == 1 and Requests.done_count == 1, "들어준 부탁은 떼어진다")

	# 기한(14일)이 지나면 떼어진다. 붙이는 날(22일)이 아닌 날로 넘긴다.
	var due: int = Requests.active[0]["due"]
	_set_date(0, 8 + Requests.DAYS_TO_DO + 1)
	_expect(GameClock.total_days() > due, "기한 다음 날")
	Requests.on_new_day()
	_expect(Requests.active.is_empty(), "기한이 지난 부탁은 떼어진다 (%d)" % Requests.active.size())
	Requests.reset()


func _test_winter_requests() -> void:
	Requests.reset()
	_expect(Requests.season_products().is_empty() == false, "봄에는 부탁할 작물이 있다")
	var seen := 0
	for day in [1, 8, 15, 22]:
		_set_date(3, day)
		Requests.on_new_day()
	_expect(Requests.active.size() >= 2, "겨울에도 부탁이 붙는다 (%d)" % Requests.active.size())
	for r in Requests.active:
		if Requests.MATERIALS.has(r["item"]) or Forage.ITEMS[GameClock.Season.WINTER].has(r["item"]):
			seen += 1
	_expect(seen == Requests.active.size(), "겨울 부탁은 재료나 겨울 채집물이다 (%d/%d)" % [seen, Requests.active.size()])
	Requests.reset()
	_set_date(0, 1)


func _test_upgrade_rules() -> void:
	PlayerState.reset()
	Inventory.reset()
	_expect(PlayerState.tool_level(&"hoe") == 1 and PlayerState.reach(&"hoe") == 1, "처음 괭이는 1단계, 한 칸")
	_expect(not PlayerState.can_upgrade(&"hoe"), "돈·재료가 없으면 손볼 수 없다")
	var u: Dictionary = PlayerState.UPGRADES[&"hoe"]
	PlayerState.money = int(u["cost"]) + 50
	_expect(not PlayerState.can_upgrade(&"hoe"), "재료가 모자라면 손볼 수 없다")
	Inventory.add_item(u["mat"], int(u["count"]))
	_expect(PlayerState.can_upgrade(&"hoe"), "돈·재료가 있으면 손볼 수 있다")
	_expect(PlayerState.upgrade_tool(&"hoe"), "괭이를 손본다")
	_expect(PlayerState.money == 50, "값을 낸다 (%d)" % PlayerState.money)
	_expect(Inventory.count_of(u["mat"]) == 0, "재료를 낸다")
	_expect(PlayerState.reach(&"hoe") == 3, "손본 괭이는 세 칸")
	_expect(not PlayerState.can_upgrade(&"hoe"), "한 번 더 손보려면 다시 돈·재료가 든다")

	var w: Dictionary = PlayerState.UPGRADES[&"watering_can"]
	var cap0 := PlayerState.max_water
	PlayerState.money = int(w["cost"])
	Inventory.add_item(w["mat"], int(w["count"]))
	PlayerState.upgrade_tool(&"watering_can")
	_expect(PlayerState.max_water == cap0 * 2 and PlayerState.water == PlayerState.max_water, "손본 물뿌리개는 물을 두 배 담고 가득 찬다 (%d)" % PlayerState.max_water)

	var saved := PlayerState.to_dict()
	PlayerState.reset()
	_expect(PlayerState.tool_level(&"hoe") == 1, "새 게임이면 도구 단계가 처음으로")
	PlayerState.from_dict(JSON.parse_string(JSON.stringify(saved)))
	_expect(PlayerState.tool_level(&"hoe") == 2 and PlayerState.tool_level(&"watering_can") == 2, "도구 단계가 저장·불러오기 된다 (JSON 왕복)")
	_expect(PlayerState.half_energy(&"axe") == false, "손보지 않은 도끼는 기력 그대로")
	for id: StringName in PlayerState.UPGRADES:
		var up: Dictionary = PlayerState.UPGRADES[id]
		_expect(ItemDB.item(id) != null and ItemDB.item(up["mat"]) != null, "손보기 표의 도구·재료가 있다 (%s)" % id)


func _test_seasonal_dialogue() -> void:
	for npc: StringName in [&"mira", &"bau", &"hanul", &"sol"]:
		for s in 4:
			_expect(not Dialogue.lines(npc, "day_s%d" % s, "ko").is_empty(), "%s 계절 %d 인사가 있다" % [npc, s])
			_expect(Dialogue.lines(npc, "day_s%d" % s, "en").size() == Dialogue.lines(npc, "day_s%d" % s, "ko").size(), "%s 계절 %d 영어 인사" % [npc, s])
		for line in Dialogue.lines(npc, "day", "ko"):
			_expect(not line.contains("봄"), "계절 상관없는 인사에 '봄'이 없다: %s" % line.left(20))
	# 겨울 인사 풀에 봄 대사가 섞이지 않는다
	_set_date(3, 5)
	for day in range(1, 29):
		GameClock.day = day
		var g := Dialogue.greeting(&"mira", 0, false)
		if g.contains("봄 씨앗") or g.contains("순무"):
			_expect(false, "겨울에 봄 인사가 나온다: %s" % g)
			break
	_set_date(0, 1)


## 8·10하트 이야기와 혜택(씨앗 20%, 손보기 반값, 채집 더, 스프링클러·딸기 씨앗)
func _test_late_heart_events() -> void:
	Relationships.reset()
	PlayerState.reset()
	Inventory.reset()
	var per_heart: int = Balance.data.points_per_heart
	for npc: StringName in Relationships.EVENTS:
		for h in [8, 10]:
			_expect(Relationships.EVENTS[npc].has(h), "%s %d하트 이야기가 있다" % [npc, h])
	# 3·6을 본 뒤 8하트, 그다음 10하트 순서로 기다린다
	Relationships.add_points(&"mira", per_heart * 10)
	Relationships.finish_event(&"mira", 3)
	Relationships.finish_event(&"mira", 6)
	_expect(Relationships.pending_event(&"mira") == 8, "6하트를 보면 8하트 이야기가 기다린다")
	Relationships.finish_event(&"mira", 8)
	_expect(Inventory.count_of(&"strawberry_seeds") == 10, "미라 8하트: 딸기 씨앗 10개")
	_expect(Relationships.pending_event(&"mira") == 10, "그다음 10하트 이야기")
	var seeds := ItemDB.item(&"turnip_seeds")
	Relationships.finish_event(&"mira", 10)
	_expect(ItemDB.shop_price(seeds) == roundi(seeds.buy_price * 0.8), "미라 10하트: 씨앗 20%% 할인 (%d)" % ItemDB.shop_price(seeds))
	_expect(ItemDB.shop_price(ItemDB.item(&"wood")) == ItemDB.item(&"wood").buy_price, "할인은 씨앗에만")
	# 바우 10하트: 손보기 반값
	var full := PlayerState.upgrade_cost(&"hoe")
	Relationships.finish_event(&"bau", 10)
	_expect(PlayerState.upgrade_cost(&"hoe") == full / 2, "바우 10하트: 손보기 값 절반 (%d → %d)" % [full, PlayerState.upgrade_cost(&"hoe")])
	# 솔 8하트: 스프링클러 둘
	Relationships.finish_event(&"sol", 8)
	_expect(Inventory.count_of(&"sprinkler") == 2, "솔 8하트: 스프링클러 2개")
	# 하늘 10하트: 채집물이 장소마다 둘 더
	Forage.on_new_day()
	var before := Forage.items_at(&"farm").size()
	Relationships.finish_event(&"hanul", 10)
	Forage.on_new_day()
	_expect(Forage.items_at(&"farm").size() == mini(before + 2, Forage.SPOTS[&"farm"].size()), "하늘 10하트: 채집물이 더 놓인다 (%d → %d)" % [before, Forage.items_at(&"farm").size()])
	Relationships.reset()
	Forage.on_new_day()
	Inventory.reset()
	PlayerState.reset()


## 도구 한 번 더 손보기(3단계)
func _test_third_upgrades() -> void:
	PlayerState.reset()
	Inventory.reset()
	_expect(PlayerState.next_upgrade(&"hoe") == PlayerState.UPGRADES[&"hoe"], "처음 손보기는 2단계")
	PlayerState.tool_levels[&"hoe"] = 2
	var u: Dictionary = PlayerState.next_upgrade(&"hoe")
	_expect(u == PlayerState.UPGRADES_3[&"hoe"], "2단계 다음은 3단계")
	PlayerState.money = int(u["cost"])
	Inventory.add_item(u["mat"], int(u["count"]))
	_expect(PlayerState.upgrade_tool(&"hoe") and PlayerState.tool_level(&"hoe") == 3, "괭이를 한 번 더 손본다")
	_expect(PlayerState.reach(&"hoe") == 5 and PlayerState.money == 0, "3단계 괭이는 다섯 칸")
	_expect(PlayerState.next_upgrade(&"hoe").is_empty() and not PlayerState.can_upgrade(&"hoe"), "3단계가 끝")
	PlayerState.tool_levels[&"watering_can"] = 3
	_expect(PlayerState.max_water == Balance.data.water_capacity * 3, "3단계 물뿌리개는 세 배 (%d)" % PlayerState.max_water)
	PlayerState.tool_levels[&"axe"] = 3
	_expect(PlayerState.no_energy(&"axe") and not PlayerState.no_energy(&"pickaxe"), "3단계 도끼는 기력이 안 든다")
	var saved := PlayerState.to_dict()
	PlayerState.reset()
	PlayerState.from_dict(JSON.parse_string(JSON.stringify(saved)))
	_expect(PlayerState.tool_level(&"hoe") == 3, "3단계도 저장된다")
	PlayerState.reset()
	Inventory.reset()


## 온실: 낡은 터 → 바우에게 맡김(돈·재료) → 두 밤 뒤 완성. 안에서는 계절 상관없이 심고, 시들지 않고, 비를 맞지 않는다.
## 겨울 잡화점은 온실이 있을 때만 씨앗을 판다.
func _test_greenhouse() -> void:
	Buildings.reset()
	await _frames(2)
	var grid := _grid as FarmGrid
	var gh := _farm.get_node("Greenhouse") as Greenhouse
	var inside := Vector2i(8, -8)
	_expect(gh != null and not grid.in_area(inside), "처음엔 낡은 터라 온실 안을 갈 수 없다")
	_expect(grid.tool_action(ItemData.Tool.HOE, inside) == &"", "낡은 터에는 괭이질이 안 된다")
	_expect(ItemDB.shop_stock(GameClock.Season.WINTER, 5).filter(func(it: ItemData) -> bool: return it.kind == ItemData.Kind.SEED).is_empty(), "온실이 없으면 겨울 가게에 씨앗이 없다")
	var b: Dictionary = Buildings.LIST[Buildings.GREENHOUSE]
	PlayerState.money = int(b["cost"]) - 1
	for mat: StringName in b["items"]:
		Inventory.add_item(mat, int(b["items"][mat]))
	_expect(not Buildings.can_order(Buildings.GREENHOUSE), "돈이 모자라면 맡길 수 없다")
	PlayerState.money = int(b["cost"])
	_expect(Buildings.order(Buildings.GREENHOUSE) and PlayerState.money == 0, "돈·재료를 내고 맡긴다")
	_expect(Inventory.count_of(&"wood") == 0 and Buildings.days_left(Buildings.GREENHOUSE) == 2, "재료를 내고, 두 밤이 걸린다")
	_expect(not Buildings.can_order(Buildings.GREENHOUSE), "짓는 중에는 또 맡길 수 없다")
	EventBus.day_started.emit(GameClock.total_days())
	_expect(Buildings.is_pending(Buildings.GREENHOUSE) and not gh.is_built(), "한 밤 뒤에는 아직 짓는 중")
	var saved := Buildings.to_dict()
	Buildings.reset()
	Buildings.from_dict(JSON.parse_string(JSON.stringify(saved)))
	_expect(Buildings.days_left(Buildings.GREENHOUSE) == 1, "짓는 중인 것도 저장된다")
	EventBus.day_started.emit(GameClock.total_days())
	await _frames(2)
	_expect(gh.is_built() and grid.greenhouse == Greenhouse.CELLS, "두 밤 뒤 온실이 서고 안이 밭이 된다")
	_expect(Journal.progress(&"greenhouse") == 1, "일지: 온실 다시 세우기")
	_expect(grid.tool_action(ItemData.Tool.HOE, inside) == &"till", "온실 안을 갈 수 있다")
	_expect(ItemDB.shop_stock(GameClock.Season.WINTER, 5).filter(func(it: ItemData) -> bool: return it.kind == ItemData.Kind.SEED).size() >= 10, "온실이 있으면 겨울 가게가 온실 씨앗을 판다")
	# 겨울: 온실 안에는 아무 씨앗이나 심고, 밤이 지나도 시들지 않고 자란다. 바깥 밭은 안 된다.
	var season0 := GameClock.season
	GameClock.season = GameClock.Season.WINTER
	grid.do_tool_action(&"till", inside)
	var outside := Vector2i(1, 1)
	grid.do_tool_action(&"till", outside)
	_expect(grid.can_plant(inside, &"tomato") and not grid.can_plant(outside, &"tomato"), "겨울에 온실 안에만 심을 수 있다")
	grid.plant(inside, &"tomato")
	grid.water(inside)
	grid.advance_day()
	_expect(grid.has_crop(inside) and not grid.is_dead(inside) and int(grid.state(inside)["age"]) == 1, "온실 작물은 겨울에도 자란다")
	grid.water_all()
	_expect(not grid.state(inside)["watered"] and grid.state(outside)["watered"], "비가 와도 온실 안은 젖지 않는다")
	# 온실 벽은 막히고 문으로는 드나든다(길 안내 칸)
	# 충돌 모양을 켠 것이 물리 세계에 들어가려면 물리 프레임이 지나야 한다(헤드리스에선 그리기 프레임이 훨씬 빠름).
	for i in 3:
		await get_tree().physics_frame
	var space := _farm.get_world_3d().direct_space_state
	var q := PhysicsPointQueryParameters3D.new()
	var o := Greenhouse.outline()
	q.position = Vector3(o.position.x + 1.0, 1.0, o.position.y)
	_expect(not space.intersect_point(q).is_empty(), "온실 벽에 막힌다")
	q.position = Greenhouse.door_position() + Vector3(0.0, 1.0, -0.8)
	_expect(space.intersect_point(q).is_empty(), "문 자리는 열려 있다")
	GameClock.season = season0
	grid.do_tool_action(&"untill", inside)
	grid.cells.erase(inside)
	grid.cells.erase(outside)
	Buildings.reset()
	await _frames(2)
	_expect(grid.greenhouse == Rect2i() and not gh.is_built(), "새 게임이면 다시 낡은 터")
	Inventory.reset()
	PlayerState.reset()


## 배경음: 농장 낮은 계절 곡, 저녁·밤은 어디서나 저녁·밤 곡, 마을 낮은 마을 곡.
func _test_music_choice() -> void:
	var s0 := GameClock.season
	GameClock.season = GameClock.Season.SPRING
	_expect(_farm.music_at(10 * 60) == "mus_spring", "봄 농장 낮은 봄 곡")
	GameClock.season = GameClock.Season.WINTER
	_expect(_farm.music_at(10 * 60) == "mus_winter", "겨울 농장 낮은 겨울 곡")
	_expect(_farm.music_at(18 * 60) == "mus_evening" and _farm.music_at(22 * 60) == "mus_night" and _farm.music_at(25 * 60) == "mus_night", "저녁·밤 곡")
	var town: Location = (load("res://scenes/town.tscn") as PackedScene).instantiate()
	_expect(town.music_at(10 * 60) == "mus_town" and town.music_at(18 * 60) == "mus_evening", "마을 낮은 마을 곡")
	town.free()
	GameClock.season = s0
	var ids := {}
	var f := FileAccess.open("res://data/audio_manifest.csv", FileAccess.READ)
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() > 0:
			ids[row[0]] = true
	for id in ["mus_title", "mus_town", "mus_evening", "mus_night"] + Array(Location.SEASON_MUSIC):
		_expect(ids.has(id), "소리 목록에 %s" % id)
		var st := load("res://assets/audio/music/%s.mp3" % id) as AudioStreamMP3
		_expect(st != null and st.loop and st.get_length() > 120.0, "%s 파일이 있고 반복한다 (%.0f초)" % [id, st.get_length() if st else 0.0])
	# 실제로 틀린다
	var was := AudioDirector.unlocked
	AudioDirector.unlock()
	AudioDirector.play_music(_farm.music_at(GameClock.minutes), 0.01)
	var p: AudioStreamPlayer = AudioDirector._music[AudioDirector._music_idx]
	_expect(p.playing and p.stream != null and p.bus == &"Music", "농장에서 배경음이 나온다")
	AudioDirector.unlocked = was


## 일지 목표가 화면을 넘으면 목록만 굴리고, 패드 아래(ui_down)로도 굴린다.
func _test_journal_scroll() -> void:
	var dialogs: Node = get_tree().get_first_node_in_group(&"dialogs")
	dialogs.call("open_journal")
	await _frames(3)
	var sc: ScrollContainer = dialogs.get("_journal_scroll")
	_expect(sc != null and sc.get_v_scroll_bar().max_value > sc.size.y, "일지 목표 목록이 굴러간다")
	var ev := InputEventAction.new()
	ev.action = &"ui_down"
	ev.pressed = true
	Input.parse_input_event(ev)
	await _frames(2)
	_expect(sc.scroll_vertical > 0, "패드 아래로 목표 목록을 굴린다")
	var up := ev.duplicate() as InputEventAction
	up.pressed = false
	Input.parse_input_event(up)
	dialogs.call("_unhandled_input", _cancel_event())
	await _frames(3)
	_expect(not dialogs.is_open(), "일지를 닫는다")


## 겨울 초입 즐길 거리: 눈사람(2일~), 김장 날(9일), 동지 팥죽(18일)
func _test_winter_days() -> void:
	WinterDays.reset()
	Journal.reset()
	Relationships.reset()
	Inventory.reset()
	PlayerState.reset()
	var s0 := GameClock.season
	var d0 := GameClock.day
	var y0 := GameClock.year
	var snow := _farm.get_node("Props/Snowman")
	_set_date(GameClock.Season.FALL, 20)
	EventBus.day_started.emit(GameClock.total_days())
	await _frames(1)
	_expect(snow != null and not snow.visible, "가을에는 집 앞 눈더미가 없다")
	_set_date(GameClock.Season.WINTER, 1)
	EventBus.day_started.emit(GameClock.total_days())
	await _frames(1)
	_expect(not snow.visible, "겨울 1일에는 아직 눈더미가 없다")
	_set_date(GameClock.Season.WINTER, WinterDays.SNOW_FROM_DAY)
	EventBus.day_started.emit(GameClock.total_days())
	await _frames(1)
	_expect(snow.visible and snow.can_interact(_player), "겨울 %d일 아침 집 앞에 눈더미가 쌓인다" % WinterDays.SNOW_FROM_DAY)
	_expect(snow.get_prompt(_player) == "눈 굴리기", "처음엔 눈 굴리기")
	var e0 := PlayerState.energy
	snow.interact(_player)
	snow.interact(_player)
	_expect(WinterDays.snowman == 2 and PlayerState.energy == e0 - WinterDays.SNOWMAN_ENERGY * 2, "몸통·머리를 얹을 때마다 기력이 든다")
	snow.interact(_player)
	_expect(WinterDays.snowman == 2, "나무가 없으면 팔을 못 단다")
	Inventory.add_item(&"wood", WinterDays.ARM_WOOD)
	snow.interact(_player)
	await _frames(1)
	_expect(WinterDays.snowman == WinterDays.SNOWMAN_DONE and Inventory.count_of(&"wood") == 0, "나무 %d개로 팔을 달아 다 만든다" % WinterDays.ARM_WOOD)
	_expect(Journal.progress(&"snowman") == 1, "일지: 눈사람 만들기")
	# 막 켠 충돌체는 물리 프레임이 지나야 조회에 잡힌다(그리기 프레임만 기다리면 가끔 놓친다).
	for i in 3:
		await get_tree().physics_frame
	var space := _farm.get_world_3d().direct_space_state
	var q := PhysicsPointQueryParameters3D.new()
	q.position = snow.global_position + Vector3(0, 0.6, 0)
	_expect(not space.intersect_point(q).is_empty(), "눈사람에 부딪힌다")
	var saved := WinterDays.to_dict()
	WinterDays.reset()
	WinterDays.from_dict(JSON.parse_string(JSON.stringify(saved)))
	_expect(WinterDays.snowman == WinterDays.SNOWMAN_DONE, "눈사람이 저장된다")
	# 김장 날: 채소 셋을 보태면 값과 호감도, 기력 가득. 한 해 한 번.
	_set_date(GameClock.Season.WINTER, WinterDays.KIMJANG_DAY - 1)
	_expect(not WinterDays.can_join_kimjang(), "김장은 9일에만")
	_set_date(GameClock.Season.WINTER, WinterDays.KIMJANG_DAY)
	_expect(WinterDays.can_join_kimjang(), "김장 날에는 솔을 거들 수 있다")
	_expect(Journal.upcoming(9).any(func(r: Array) -> bool: return int(r[0]) == WinterDays.DONGJI_DAY), "일정에 동지가 보인다")
	Inventory.add_item(&"tomato", 2)
	Inventory.add_item(&"carrot", 5)
	PlayerState.energy = 10
	var m0 := PlayerState.money
	var p0 := Relationships.points.get(&"hanul", 0) as int
	var res := WinterDays.join_kimjang()
	var expect_pay := roundi(ItemDB.item(&"carrot").sell_price * 3 * WinterDays.KIMJANG_PAY / 10.0) * 10
	_expect(int(res["veg"]) == 3 and Inventory.count_of(&"carrot") == 2 and Inventory.count_of(&"tomato") == 2, "많이 든 채소부터 3개를 보탠다")
	var goal_reward := int(Journal.GOALS[&"kimjang"][2])
	_expect(int(res["pay"]) == expect_pay and PlayerState.money - m0 == expect_pay + goal_reward, "채소 값의 1.5배를 받는다 (%dG, 일지 보상 %dG 따로)" % [expect_pay, goal_reward])
	_expect(int(Relationships.points.get(&"hanul", 0)) - p0 == WinterDays.KIMJANG_POINTS, "주민 모두와 가까워진다")
	_expect(PlayerState.energy == PlayerState.max_energy, "김치전을 먹어 기력이 가득")
	_expect(not WinterDays.can_join_kimjang() and Journal.progress(&"kimjang") == 1, "그해 한 번, 일지 목표")
	# 동지: 팥죽을 얻어먹고 다섯 이웃에게 나른다. 그날 못 나르면 다음 날 사라진다.
	_set_date(GameClock.Season.WINTER, WinterDays.DONGJI_DAY)
	_expect(not WinterDays.porridge_for(&"mira"), "솔에게 받기 전엔 나를 팥죽이 없다")
	PlayerState.energy = 5
	var r2 := WinterDays.start_dongji()
	_expect(PlayerState.energy == PlayerState.max_energy and (r2["lines"] as Array).size() == 2, "팥죽을 먹어 기력 가득")
	_expect(WinterDays.porridge_for(&"mira") and WinterDays.porridge_for(&"dodam") and not WinterDays.porridge_for(&"sol"), "미라·바우·하늘·윤슬·도담에게 나른다")
	for who: StringName in [&"mira", &"bau", &"hanul", &"yunseul"]:
		WinterDays.give_porridge(who)
	_expect(WinterDays.porridge_left == [&"dodam"] and Journal.progress(&"dongji") == 0, "넷 날랐다")
	var note := WinterDays.give_porridge(&"dodam")
	_expect(note.contains("모두") and Journal.progress(&"dongji") == 1, "다 나르면 일지 목표")
	WinterDays.start_dongji()
	_expect(WinterDays.porridge_left.is_empty(), "팥죽 심부름도 한 해 한 번")
	# 봄이 오면 눈사람이 녹는다
	_set_date(GameClock.Season.SPRING, 1)
	EventBus.day_started.emit(GameClock.total_days())
	await _frames(1)
	_expect(WinterDays.snowman == 0 and not snow.visible, "봄이 오면 눈사람이 녹는다")
	GameClock.season = s0
	GameClock.day = d0
	GameClock.year = y0
	EventBus.day_started.emit(GameClock.total_days())
	WinterDays.reset()
	Journal.reset()
	Relationships.reset()
	Inventory.reset()
	PlayerState.reset()
	await _frames(1)


func _test_heart_events() -> void:
	Relationships.reset()
	PlayerState.reset()
	Inventory.reset()
	var per_heart: int = Balance.data.points_per_heart
	for npc: StringName in Relationships.EVENTS:
		for h: int in Relationships.EVENTS[npc]:
			var n := Dialogue.lines(npc, "ev_h%d" % h, "ko").size()
			_expect(n >= 2 and Dialogue.lines(npc, "ev_h%d" % h, "en").size() == n, "%s %d하트 이야기 대사 (%d줄)" % [npc, h, n])
	_expect(Relationships.pending_event(&"mira") == 0, "처음엔 하트 이벤트가 없다")
	# 미라 3하트: 단골 할인
	Relationships.add_points(&"mira", per_heart * 3)
	_expect(Relationships.pending_event(&"mira") == 3, "3하트가 되면 이벤트가 기다린다")
	var seeds := ItemDB.item(&"turnip_seeds")
	var full := ItemDB.shop_price(seeds)
	Relationships.finish_event(&"mira", 3)
	_expect(Relationships.has_perk(&"shop_discount") and ItemDB.shop_price(seeds) < full, "미라 3하트: 씨앗이 싸진다 (%d → %d)" % [full, ItemDB.shop_price(seeds)])
	_expect(Relationships.pending_event(&"mira") == 0, "본 이벤트는 다시 나오지 않는다")
	# 미라 6하트: 돈
	Relationships.add_points(&"mira", per_heart * 3)
	var money0 := PlayerState.money
	var text := Relationships.finish_event(&"mira", 6)
	_expect(PlayerState.money == money0 + 500 and text.contains("500"), "미라 6하트: 500G (%s)" % text)
	# 바우 3하트: 재료, 6하트: 손보기 재료를 바우가 댄다
	Relationships.finish_event(&"bau", 3)
	_expect(Inventory.count_of(&"wood") == 15 and Inventory.count_of(&"stone") == 15, "바우 3하트: 나무·돌 15개씩")
	_expect(PlayerState.materials_needed(&"hoe") == 10, "손보기 재료가 필요하다")
	Relationships.finish_event(&"bau", 6)
	_expect(PlayerState.materials_needed(&"hoe") == 0, "바우 6하트: 손보기 재료가 필요 없다")
	PlayerState.money = 600
	var wood := Inventory.count_of(&"wood")
	_expect(PlayerState.upgrade_tool(&"hoe") and Inventory.count_of(&"wood") == wood, "돈만 내고 괭이를 손본다")
	# 솔 6하트: 게시판 보상 25%
	var r := {"npc": &"mira", "item": &"turnip", "count": 3, "reward": 200, "points": 150, "due": 99, "line": 0}
	_expect(Requests.reward_of(r) == 200, "보상 그대로")
	Relationships.finish_event(&"sol", 6)
	_expect(Requests.reward_of(r) == 250, "솔 6하트: 게시판 보상 25%% 더 (%d)" % Requests.reward_of(r))
	# 저장·불러오기
	var saved := Relationships.to_dict()
	Relationships.reset()
	_expect(not Relationships.has_perk(&"board_bonus"), "새 게임이면 혜택이 없다")
	Relationships.from_dict(JSON.parse_string(JSON.stringify(saved)))
	_expect(Relationships.has_perk(&"board_bonus") and Relationships.has_perk(&"shop_discount") and Relationships.events_seen.has("mira:6"), "본 이벤트·혜택이 저장된다")
	Relationships.reset()
	PlayerState.reset()
	Inventory.reset()


## 마을에서 3하트가 된 솔에게 말을 걸면 평소 인사 대신 이야기가 나오고 선물을 받는다.
func _test_event_in_town() -> void:
	GameClock.minutes = 10 * 60
	await World.travel(&"town", &"from_farm")
	await _frames(3)
	var town := World.current_scene()
	_player = town.get_node("Player")
	var sol: Npc = town.get_node("Npcs/sol")
	Forage.on_new_day()
	await _frames(2)
	_expect(town.get_node("Forage").get_child_count() == Forage.PER_DAY[&"town"], "마을에도 채집물이 놓인다")
	var bau: Npc = town.get_node("Npcs/bau")
	var dialogs: Node = get_tree().get_first_node_in_group(&"dialogs")
	Relationships.met[&"sol"] = true
	Relationships.add_points(&"sol", Balance.data.points_per_heart * 3)
	Relationships.talked_today.clear()
	var money0 := PlayerState.money
	Inventory.select(0)  # 괭이: 선물할 수 없는 물건
	sol.interact(_player)
	var lines := 0
	for i in 200:
		await _frames(1)
		if dialogs.is_open() and dialogs.get("_talk_label") != null:
			dialogs.call("_advance")
			lines += 1
		elif not dialogs.is_open() and Relationships.events_seen.has("sol:3"):
			break
	_expect(Relationships.events_seen.has("sol:3"), "솔 3하트 이야기를 봤다")
	_expect(PlayerState.money == money0 + 300, "솔에게 지원금 300G (%d)" % (PlayerState.money - money0))
	_expect(not dialogs.is_open() and not get_tree().paused, "이야기가 끝나면 창이 닫힌다")
	# 바우: 이야기가 기다리면 고르기 창 없이 바로 이야기
	Relationships.met[&"bau"] = true
	Relationships.add_points(&"bau", Balance.data.points_per_heart * 3)
	bau.interact(_player)
	await _frames(3)
	_expect(dialogs.is_open() and dialogs.get("_talk_label") != null, "바우 이야기가 고르기 창 없이 바로 나온다")
	for i in 200:
		await _frames(1)
		if dialogs.is_open() and dialogs.get("_talk_label") != null:
			dialogs.call("_advance")
		elif not dialogs.is_open() and Relationships.events_seen.has("bau:3"):
			break
	_expect(Inventory.count_of(&"wood") >= 15, "바우에게 나무를 받았다")
	# 다음 말 걸기는 도구 손보기 고르기 창
	Relationships.talked_today.clear()
	bau.interact(_player)
	await _frames(3)
	_expect(dialogs.is_open() and dialogs.get("_talk_label") == null, "이야기 뒤로는 바우에게 고르기 창이 뜬다")
	dialogs.call("_unhandled_input", _cancel_event())
	await _frames(3)
	_expect(not dialogs.is_open(), "고르기 창을 닫는다")
	await _test_dongji_in_town(sol, bau, dialogs)


## 동지 날 솔 → 팥죽 얻어먹기(고르기 창) → 바우에게 팥죽 건네기(말 걸면 바로)
func _test_dongji_in_town(sol: Npc, bau: Npc, dialogs: Node) -> void:
	var s0 := GameClock.season
	var d0 := GameClock.day
	var y0 := GameClock.year
	WinterDays.reset()
	_set_date(GameClock.Season.WINTER, WinterDays.DONGJI_DAY)
	Relationships.talked_today.clear()
	Inventory.select(0)
	sol.interact(_player)
	await _frames(3)
	var b := _find_button(dialogs, "팥죽 얻어먹기")
	_expect(b != null, "동지 날 솔에게 '팥죽 얻어먹기'가 있다")
	if b:
		b.pressed.emit()
	for i in 100:
		await _frames(1)
		if dialogs.is_open() and dialogs.get("_talk_label") != null:
			dialogs.call("_advance")
		elif not dialogs.is_open() and WinterDays.dongji_year == GameClock.year:
			break
	_expect(WinterDays.porridge_for(&"bau") and not dialogs.is_open(), "팥죽 심부름을 받았다")
	var p0 := Relationships.points_of(&"bau")
	bau.interact(_player)
	await _frames(3)
	_expect(dialogs.is_open() and dialogs.get("_talk_label") != null, "바우에게 말을 걸면 바로 팥죽을 건넨다")
	for i in 100:
		await _frames(1)
		if dialogs.is_open() and dialogs.get("_talk_label") != null:
			dialogs.call("_advance")
		elif not dialogs.is_open():
			break
	_expect(not WinterDays.porridge_for(&"bau") and Relationships.points_of(&"bau") - p0 == WinterDays.PORRIDGE_POINTS, "바우가 팥죽을 받았다")
	GameClock.season = s0
	GameClock.day = d0
	GameClock.year = y0
	WinterDays.reset()


## 핫바에서 고른 도구를 손에 들고 다닌다.
func _test_carry() -> void:
	var rig: ToolRig = _player.get_node("Visual/ToolRig")
	var slot := func(id: StringName) -> int:
		for i in Inventory.HOTBAR_SIZE:
			var it := Inventory.item_at(i)
			if it and it.id == id:
				return i
		return -1
	Inventory.select(slot.call(&"hoe"))
	await _seconds(0.7)
	_expect(rig.carried_tool() == ItemData.Tool.HOE and rig.is_shown(ItemData.Tool.HOE), "괭이를 고르면 손에 들고 다닌다")
	Inventory.select(slot.call(&"watering_can"))
	await _seconds(0.8)
	_expect(rig.carried_tool() == ItemData.Tool.WATERING_CAN and rig.is_shown(ItemData.Tool.WATERING_CAN) and not rig.is_shown(ItemData.Tool.HOE), "물뿌리개로 바꾸면 괭이는 사라지고 물뿌리개를 든다")
	var seeds := -1
	for i in Inventory.HOTBAR_SIZE:
		var it := Inventory.item_at(i)
		if it == null or it.kind != ItemData.Kind.TOOL:
			seeds = i
			break
	Inventory.select(seeds)
	await _seconds(0.8)
	_expect(rig.carried_tool() == -1 and not rig.is_shown(ItemData.Tool.WATERING_CAN), "도구가 아닌 칸을 고르면 빈손이다")
	# 괭이를 들고 휘두른 뒤에도 그대로 들고 있다
	Inventory.select(slot.call(&"hoe"))
	await _seconds(0.7)
	_teleport(Vector2i(1, 9), Vector3.BACK)
	await _use()
	await _seconds(0.2)
	_expect(rig.carried_tool() == ItemData.Tool.HOE and rig.is_shown(ItemData.Tool.HOE) and not rig.is_playing(), "휘두르고 나서도 괭이를 들고 있다")


func _step_index(id: StringName) -> int:
	for i in Tutorial.STEPS.size():
		if Tutorial.STEPS[i]["id"] == id:
			return i
	return 0


func _set_step(id: StringName) -> void:
	var tut := get_tree().get_first_node_in_group(&"tutorial")
	tut.set("enabled", true)
	tut.set("finished", false)
	tut.set("step", _step_index(id))
	tut.call("_refresh")


## 바닥 길 안내: 튜토리얼 단계에 맞는 곳, 다른 장소면 출입구, 도착하면 사라짐, 끌 수 있음.
func _test_guide_farm() -> void:
	PathGuide._enabled_loaded = true
	PathGuide._enabled = true
	var guide: PathGuide = _farm.get_node("PathGuide")
	_set_step(&"till")
	_teleport(Vector2i(-7, -3), Vector3.BACK)
	await _seconds(0.9)
	var st := guide.debug_state()
	_expect(st["ready"], "농장 길 찾기 칸을 다 찍었다")
	_expect(st["goal"].get("why") == &"till", "튜토리얼 '밭 갈기'면 밭으로 안내한다 (%s)" % st["goal"].get("why"))
	var target: Vector3 = st["target"]
	_expect(_grid.in_area(Vector2i(floori(target.x), floori(target.z))), "안내 끝이 밭 안 칸이다 (%s)" % target)
	_expect(st["chevrons"] > 0 and st["length"] > 2.0, "땅 위에 화살표가 보인다 (%d개, 길 %.1fm)" % [st["chevrons"], st["length"]])
	var blocked := 0
	for i in range(1, guide._path.size() - 1):
		if not guide._walkable(guide._id_of(guide._path[i])):
			blocked += 1
	_expect(blocked == 0, "안내 길이 막힌 칸을 지나지 않는다 (%d)" % blocked)
	# 도착하면 사라진다
	_player.global_position = target + Vector3(0.5, 0, 0)
	await _seconds(0.9)
	_expect(guide.debug_state()["chevrons"] == 0, "목적지에 닿으면 화살표가 사라진다")
	# 다른 장소가 목적지면 출입구까지
	_set_step(&"go_town")
	_teleport(Vector2i(-7, -3), Vector3.BACK)
	await _seconds(0.9)
	st = guide.debug_state()
	var exit: Node3D = _farm.get_node("ToTown")
	_expect((st["target"] as Vector3).distance_to(exit.global_position) < 0.1, "마을 가기 단계면 마을로 나가는 길목까지 안내한다")
	_expect(st["chevrons"] > 0 and st["length"] > 20.0, "길목까지 길이 이어진다 (%.1fm)" % st["length"])
	await _test_refill_farm(guide)
	# 끄기
	PathGuide._enabled = false
	await _seconds(0.6)
	_expect(guide.debug_state()["chevrons"] == 0, "메뉴에서 끄면 화살표가 보이지 않는다")
	PathGuide._enabled = true
	# 튜토리얼이 끝났고 건넬 부탁도 없으면 안내하지 않는다
	var tut := get_tree().get_first_node_in_group(&"tutorial")
	tut.set("finished", true)
	# 새 소식: 요리법이 있으면 가마솥으로 안내한다
	var all_news := {}
	for n: Dictionary in Tutorial.NEWS:
		if n["id"] != &"n_cook":
			all_news[n["id"]] = true
	tut.set("news_done", all_news)
	tut.set("news_now", &"")
	Cooking.learn(&"potato_pancake")
	tut.call("_check_now")
	await _seconds(0.6)
	var cook_goal := guide.current_goal()
	var pot := World.current_scene().get_node("Props/Cauldron") as Node3D
	_expect(cook_goal.get("why") == &"n_cook" and (cook_goal.get("pos", Vector3.INF) as Vector3).distance_to(pot.global_position) < 0.1, "새 소식(요리)은 가마솥으로 안내한다 (%s)" % cook_goal.get("why"))
	Cooking.reset()
	all_news[&"n_cook"] = true
	tut.set("news_now", &"")
	tut.call("_refresh")
	Requests.reset()
	await _seconds(0.6)
	_expect(guide.current_goal().is_empty() or guide.current_goal().get("why") == &"festival", "할 일이 없으면 안내하지 않는다")


func _slot_of(id: StringName) -> int:
	for i in Inventory.HOTBAR_SIZE:
		var it := Inventory.item_at(i)
		if it and it.id == id:
			return i
	return -1


func _empty_can() -> void:
	PlayerState.water = 0
	PlayerState.water_changed.emit(0, PlayerState.max_water)


## 물 채우기: 빈 물뿌리개를 들면 연못으로 안내하고, 연못 가에서는 '물 채우기' 안내와 함께 행동·도구 어느 쪽으로도 가득 찬다.
func _test_refill_farm(guide: PathGuide) -> void:
	var pond := FarmPond.CENTER
	Inventory.select(_slot_of(&"watering_can"))
	_empty_can()
	_teleport(Vector2i(2, -3), Vector3.BACK)
	await _seconds(0.9)
	var st := guide.debug_state()
	_expect(st["goal"].get("why") == &"refill", "빈 물뿌리개를 들면 무엇보다 먼저 연못으로 안내한다 (%s)" % st["goal"].get("why"))
	_expect(st["chevrons"] > 0 and FarmPond.contains(st["target"] as Vector3, 1.0), "화살표가 연못까지 이어진다")
	# 다른 것을 들면 연못 안내는 사라진다
	Inventory.select(_slot_of(&"hoe"))
	await _seconds(0.6)
	_expect(guide.debug_state()["goal"].get("why") != &"refill", "물뿌리개를 내려놓으면 연못 안내를 하지 않는다")
	Inventory.select(_slot_of(&"watering_can"))
	# 연못 가: 안내 글 + 행동 버튼으로 채우기
	_player.global_position = FarmPond.edge_point(0.0, 0.5)
	_player.velocity = Vector3.ZERO
	_player.facing = Vector3.LEFT
	await _seconds(0.5)
	_expect(_player.refill_spot() != null, "연못 가에서는 물을 뜰 수 있다")
	_expect(_player._prompt == "물 채우기", "연못 가에서 '물 채우기' 안내가 뜬다 (%s)" % _player._prompt)
	_expect(guide.debug_state()["chevrons"] == 0, "연못 가에 닿으면 화살표가 사라진다")
	_player.interact()
	await _frames(2)
	while _player.is_busy():
		await get_tree().process_frame
	_expect(PlayerState.water == PlayerState.max_water, "행동 버튼으로 물뿌리개가 가득 찬다 (%d)" % PlayerState.water)
	# 연못을 등지고(물 줄 칸이 아닌 곳을 겨눠도) 비었으면 도구 쓰기로도 채워진다
	_empty_can()
	_player.facing = Vector3.RIGHT
	_player._update_facing_cell(true)
	_player._update_target()
	await _use()
	_expect(PlayerState.water == PlayerState.max_water, "연못 바로 곁이면 칸을 정확히 겨누지 않아도 채워진다 (%d)" % PlayerState.water)
	_expect(_player.refill_spot() == null, "가득 차면 '물 채우기' 안내가 없다")


func _test_guide_town() -> void:
	var town := World.current_scene()
	var fountain := town.find_child("FountainWater", true, false) as FountainWater
	_expect(fountain != null and fountain.is_flowing() == (GameClock.season != GameClock.Season.WINTER), "광장 분수에 물이 흐른다(겨울에는 언다)")
	var guide: PathGuide = town.get_node("PathGuide")
	Requests.active.append({"npc": &"mira", "item": &"turnip", "count": 1, "reward": 100, "points": 150, "due": GameClock.total_days() + 5, "line": 0})
	Inventory.add_item(&"turnip", 1)
	_player.global_position = Vector3(0, 0, -18)
	await _seconds(1.2)
	var st := guide.debug_state()
	var board: Node3D = town.get_node("Props/NoticeBoard")
	_expect(st["goal"].get("why") == &"request", "건넬 물건이 있으면 게시판으로 안내한다 (%s)" % st["goal"].get("why"))
	_expect((st["target"] as Vector3).distance_to(board.global_position) < 0.1 and st["chevrons"] > 0, "게시판까지 화살표가 이어진다")
	Requests.reset()
	# 마을에서 물뿌리개가 비면 광장 분수로 안내하고, 분수 곁에서 쓰면 가득 찬다
	if fountain and fountain.is_flowing():
		Inventory.select(_slot_of(&"watering_can"))
		_empty_can()
		_player.global_position = Vector3(0, 0, -18)
		await _seconds(1.2)
		st = guide.debug_state()
		_expect(st["goal"].get("why") == &"refill" and (st["target"] as Vector3).distance_to(fountain.global_position) < 0.1 and st["chevrons"] > 0, "마을에서 빈 물뿌리개를 들면 분수로 안내한다 (%s)" % st["goal"].get("why"))
		_player.global_position = fountain.global_position + Vector3(0, 0, 2.3)
		_player.velocity = Vector3.ZERO
		_player.facing = Vector3.FORWARD
		await _seconds(0.5)
		_expect(_player._prompt == "물 채우기", "분수 곁에서 '물 채우기' 안내가 뜬다 (%s)" % _player._prompt)
		await _use()
		_expect(PlayerState.water == PlayerState.max_water, "분수 곁에서 물뿌리개를 쓰면 가득 찬다 (%d)" % PlayerState.water)


func _seconds(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _cancel_event() -> InputEvent:
	var e := InputEventAction.new()
	e.action = &"ui_cancel"
	e.pressed = true
	return e


func _test_hints() -> void:
	Hints.reset()
	var was := GameClock.running
	GameClock.running = true
	_expect(Hints.show(&"chest") and not Hints.show(&"chest"), "도움말은 한 번만 뜬다")
	EventBus.season_changed.emit(GameClock.Season.SUMMER)
	_expect(Hints.shown.has(&"summer"), "여름이 오면 여름 도움말")
	Inventory.reset()
	for id in [&"turnip", &"carrot", &"potato", &"wood"]:
		Inventory.add_item(id, 1)
	_expect(not Hints.shown.has(&"bag_overflow"), "재료만 가방에 들어가면 가방 도움말을 띄우지 않는다")
	Inventory.add_item(&"garlic", 1)
	_expect(Hints.shown.has(&"bag_overflow"), "핫바가 넘치면 가방 도움말")
	var saved := Hints.to_dict()
	Hints.reset()
	Hints.from_dict(JSON.parse_string(JSON.stringify(saved)))
	_expect(Hints.shown.has(&"summer") and Hints.shown.has(&"chest"), "본 도움말 저장")
	Hints.reset()
	Inventory.reset()
	GameClock.running = was


## 한 해 돌아보기: 해마다의 몫만 세고, 저장·불러오기를 해도 이어진다.
func _test_year_book() -> void:
	for a: Node in [PlayerState, Inventory, Relationships, Festivals, Journal, Fishing, Cooking, Forage, Requests, YearBook]:
		a.call("reset")
	GameClock.year = 1
	_set_date(3, 28)
	_expect(not YearBook.is_new_year(), "겨울 끝 날은 아직 새해가 아니다")
	EventBus.item_shipped.emit(&"turnip", 30)
	EventBus.item_shipped.emit(&"tomato", 50)
	Journal.add_sales(9000)
	Fishing.record(&"carp", 41)
	Festivals.played["1:0"] = 0.92
	Festivals.played["1:2"] = true
	Relationships.met[&"bau"] = true
	Relationships.add_points(&"bau", 700)
	_set_date(0, 1)
	GameClock.year = 2
	_expect(YearBook.is_new_year(), "2년차 봄 1일은 새해")
	var r := YearBook.review()
	_expect(r["year"] == 1 and r["earned"] == 9000 and r["crops"] == 80 and r["top_crop"] == &"tomato" and r["top_count"] == 50, "첫해: 번 돈·보낸 작물·으뜸 작물")
	_expect(r["fish"] == 1 and r["big_fish"] == &"carp" and r["big_cm"] == 41 and r["friend"] == &"bau", "첫해: 물고기와 가장 가까운 이웃")
	_expect(r["festivals"] == [0.92, null, true, null], "첫해: 축제 네 번의 기록")
	_expect(r["title"] == "들꽃 마을의 새 이웃", "조금만 했으면 새 이웃")
	YearBook.begin_year()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(YearBook.to_dict()))
	YearBook.reset()
	YearBook.from_dict(saved)
	EventBus.item_shipped.emit(&"turnip", 600)
	Journal.add_sales(500)
	GameClock.year = 3
	r = YearBook.review()
	_expect(r["year"] == 2 and r["earned"] == 500 and r["crops"] == 600 and r["top_crop"] == &"turnip" and r["fish"] == 0, "둘째 해: 지난해 몫은 빼고 센다(저장한 뒤에도)")
	_expect(r["title"] == "흙을 사랑한 농부" and r["festivals"] == [null, null, null, null], "둘째 해: 많이 한 일이 이름이 된다")
	for a: Node in [PlayerState, Inventory, Relationships, Festivals, Journal, Fishing, Cooking, Forage, Requests, YearBook]:
		a.call("reset")
	GameClock.year = 1
	_set_date(0, 1)


func _test_festivals() -> void:
	PlayerState.reset()
	Inventory.reset()
	Relationships.reset()
	Festivals.reset()
	GameClock.year = 1
	for season in 4:
		var f := Festivals.of_season(season)
		_expect(not f.is_empty() and int(f["day"]) >= 2 and int(f["day"]) <= 27, "계절 %d 축제가 있다" % season)
		for npc: StringName in Festivals.SPOTS:
			var n := Dialogue.lines(npc, "fest_%s" % f["id"], "ko").size()
			_expect(n >= 1 and Dialogue.lines(npc, "fest_%s" % f["id"], "en").size() == n, "%s 축제 인사 (%s)" % [npc, f["id"]])
	# 봄 꽃 축제
	_set_date(0, 24)
	GameClock.year = 1
	GameClock.minutes = 9 * 60
	_expect(Festivals.is_today() and not Festivals.is_on(), "축제 날 아침 9시는 아직 열리기 전")
	GameClock.minutes = 12 * 60
	_expect(Festivals.is_on(), "12시에는 축제 중")
	var sol := Relationships.npc(&"sol")
	var steps := Festivals.npc_steps(sol)
	var at_fest := steps.filter(func(st: Dictionary) -> bool: return st["t"] == 9 * 60 + 30 and st["to"] == Festivals.SPOTS[&"sol"] and not st["inside"])
	_expect(at_fest.size() == 1 and steps[steps.size() - 1]["inside"] and int(steps[steps.size() - 1]["t"]) == 17 * 60 + 30, "축제 날 솔은 9시 반에 광장에 나왔다가 17시 반에 집에 들어간다")
	_expect(Journal.upcoming(9).any(func(e: Array) -> bool: return int(e[0]) == 24), "일지 일정에 축제가 있다")
	var p0 := Relationships.points_of(&"bau")
	_expect(Festivals.on_first_talk(&"bau") == "" and Relationships.points_of(&"bau") == p0 + Festivals.TALK_BONUS, "축제 날 첫 대화 호감도 +%d" % Festivals.TALK_BONUS)
	var res := Festivals.play_host(0)
	_expect(res["toast"] != "" and Festivals.has_played(), "꽃 축제 춤추기")
	_expect(Relationships.points_of(&"mira") >= Festivals.ALL_BONUS, "춤추면 모두와 가까워진다")
	_expect(Festivals.play_host(0)["toast"] == "", "놀거리는 한 해에 한 번")
	# 가을 품평회: 호박은 1등
	_set_date(2, 22)
	GameClock.year = 1
	GameClock.minutes = 12 * 60
	Inventory.slots[5] = {"id": &"pumpkin", "count": 2}
	var m0 := PlayerState.money
	res = Festivals.play_host(5)
	_expect(PlayerState.money == m0 + 1500 and Inventory.count_at(5) == 1, "품평회에 호박을 내면 1등 1,500G (%d)" % (PlayerState.money - m0))
	# 여름 수박 잔치: 놀이 없이는 작물이 있어야 보탠다(빈손 놀이는 festival_test)
	_set_date(1, 20)
	GameClock.year = 1
	GameClock.minutes = 12 * 60
	Inventory.slots[6] = {}
	_expect(Festivals.play_host(6)["toast"] == "" and not Festivals.has_played(), "작물이 없으면 잔치에 보탤 수 없다")
	Inventory.slots[6] = {"id": &"watermelon", "count": 1}
	m0 = PlayerState.money
	Festivals.play_host(6)
	_expect(PlayerState.money == m0 + 500 and Inventory.item_at(6) == null, "수박을 보태면 500G")
	# 겨울 별빛 축제: 밤에 열리고, 주민이 선물을 준다(한 번)
	_set_date(3, 25)
	GameClock.year = 1
	GameClock.minutes = 12 * 60
	_expect(not Festivals.is_on(), "별빛 축제는 낮에는 열리지 않는다")
	GameClock.minutes = 20 * 60
	_expect(Festivals.is_on(), "별빛 축제는 밤에 열린다")
	var seeds0 := Inventory.count_of(&"strawberry_seeds")
	_expect(Festivals.on_first_talk(&"mira") != "" and Inventory.count_of(&"strawberry_seeds") == seeds0 + 5, "미라가 딸기 씨앗을 준다")
	_expect(Festivals.on_first_talk(&"mira") == "", "선물은 한 번만")
	# 축제 날은 비가 오지 않는다
	_set_date(0, 1)
	GameClock.year = 2
	var rained := false
	for i in 200:
		if World.call("_roll_weather", 24) == World.RAIN:
			rained = true
	_expect(not rained, "축제 날에는 비가 오지 않는다")
	var saved := Festivals.to_dict()
	Festivals.reset()
	Festivals.from_dict(JSON.parse_string(JSON.stringify(saved)))
	_expect(Festivals.played.size() == 3 and Festivals.star_gifts.size() == 1, "축제 기록 저장·불러오기")
	Festivals.reset()
	Relationships.reset()
	Inventory.reset()
	PlayerState.reset()
	GameClock.minutes = GameClock.DAY_START_MINUTES
	_set_date(0, 1)


func _test_journal() -> void:
	PlayerState.reset()
	Journal.reset()
	var was_running := GameClock.running
	GameClock.running = true
	GameClock.year = 1
	var items := Journal.crop_items()
	_expect(items.size() == Journal.target(&"ship_all"), "출하 도감 작물 수가 목표와 같다 (%d)" % items.size())
	_expect(items.all(func(it: ItemData) -> bool: return it.kind == ItemData.Kind.PRODUCE), "도감에는 수확물만")
	EventBus.item_shipped.emit(&"wood", 5)
	_expect(Journal.shipped.is_empty(), "재료 출하는 도감에 안 오른다")
	var m0 := PlayerState.money
	EventBus.item_shipped.emit(&"turnip", 3)
	_expect(Journal.done.has(&"first_ship") and PlayerState.money == m0 + Journal.reward(&"first_ship"), "첫 출하 목표 보상")
	for it in items:
		EventBus.item_shipped.emit(it.id, 1)
	_expect(Journal.done.has(&"ship_5") and Journal.done.has(&"ship_all"), "작물 모두 출하 목표")
	Journal.add_sales(1200)
	_expect(Journal.done.has(&"day_1000") and Journal.best_day == 1200, "하루 1,000G 목표")
	var m1 := PlayerState.money
	Journal.check()
	_expect(PlayerState.money == m1, "이룬 목표는 다시 보상하지 않는다")
	var saved := Journal.to_dict()
	Journal.reset()
	Journal.from_dict(JSON.parse_string(JSON.stringify(saved)))
	_expect(Journal.done.has(&"ship_all") and int(Journal.shipped.get(&"turnip", 0)) == 4 and Journal.total_earned == 1200, "일지 저장·불러오기")
	GameClock.running = false
	Relationships.reset()
	Journal.reset()
	Journal.check()
	_expect(Journal.done.is_empty(), "게임이 멈춰 있으면(불러오는 중) 목표를 따지지 않는다")
	GameClock.running = was_running
	Journal.reset()
	PlayerState.reset()


func _test_bag_rules() -> void:
	Inventory.reset()
	PlayerState.reset()
	# 핫바(8칸)가 차면 9번째 칸부터 들어간다
	for id in [&"turnip", &"carrot", &"wood", &"stone"]:
		Inventory.add_item(id, 5)
	var hidden := -1
	for i in range(Inventory.HOTBAR_SIZE, Inventory.SIZE):
		if Inventory.item_at(i) != null:
			hidden = i
			break
	_expect(hidden >= Inventory.HOTBAR_SIZE, "핫바가 차면 가방 9번째 칸부터 들어간다 (%d)" % hidden)
	_expect(Inventory.item_at(7) == null and Inventory.item_at(Inventory.HOTBAR_SIZE).id == &"wood", "재료는 가방 칸부터 채워 핫바를 비워 둔다")
	Inventory.add_item(&"potato_seeds", 3)
	_expect(Inventory.item_at(7) != null and Inventory.item_at(7).id == &"potato_seeds", "씨앗은 핫바 빈칸에 들어간다")
	var moved := Inventory.item_at(hidden)
	Inventory.swap(hidden, 0)
	_expect(Inventory.item_at(0) == moved and Inventory.item_at(hidden) != null and Inventory.item_at(hidden).id == &"hoe", "가방 칸과 핫바 칸을 맞바꾼다")
	# 같은 물건은 합친다
	Inventory.slots[20] = {"id": &"turnip", "count": 3}
	var t := Inventory.slots.find_custom(func(sl: Dictionary) -> bool: return not sl.is_empty() and sl["id"] == &"turnip")
	Inventory.swap(20, t)
	_expect(Inventory.slots[20].is_empty() and Inventory.count_of(&"turnip") == 8, "같은 물건은 한 칸으로 합친다 (%d)" % Inventory.count_of(&"turnip"))
	_expect(Inventory.sellable_slots().all(func(i: int) -> bool: return Inventory.item_at(i).kind != ItemData.Kind.TOOL), "팔 수 있는 칸에 도구는 없다")
	# 먹기
	var turnip := ItemDB.item(&"turnip")
	_expect(PlayerState.eat_energy(turnip) > 0 and PlayerState.eat_energy(ItemDB.item(&"hoe")) == 0 and PlayerState.eat_energy(ItemDB.item(&"turnip_seeds")) == 0, "작물만 먹을 수 있다")
	_expect(PlayerState.eat_energy(ItemDB.item(&"pumpkin")) > PlayerState.eat_energy(turnip), "비싼 작물이 기력을 더 채운다")
	var ti := Inventory.slots.find_custom(func(sl: Dictionary) -> bool: return not sl.is_empty() and sl["id"] == &"turnip")
	_expect(not PlayerState.eat(ti), "기력이 가득하면 먹지 않는다")
	PlayerState.use_energy(100)
	var e0 := PlayerState.energy
	_expect(PlayerState.eat(ti), "작물을 먹는다")
	_expect(PlayerState.energy == e0 + PlayerState.eat_energy(turnip) and Inventory.count_of(&"turnip") == 7, "기력이 차고 하나가 줄어든다 (%d→%d)" % [e0, PlayerState.energy])
	Inventory.reset()
	PlayerState.reset()


## 가방 창: 칸 두 번 눌러 맞바꾸기, 출하 상자에서 가방째 넣기.
func _test_bag_window() -> void:
	Inventory.reset()
	for id in [&"turnip", &"carrot", &"wood", &"stone", &"potato"]:
		Inventory.add_item(id, 4)
	var dialogs: Node = get_tree().get_first_node_in_group(&"dialogs")
	dialogs.call("open_bag")
	await _frames(2)
	var buttons := _bag_buttons(dialogs)
	_expect(buttons.size() == Inventory.SIZE, "가방 창에 24칸 (%d)" % buttons.size())
	var far := Inventory.SIZE - 1
	Inventory.slots[far] = {"id": &"strawberry", "count": 2}
	Inventory.changed.emit()
	buttons[far].pressed.emit()
	buttons[2].pressed.emit()
	_expect(Inventory.item_at(2) != null and Inventory.item_at(2).id == &"strawberry", "누른 두 칸이 자리를 바꾼다")
	_expect(Inventory.item_at(far) != null and Inventory.item_at(far).id == &"axe", "바뀐 자리에 원래 물건")
	dialogs.emit_signal(&"_menu_closed", null)
	await _frames(2)
	_expect(not dialogs.is_open(), "가방 창을 닫는다")
	# 출하 상자: 도구를 들고 있으면 가방이 출하 모드로 열린다
	var bin := _farm.get_node("Props/ShippingBin")
	Inventory.select(0)
	bin.interact(_player)
	await _frames(2)
	_expect(dialogs.is_open(), "도구를 들고 출하 상자를 누르면 가방이 열린다")
	var produce := Inventory.sellable_slots().filter(func(i: int) -> bool: return Inventory.item_at(i).kind == ItemData.Kind.PRODUCE).size()
	var all := _find_button(dialogs, tr("작물 모두 넣기"))
	_expect(all != null, "작물 모두 넣기 버튼")
	if all:
		all.pressed.emit()
	await _frames(1)
	_expect(Inventory.count_of(&"turnip") == 0 and Inventory.count_of(&"strawberry") == 0 and Inventory.count_of(&"wood") == 4, "작물만 모두 넣는다")
	_expect(bin.contents.size() == produce and int(bin.pending_total()) > 0, "출하 상자에 %d칸, %dG" % [bin.contents.size(), bin.pending_total()])
	dialogs.emit_signal(&"_menu_closed", null)
	await _frames(2)
	bin.contents.clear()
	Inventory.reset()


## 보관 상자(가방 ↔ 상자)와 스프링클러(만들기, 놓기, 아침 물주기, 줍기, 저장).
func _test_chest_and_sprinklers() -> void:
	Inventory.reset()
	PlayerState.reset()
	var chest := _farm.get_node("Props/StorageChest")
	_expect(chest != null, "집 앞에 보관 상자가 있다")
	Inventory.add_item(&"wood", 30)
	Inventory.add_item(&"turnip", 4)
	var wi := Inventory.slots.find_custom(func(sl: Dictionary) -> bool: return not sl.is_empty() and sl["id"] == &"wood")
	_expect(chest.put_from_bag(wi) and Inventory.count_of(&"wood") == 0, "가방 칸을 통째로 상자에 넣는다")
	Inventory.add_item(&"wood", 5)
	_expect(chest.put_matching() >= 1 and Inventory.count_of(&"wood") == 0 and Inventory.count_of(&"turnip") == 4, "같은 물건만 넣기")
	var ci: int = chest.slots.find_custom(func(sl: Dictionary) -> bool: return not sl.is_empty() and sl["id"] == &"wood")
	_expect(int(chest.slots[ci]["count"]) == 35, "상자 안 나무 35개")
	_expect(chest.take_to_bag(ci) and Inventory.count_of(&"wood") == 35 and chest.slots[ci].is_empty(), "상자에서 꺼낸다")
	chest.put_matching()
	chest.add(&"stone", 7)
	var saved: Dictionary = chest.to_dict()
	chest.from_dict({})
	_expect(chest.slots.all(func(sl: Dictionary) -> bool: return sl.is_empty()), "빈 저장이면 상자가 빈다")
	chest.from_dict(JSON.parse_string(JSON.stringify(saved)))
	_expect(chest.slots.any(func(sl: Dictionary) -> bool: return not sl.is_empty() and sl["id"] == &"stone" and int(sl["count"]) == 7), "상자 저장·불러오기")
	chest.from_dict({})
	# 스프링클러 만들기
	Inventory.reset()
	PlayerState.money = 1000
	_expect(not PlayerState.can_craft(&"sprinkler"), "재료가 없으면 못 만든다")
	Inventory.add_item(&"wood", 10)
	Inventory.add_item(&"stone", 10)
	_expect(PlayerState.craft(&"sprinkler") and Inventory.count_of(&"sprinkler") == 1 and PlayerState.money == 750, "스프링클러를 만든다 (250G, 나무·돌 5)")
	# 놓기: 빈 땅에
	var row := 10
	for x in range(3, 9):
		var c := Vector2i(x, row)
		if _grid.debris_at(c) != &"":
			_grid.do_tool_action(&"clear", c)
		if _grid.is_tilled(c) or _grid.has_sprinkler(c):
			_grid.cells.erase(c)
			_grid.call("_remove_sprinkler", c)
	_teleport(Vector2i(4, row), Vector3.RIGHT)
	var si := Inventory.slots.find_custom(func(sl: Dictionary) -> bool: return not sl.is_empty() and sl["id"] == &"sprinkler")
	Inventory.swap(si, 0)
	Inventory.select(0)
	await _frames(2)
	var ghosts := _farm.get("_reach_cursors") as Array
	_expect(ghosts.filter(func(g: Node3D) -> bool: return g.visible).size() >= 3, "스프링클러를 들면 물 닿는 칸이 보인다")
	await _use()
	var spot := Vector2i(5, row)
	_expect(_grid.has_sprinkler(spot) and Inventory.count_of(&"sprinkler") == 0, "빈 땅에 스프링클러를 놓는다")
	# 둘레 칸을 갈아 두면 다음 날 아침 젖어 있다
	for d in FarmGrid.SPRINKLER_REACH:
		var c: Vector2i = spot + d
		if _grid.in_area(c) and not _grid.is_tilled(c) and not _grid.has_sprinkler(c):
			if _grid.debris_at(c) != &"":
				_grid.do_tool_action(&"clear", c)
			_grid.do_tool_action(&"till", c)
	_grid.advance_day()
	var wet := 0
	for d in FarmGrid.SPRINKLER_REACH:
		if _grid.state(spot + d).get("watered", false):
			wet += 1
	_expect(wet >= 3, "아침에 둘레 칸이 젖어 있다 (%d)" % wet)
	_expect(_grid.tool_action(ItemData.Tool.HOE, spot) == &"", "스프링클러 칸은 갈 수 없다")
	var gs: Dictionary = _grid.to_dict()
	_grid.from_dict(JSON.parse_string(JSON.stringify(gs)))
	_expect(_grid.has_sprinkler(spot), "스프링클러 저장·불러오기")
	# 곡괭이로 다시 줍는다
	_expect(_grid.tool_action(ItemData.Tool.PICKAXE, spot) == &"pickup_sprinkler", "곡괭이로 주울 수 있다")
	_grid.do_tool_action(&"pickup_sprinkler", spot)
	_expect(not _grid.has_sprinkler(spot), "주우면 밭에서 사라진다")
	Inventory.reset()
	PlayerState.reset()


## 채집: 아침마다 그 계절 채집물이 놓이고, 주우면 가방에, 일지 도감에 오른다.
## 낚시: 계절·시각·날씨마다 물고기가 다르고, 연못에서 던지기 → 입질 → 초록 칸에서 누르면 낚는다.
func _test_fishing() -> void:
	Fishing.reset()
	Inventory.reset()
	PlayerState.reset()
	# 나오는 물고기
	var spring := Fishing.available(0, 9 * 60, 0)
	_expect(spring.has(&"crucian_carp") and spring.has(&"chinese_minnow") and not spring.has(&"smelt") and not spring.has(&"loach"), "봄 아침 연못: 붕어·버들치, 빙어·미꾸라지는 없다 (%s)" % [spring])
	_expect(not Fishing.available(0, 14 * 60, 0).has(&"chinese_minnow"), "버들치는 아침에만")
	_expect(Fishing.available(2, 14 * 60, 1).has(&"loach") and not Fishing.available(2, 14 * 60, 0).has(&"loach"), "미꾸라지는 가을 비 오는 날에만")
	_expect(Fishing.available(1, 21 * 60, 0).has(&"catfish") and Fishing.available(1, 10 * 60, 1).has(&"catfish") and not Fishing.available(1, 10 * 60, 0).has(&"catfish"), "메기는 밤이나 비 오는 날")
	var winter := Fishing.available(3, 12 * 60, 0)
	_expect(winter.has(&"smelt") and winter.size() == 2, "겨울에는 빙어(와 아주 드문 황금 잉어)만 (%s)" % [winter])
	for id: StringName in Fishing.FISH:
		var it := ItemDB.item(id)
		_expect(it != null and it.icon != null and it.sell_price > 0, "물고기 아이템·그림·값이 있다 (%s)" % id)
		_expect(PlayerState.eat_energy(it) == 0, "물고기는 날로 먹지 않는다 (%s)" % id)
	var seen := {}
	for season in 4:
		for id in Fishing.available(season, 21 * 60, 1) + Fishing.available(season, 8 * 60, 0) + Fishing.available(season, 14 * 60, 1):
			seen[id] = true
	_expect(seen.size() == Fishing.FISH.size(), "모든 물고기가 한 해 안에 낚인다 (%d/%d)" % [seen.size(), Fishing.FISH.size()])
	# 낚싯대: 셋째 날 아침
	_set_date(0, 2)
	GameClock.year = 1
	EventBus.day_started.emit(GameClock.total_days())
	_expect(Inventory.count_of(Fishing.ROD) == 0, "둘째 날에는 아직 낚싯대가 없다")
	_set_date(0, 3)
	GameClock.year = 1
	EventBus.day_started.emit(GameClock.total_days())
	_expect(Inventory.count_of(Fishing.ROD) == 1 and Fishing.rod_given, "셋째 날 아침 할아버지의 낚싯대를 찾는다")
	EventBus.day_started.emit(GameClock.total_days())
	_expect(Inventory.count_of(Fishing.ROD) == 1, "낚싯대는 한 번만 준다")
	# 연못에서 던지기
	_set_date(0, 10)
	GameClock.minutes = 9 * 60
	World.weather = World.SUNNY
	Inventory.select(_slot_of(Fishing.ROD))
	_player.global_position = FarmPond.edge_point(0.0, 0.6)
	_player.velocity = Vector3.ZERO
	_player.facing = Vector3.LEFT
	_player._update_facing_cell(true)
	_player._update_target()
	await _frames(2)
	var e0 := PlayerState.energy
	FishingSession.debug_wait = 0.2
	_player.use_tool()
	_expect(_player.fishing != null and PlayerState.energy == e0 - Fishing.ENERGY, "연못을 보고 낚싯대를 쓰면 던진다 (기력 -%d)" % (e0 - PlayerState.energy))
	var s := _player.fishing
	await _until(func() -> bool: return _player.fishing == null or _player.fishing.state == FishingSession.State.BITE, 3.0)
	_expect(is_instance_valid(s) and s.state == FishingSession.State.BITE, "기다리면 입질이 온다")
	_player.use_tool()
	_expect(s.is_reeling(), "입질에 누르면 감기로 넘어간다")
	# 표시가 초록 칸에 올 때 누른다
	await _until(func() -> bool: return s.marker() >= s.zone().x + 0.01 and s.marker() <= s.zone().y - 0.01, 4.0)
	var fish := s.fish
	_player.interact()
	await _frames(2)
	_expect(_player.fishing == null and Inventory.count_of(fish) == 1, "초록 칸에서 누르면 낚는다 (%s)" % fish)
	_expect(Fishing.count_of(fish) == 1 and Fishing.best_of(fish) > 0, "도감에 적힌다 (%dcm)" % Fishing.best_of(fish))
	_expect(Journal.progress(&"fish_first") == 1, "일지: 처음으로 물고기 낚기")
	# 입질 전에 누르면 그냥 감는다, 움직이면 끝난다
	FishingSession.debug_wait = 5.0
	_player.use_tool()
	s = _player.fishing
	await _seconds(FishingSession.CAST_SECONDS + 0.3)
	_player.use_tool()
	await _frames(2)
	_expect(_player.fishing == null and not is_instance_valid(s), "입질 전에 누르면 줄을 감고 끝난다")
	_player.use_tool()
	s = _player.fishing
	await _frames(5)
	Input.action_press(&"move_right")
	await _frames(4)
	Input.action_release(&"move_right")
	await _frames(2)
	_expect(_player.fishing == null, "움직이면 줄을 감는다")
	# 입질을 놓치면 달아난다
	FishingSession.debug_wait = 0.1
	_player.use_tool()
	s = _player.fishing
	await _until(func() -> bool: return _player.fishing == null, FishingSession.BITE_SECONDS + 2.0)
	_expect(_player.fishing == null and Fishing.kinds() == 1, "입질에 누르지 않으면 달아난다")
	# 하루에 낚을 수 있는 수를 다 채우면 연못이 조용해지고 기력도 쓰지 않는다
	Fishing.caught_today = Fishing.DAILY + Fishing.RAIN_BONUS
	var e_quiet := PlayerState.energy
	_player.use_tool()
	await _frames(2)
	_expect(_player.fishing == null and PlayerState.energy == e_quiet, "하루 낚을 수를 채우면 더 던지지 않는다")
	EventBus.day_started.emit(GameClock.day)
	_expect(Fishing.left_today() >= Fishing.DAILY, "다음 날 연못이 다시 찬다")
	# 물에서 먼 곳
	_player.global_position = Player.cell_center(Vector2i(8, 5))
	_player.facing = Vector3.BACK
	_player._update_facing_cell(true)
	await _frames(2)
	_player.use_tool()
	_expect(_player.fishing == null, "물이 없는 곳에서는 던지지 않는다")
	# 잔교: 물가에서 걸어 올라가 끝에 서서 던지면 찌는 잔교 너머 물에 떨어진다
	Fishing.caught_today = 0
	_player.global_position = FarmPond.dock_start() - FarmPond.dock_dir() * 1.6
	_player.velocity = Vector3.ZERO
	await _frames(2)
	Input.action_press(&"move_up")
	await _until(func() -> bool: return Vector2(_player.global_position.x - FarmPond.dock_end().x, _player.global_position.z - FarmPond.dock_end().z).length() < 0.7, 4.0)
	await _seconds(0.4)
	Input.action_release(&"move_up")
	await _seconds(0.3)
	var on := _player.global_position
	_expect(FarmPond.on_dock(on) and absf(on.y - FarmPond.DECK_Y) < 0.05, "잔교에 걸어 올라가 데크 위에 선다 (%s)" % on)
	_expect(on.distance_to(FarmPond.dock_end()) < 0.6, "잔교 끝에서 물에 빠지지 않고 멈춘다 (%.2f)" % on.distance_to(FarmPond.dock_end()))
	FishingSession.debug_wait = 5.0
	_player.facing = FarmPond.dock_dir()
	_player._update_facing_cell(true)
	await _frames(2)
	_player.use_tool()
	s = _player.fishing
	_expect(s != null, "잔교 끝에서 낚싯대를 던진다")
	if s:
		await _seconds(FishingSession.CAST_SECONDS + 0.2)
		var bob: Vector3 = s._target
		_expect(FarmPond.contains(bob, -0.4) and not FarmPond.on_dock(bob, 0.3), "찌는 잔교 너머 물 위에 떨어진다 (%s)" % bob)
		_expect(bob.distance_to(on) > 1.5, "넓은 연못이라 멀리 던진다 (%.1fm)" % bob.distance_to(on))
		_player.use_tool()
		await _frames(2)
	FishingSession.debug_wait = -1.0
	# 저장
	var saved := Fishing.to_dict()
	Fishing.reset()
	Fishing.from_dict(JSON.parse_string(JSON.stringify(saved)))
	_expect(Fishing.count_of(fish) == 1 and Fishing.rod_given and Fishing.caught_today == saved["caught_today"], "낚시 기록 저장·불러오기")
	Fishing.reset()
	Inventory.reset()


func _until(cond: Callable, seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame


func _test_forage() -> void:
	Inventory.reset()
	Forage.reset()
	_set_date(0, 5)
	GameClock.year = 1
	Forage.on_new_day()
	var here := Forage.items_at(&"farm")
	_expect(here.size() == Forage.PER_DAY[&"farm"], "농장에 채집물 %d개" % here.size())
	_expect(here.values().all(func(id: StringName) -> bool: return Forage.ITEMS[0].has(id)), "봄 채집물만 놓인다")
	var again := Forage.to_dict()
	Forage.on_new_day()
	_expect(Forage.to_dict() == again, "같은 날이면 같은 자리·같은 물건")
	# 자리가 걸을 수 있는 빈 땅인지(다른 물체와 겹치지 않음)
	var space := _farm.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.5
	q.shape = sphere
	var blocked := 0
	for i in Forage.SPOTS[&"farm"].size():
		q.transform = Transform3D(Basis(), Forage.spot_position(&"farm", i) + Vector3(0, 0.95, 0))
		if not space.intersect_shape(q, 1).is_empty():
			blocked += 1
	_expect(blocked == 0, "농장 채집 자리가 모두 비어 있다 (막힌 곳 %d)" % blocked)
	await _frames(2)
	var spots := _farm.get_node("Forage").get_children().filter(func(n: Node) -> bool: return n is ForageSpot and not n.is_queued_for_deletion())
	_expect(spots.size() == here.size(), "농장에 채집물이 보인다 (%d)" % spots.size())
	var first: ForageSpot = spots[0]
	var id := first.item_id
	first.interact(_player)
	await _frames(2)
	_expect(Inventory.count_of(id) == 1 and int(Forage.found.get(id, 0)) == 1, "주우면 가방에 들어가고 도감에 오른다")
	_expect(Forage.items_at(&"farm").size() == here.size() - 1, "주운 자리는 비고")
	_expect(_farm.get_node("Forage").get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).size() == here.size() - 1, "화면에서도 사라진다")
	_expect(Journal.progress(&"forage_8") == 1, "일지 채집 목표 진행 1")
	_expect(PlayerState.eat_energy(ItemDB.item(id)) > 0 or ItemDB.item(id).kind == ItemData.Kind.MATERIAL, "봄나물은 먹을 수 있다")
	var saved := Forage.to_dict()
	Forage.reset()
	Forage.from_dict(JSON.parse_string(JSON.stringify(saved)))
	_expect(Forage.items_at(&"farm").size() == here.size() - 1 and int(Forage.found.get(id, 0)) == 1, "채집 저장·불러오기")
	# 새 계절이면 그 계절 것
	_set_date(3, 3)
	GameClock.year = 1
	Forage.on_new_day()
	_expect(Forage.items_at(&"town").values().all(func(x: StringName) -> bool: return Forage.ITEMS[3].has(x)), "겨울에는 겨울 채집물")
	Forage.reset()
	Inventory.reset()
	_set_date(0, 1)


func _bag_buttons(dialogs: Node) -> Array[Button]:
	var out: Array[Button] = []
	for g in dialogs.find_children("*", "GridContainer", true, false):
		if (g as GridContainer).columns == 8:
			for c in g.get_children():
				if c is Button:
					out.append(c)
	return out


func _find_button(root: Node, text: String) -> Button:
	for b in root.find_children("*", "Button", true, false):
		if (b as Button).text == text:
			return b
	return null


func _test_upgraded_tools() -> void:
	PlayerState.reset()
	Inventory.reset()
	PlayerState.tool_levels = {&"hoe": 2, &"watering_can": 2, &"pickaxe": 2}
	PlayerState.refill_water()
	var row := 9
	for x in range(3, 10):
		var c := Vector2i(x, row)
		if _grid.debris_at(c) != &"":
			_grid.do_tool_action(&"clear", c)
		if _grid.is_tilled(c):
			_grid.do_tool_action(&"untill", c)
	_teleport(Vector2i(3, row), Vector3.RIGHT)
	_expect(_player.target_cell == Vector2i(4, row), "대상 칸이 오른쪽 (%s)" % _player.target_cell)
	_expect(_player.reach_cells(_player.target_cell, 3) == [Vector2i(4, row), Vector2i(5, row), Vector2i(6, row)], "닿는 칸이 바라보는 쪽으로 이어진다")

	Inventory.select(0)  # 괭이
	await _frames(2)
	var ghosts := _farm.get("_reach_cursors") as Array
	_expect(ghosts.filter(func(g: Node3D) -> bool: return g.visible).size() == 2, "손본 괭이를 들면 함께 닿는 칸 둘이 보인다")
	var energy0 := PlayerState.energy
	await _use()
	var tilled := [4, 5, 6].filter(func(x: int) -> bool: return _grid.is_tilled(Vector2i(x, row)))
	_expect(tilled.size() == 3, "손본 괭이는 세 칸을 간다 (%d)" % tilled.size())
	_expect(energy0 - PlayerState.energy == Balance.data.tool_energy, "기력은 한 번만 든다 (%d)" % (energy0 - PlayerState.energy))

	Inventory.select(1)  # 물뿌리개
	var water0 := PlayerState.water
	await _use()
	var wet := [4, 5, 6].filter(func(x: int) -> bool: return _grid.state(Vector2i(x, row)).get("watered", false))
	_expect(wet.size() == 3, "손본 물뿌리개는 세 칸에 물을 준다 (%d)" % wet.size())
	_expect(water0 - PlayerState.water == 3, "칸마다 물이 든다 (%d)" % (water0 - PlayerState.water))

	Inventory.select(2)  # 도끼(손보지 않음)
	await _frames(2)
	_expect(not ghosts.any(func(g: Node3D) -> bool: return g.visible), "다른 도구를 들면 겹 칸 표시가 사라진다")

	# 손본 곡괭이로 돌 깨기: 기력 절반
	var stone := Vector2i(8, row)
	_grid.call("_add_debris", stone, &"stone")
	_teleport(Vector2i(7, row), Vector3.RIGHT)
	Inventory.select(3)
	energy0 = PlayerState.energy
	await _use()
	_expect(_grid.debris_at(stone) == &"", "돌을 깼다")
	_expect(energy0 - PlayerState.energy == maxi(1, Balance.data.tool_energy / 2), "손본 곡괭이는 기력이 절반 (%d)" % (energy0 - PlayerState.energy))
	PlayerState.reset()


func _teleport(cell: Vector2i, facing: Vector3) -> void:
	_player.global_position = Player.cell_center(cell)
	_player.velocity = Vector3.ZERO
	_player.facing = facing
	_player._update_facing_cell(true)
	_player._update_target()


func _use() -> void:
	_player.use_tool()
	await _frames(2)
	while _player.is_busy():
		await get_tree().process_frame
	await _frames(2)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _expect(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)


func _finish() -> void:
	if _failures.is_empty():
		print("성장 테스트 통과")
		get_tree().quit(0)
	else:
		print("성장 테스트 실패: %d건" % _failures.size())
		get_tree().quit(1)
