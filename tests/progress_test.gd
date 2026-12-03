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
	_test_bag_rules()
	_test_journal()

	_farm = load("res://scenes/farm.tscn").instantiate()
	add_child(_farm)
	await _frames(5)
	_player = _farm.get_node("Player")
	_grid = _farm.get_node("FarmGrid")
	await _test_upgraded_tools()
	await _test_bag_window()
	await _test_event_in_town()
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
			_expect(product.kind == ItemData.Kind.PRODUCE, "봄에는 작물 수확물을 부탁한다 (%s)" % r["item"])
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
		if Requests.MATERIALS.has(r["item"]):
			seen += 1
	_expect(seen == Requests.active.size(), "겨울 부탁은 모두 재료다 (%d/%d)" % [seen, Requests.active.size()])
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
	_expect(not PlayerState.can_upgrade(&"hoe"), "두 번은 손볼 수 없다")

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


func _cancel_event() -> InputEvent:
	var e := InputEventAction.new()
	e.action = &"ui_cancel"
	e.pressed = true
	return e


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
	_expect(ghosts.size() == 2 and ghosts.all(func(g: Node3D) -> bool: return g.visible), "손본 괭이를 들면 함께 닿는 칸이 보인다")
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
