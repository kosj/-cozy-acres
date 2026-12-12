extends Node
## 헤드리스 스모크 테스트. CI와 로컬에서 실행한다.
##   godot --headless --path . res://tests/smoke_test.tscn
## 농장 씬을 띄워 이동, 시간, 하루 농사 한 바퀴(갈기→심기→물주기→성장→수확→출하→정산), 저장·불러오기를 확인한다.
## M3: 마을 오가기(밭 상태 유지), 마을 사람 대화·선물·호감도, 가게 영업, 마을에서 쓰러지기, 비, 봄 28일 끝까지 돌리기와 계절 시듦.
## 하나라도 실패하면 종료 코드 1로 끝난다.

var _failures: Array[String] = []
var _farm: Node3D
var _player: Player
var _grid: FarmGrid


func _ready() -> void:
	# 기본은 한국어. -- --lang=en 으로 영어에서도 한 바퀴 돌려 본다(글 비교는 tr()로 한다).
	var lang := "ko"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			lang = a.trim_prefix("--lang=")
	Locale.set_language(lang, false)
	print("언어: %s" % lang)
	_delete_save()
	Inventory.reset()
	PlayerState.reset()
	Relationships.reset()
	World.forced_weather = World.SUNNY
	World.weather = World.SUNNY
	Platform.is_touch = true  # 마우스 위치가 대상 칸 고르기에 끼어들지 않게 한다

	_farm = load("res://scenes/farm.tscn").instantiate()
	World.auto_continue = true
	add_child(_farm)
	await _frames(5)
	_player = _farm.get_node("Player")
	_grid = _farm.get_node("FarmGrid")

	await _test_movement()
	await _test_farming_loop()
	await _test_save_load()
	await _test_clock()
	await _test_town()
	await _test_pass_out_in_town()
	await _test_rain()
	await _test_spring_to_summer()
	_test_gift_rules()

	Quality.apply(Quality.Preset.LOW)
	_expect(get_viewport().scaling_3d_scale <= 0.7 + 0.001 and is_equal_approx(get_viewport().scaling_3d_scale, Quality.scale_for(get_viewport().size)), "LOW 프리셋에서 3D 해상도 0.7배 이하 (%.2f)" % get_viewport().scaling_3d_scale)
	# 휴대폰(기기 픽셀 비율 3, 1170x2532)에서는 픽셀 예산에 맞춰 더 낮춘다.
	# 웹 시작 화질: 칩 이름으로 고른다
	var QS: Variant = Quality.get_script()
	_expect(QS.start_preset("ANGLE (Qualcomm, Adreno (TM) 830, OpenGL ES 3.2)", true) == Quality.Preset.HIGH, "Adreno 830 휴대폰은 HIGH로 시작")
	_expect(QS.start_preset("ANGLE (Qualcomm, Adreno (TM) 750, OpenGL ES 3.2)", true) == Quality.Preset.HIGH, "Adreno 750 휴대폰은 HIGH로 시작")
	_expect(QS.start_preset("ANGLE (Qualcomm, Adreno (TM) 730, OpenGL ES 3.2)", true) == Quality.Preset.MEDIUM and QS.start_preset("ANGLE (Qualcomm, Adreno (TM) 810, OpenGL ES 3.2)", true) == Quality.Preset.MEDIUM, "Adreno 730·810 휴대폰은 MEDIUM으로 시작")
	_expect(QS.start_preset("ANGLE (Qualcomm, Adreno (TM) 619, OpenGL ES 3.2)", true) == Quality.Preset.LOW, "Adreno 619 휴대폰은 LOW로 시작")
	_expect(QS.start_preset("Mali-G715 MC7", true) == Quality.Preset.MEDIUM and QS.start_preset("Mali-G57 MC2", true) == Quality.Preset.LOW, "Mali 세대로 시작 화질을 고른다")
	_expect(QS.start_preset("", true) == Quality.Preset.LOW and QS.start_preset("", false) == Quality.Preset.MEDIUM, "칩 이름을 모르면 휴대폰 LOW, PC MEDIUM")
	_expect(QS.start_preset("ANGLE (NVIDIA, NVIDIA GeForce RTX 3060 Direct3D11 vs_5_0 ps_5_0, D3D11)", false) == Quality.Preset.HIGH, "PC 외장 그래픽은 HIGH로 시작")
	_expect(QS.start_preset("ANGLE (Intel, Intel(R) UHD Graphics 620 Direct3D11 vs_5_0 ps_5_0, D3D11)", false) == Quality.Preset.MEDIUM, "PC 내장 그래픽은 MEDIUM으로 시작")
	# 자동 화질은 평소 프레임 시간(중앙값)으로 본다: 60fps 중 긴 끊김 몇 번은 느리다고 보지 않는다
	var dts := PackedFloat32Array()
	for i in 180:
		dts.append(1.0 / 60.0)
	for i in 4:
		dts.append(0.6)
	_expect(QS.steady_fps(dts) > 55.0, "끊김 몇 번 섞인 60fps는 그대로 60fps로 본다 (%.0f)" % QS.steady_fps(dts))
	# 부드럽게 맞추기: 3D 해상도 배율을 곱한다
	var sf0: float = Quality.scale_factor
	var base_sc: float = Quality.scale_for(Vector2i(800, 1200))
	Quality.scale_factor = 0.88
	_expect(absf(Quality.scale_for(Vector2i(800, 1200)) - base_sc * 0.88) < 0.001 or Quality.scale_for(Vector2i(800, 1200)) == Quality.MIN_SCALE, "부드럽게 맞추기 배율이 3D 해상도에 곱해진다")
	Quality.scale_factor = sf0
	# 해상도를 낮춰도 빨라지지 않으면 되돌리고 그만 낮춘다
	var keep := [Quality.scale_factor, Quality._soft_prev_fps, Quality._soft_done, get_viewport().scaling_3d_scale]
	Quality.scale_factor = 1.0
	Quality._soft_prev_fps = 0.0
	Quality._soft_done = false
	Quality._soft_step(45.0)
	var after_one: float = Quality.scale_factor
	Quality._soft_step(46.0)
	_expect(after_one < 1.0 and Quality.scale_factor == 1.0 and Quality._soft_done, "빨라지지 않은 해상도 낮춤은 되돌리고 멈춘다 (%.2f → %.2f)" % [after_one, Quality.scale_factor])
	Quality.scale_factor = keep[0]
	Quality._soft_prev_fps = keep[1]
	Quality._soft_done = keep[2]
	get_viewport().scaling_3d_scale = keep[3]
	var phone := Quality.scale_for(Vector2i(1170, 2532))
	_expect(phone < 0.5 and phone >= Quality.MIN_SCALE, "휴대폰 화면에서 3D 해상도가 픽셀 예산에 맞춰진다 (%.2f배, %.2f백만 픽셀)" % [phone, 1170 * 2532 * phone * phone / 1e6])

	_delete_save()
	_finish()


func _test_movement() -> void:
	_teleport(Vector2i(5, 9), Vector3.FORWARD)
	var start := _player.global_position
	Input.action_press(&"move_right")
	await _seconds(1.0)
	Input.action_release(&"move_right")
	var moved := _player.global_position.x - start.x
	_expect(moved > 2.0, "오른쪽 입력 1초에 2m 이상 이동 (실제 %.2fm)" % moved)
	_expect(absf(_player.global_position.y) < 0.05, "땅 위에 서 있음 (y=%.3f)" % _player.global_position.y)
	_expect(_player.facing_cell.x >= _player.current_cell().x, "오른쪽을 볼 때 앞 칸이 오른쪽 (%s)" % _player.facing_cell)


func _test_farming_loop() -> void:
	var cell := Vector2i(6, 5)
	_teleport(Vector2i(5, 5), Vector3.RIGHT)
	if _grid.debris_at(cell) != &"":
		_grid.do_tool_action(&"clear", cell)
	_expect(_player.target_cell == cell, "대상 칸이 바라보는 칸 (%s)" % _player.target_cell)
	var energy0 := PlayerState.energy

	Inventory.select(0)  # 괭이
	await _use()
	_expect(_grid.is_tilled(cell), "괭이로 땅을 갈았다")
	_expect(PlayerState.energy < energy0, "도구를 쓰면 기력이 준다 (%d → %d)" % [energy0, PlayerState.energy])

	Inventory.select(4)  # 순무 씨앗 15개
	await _use()
	_expect(_grid.has_crop(cell), "씨앗을 심었다")
	_expect(Inventory.count_at(4) == 14, "씨앗이 하나 줄었다 (%d)" % Inventory.count_at(4))

	Inventory.select(1)  # 물뿌리개
	var water0 := PlayerState.water
	await _use()
	_expect(_grid.state(cell).get("watered", false), "물을 줬다")
	_expect(PlayerState.water == water0 - 1, "물뿌리개 물이 줄었다")

	# 순무는 물 받은 밤 4번이면 다 자란다. 첫날은 위에서 줬고, 나머지는 바로 물을 준다.
	var crop := ItemDB.crop(&"turnip")
	for night in crop.total_days():
		if night > 0:
			_grid.water(cell)
		GameClock.end_day()
		await _frames(2)
	_expect(_grid.harvestable(cell), "물 준 밤 %d번 뒤 수확할 수 있다 (age=%d)" % [crop.total_days(), _grid.state(cell).get("age", -1)])

	# 물을 안 준 날은 자라지 않는다.
	var other := Vector2i(8, 5)
	if _grid.debris_at(other) != &"":
		_grid.do_tool_action(&"clear", other)
	_grid.do_tool_action(&"till", other)
	_grid.plant(other, &"turnip")
	GameClock.end_day()
	await _frames(2)
	_expect(_grid.state(other)["age"] == 0, "물을 안 준 작물은 자라지 않는다")

	_teleport(Vector2i(5, 5), Vector3.RIGHT)
	_player.interact()
	await _idle()
	_expect(Inventory.count_of(&"turnip") == 1, "수확해서 순무 1개를 얻었다")
	_expect(_grid.is_tilled(cell) and not _grid.has_crop(cell), "수확한 칸은 갈린 흙으로 남는다")

	var bin: Node = _farm.get_node("Props/ShippingBin")
	for i in Inventory.SIZE:
		if Inventory.item_at(i) and Inventory.item_at(i).id == &"turnip":
			Inventory.selected = i
	bin.interact(_player)
	_expect(Inventory.count_of(&"turnip") == 0, "출하 상자에 넣었다")
	var money0 := PlayerState.money
	PlayerState.energy = 10
	GameClock.end_day()
	await _frames(2)
	_expect(PlayerState.money == money0 + 35, "다음 날 아침 출하 수입 35G (%d → %d)" % [money0, PlayerState.money])
	_expect(PlayerState.energy == PlayerState.max_energy, "잠을 자면 기력이 다 찬다")

	# 잔해 치우기
	var stone_cell := Vector2i(10, 8)
	_grid.from_dict({"cells": {}, "debris": {"10,8": "stone"}})
	_teleport(Vector2i(9, 8), Vector3.RIGHT)
	Inventory.select(3)  # 곡괭이
	await _use()
	_expect(_grid.debris_at(stone_cell) == &"" and Inventory.count_of(&"stone") == 1, "곡괭이로 돌을 깨서 돌 1개를 얻었다")


func _test_save_load() -> void:
	var cell := Vector2i(3, 3)
	_grid.do_tool_action(&"till", cell)
	_grid.plant(cell, &"carrot")
	SaveGame.save()
	var day := GameClock.day
	var seeds := Inventory.count_of(&"turnip_seeds")
	_grid.from_dict({})
	Inventory.reset()
	GameClock.day = 99
	SaveGame.load_slot()
	_expect(GameClock.day == day, "저장한 날짜를 불러옴 (%d)" % GameClock.day)
	_expect(_grid.has_crop(cell) and _grid.state(cell)["crop"] == &"carrot", "심은 작물을 불러옴")
	_expect(Inventory.count_of(&"turnip_seeds") == seeds, "가방 내용을 불러옴 (씨앗 %d)" % seeds)


func _test_clock() -> void:
	# 불러오기는 그날 아침으로 돌아가므로(게임에서는 농장 씬이 바로 하루를 시작한다) 여기서도 시작한다.
	GameClock.start_day()
	var t0 := GameClock.minutes
	GameClock.game_minutes_per_second = 600.0
	await _seconds(0.2)
	_expect(GameClock.minutes - t0 >= 10, "시간이 흐름 (%d분)" % (GameClock.minutes - t0))
	var day0 := GameClock.day
	GameClock.minutes = GameClock.DAY_END_MINUTES - 1
	await _seconds(0.2)
	GameClock.game_minutes_per_second = GameClock.default_speed()
	_expect(GameClock.day == day0 + 1, "26:00에 다음 날로 넘어감 (%d → %d)" % [day0, GameClock.day])
	# 하루 길이 설정: 기본은 보통(10분), 길게 14분·짧게 7분이고 바로 적용된다.
	var had: Variant = Settings.read("day_length", null)
	_expect(is_equal_approx(GameClock.day_minutes("long"), 14.0) and roundi(GameClock.day_minutes("normal")) == 10 and roundi(GameClock.day_minutes("short")) == 7, "하루 길이 14·10·7분")
	GameClock.set_day_length("long")
	_expect(is_equal_approx(GameClock.game_minutes_per_second, 1.0 / Balance.data.seconds_per_game_minute), "길게면 게임 1분 = 0.7초")
	GameClock.set_day_length("normal")
	_expect(is_equal_approx(GameClock.game_minutes_per_second, 1.4 / Balance.data.seconds_per_game_minute), "보통이면 1.4배 빠르다")
	if had != null:
		GameClock.set_day_length(str(had))
	_expect(PlayerState.energy == PlayerState.max_energy / 2, "쓰러지면 기력이 절반만 찬다 (%d)" % PlayerState.energy)
	_expect(SaveGame.has_save(0), "하루가 끝나면 자동 저장됨")


# ---------------------------------------------------------------- M3: 마을과 계절

func _test_town() -> void:
	var cell := Vector2i(12, 10)
	_clear(cell)
	_grid.do_tool_action(&"till", cell)
	_grid.plant(cell, &"garlic")
	GameClock.minutes = 10 * 60
	await World.travel(&"town", &"from_farm")
	await _frames(3)
	var town := World.current_scene()
	_expect(World.location == &"town" and town.name == "Town", "농장 → 마을로 이동 (%s)" % World.location)
	_player = town.get_node("Player")
	var spawn: Node3D = town.get_node("Spawns/from_farm")
	_expect(_player.global_position.distance_to(spawn.global_position) < 0.3, "마을 입구 출발점에 섰다")
	_expect(town.get_node("Npcs").get_child_count() == Relationships.npcs.size(), "마을 사람 %d명 (%d)" % [Relationships.npcs.size(), town.get_node("Npcs").get_child_count()])

	var mira: Npc = town.get_node("Npcs/mira")
	var sol: Npc = town.get_node("Npcs/sol")
	_expect(mira.visible and mira.is_at_counter(), "10시에 미라가 계산대에 있다")
	_expect(sol.visible, "10시에 솔이 밖에 나와 있다")
	var seeds_on := func(day: int) -> int:
		return ItemDB.shop_items(GameClock.season, day).filter(func(it: ItemData) -> bool: return it.kind == ItemData.Kind.SEED).size()
	_expect(seeds_on.call(10) == 5, "봄 10일 가게에서 씨앗 5종 (%d)" % seeds_on.call(10))
	_expect(seeds_on.call(13) == 6, "딸기 씨앗은 13일에 들어온다")
	_expect(seeds_on.call(14) == 5, "딸기 씨앗은 13일 하루만 판다")
	_expect(ItemDB.shop_items(GameClock.season, 10).any(func(it: ItemData) -> bool: return it.id == &"wood")
		and ItemDB.shop_items(GameClock.season, 10).any(func(it: ItemData) -> bool: return it.id == &"stone"), "가게에서 나무와 돌도 판다")

	var dialogs: Node = town.get_tree().get_first_node_in_group(&"dialogs")
	# 대화: 처음 만나면 소개 대사, 호감도 +20
	sol.interact(_player)
	await _frames(2)
	_expect(dialogs.is_open() and get_tree().paused, "대화창이 열리고 게임이 멈춘다")
	_expect(Relationships.points_of(&"sol") == 20 and Relationships.has_met(&"sol"), "처음 대화로 호감도 20 (%d)" % Relationships.points_of(&"sol"))
	await _close_dialog(dialogs)
	_expect(not get_tree().paused, "대화창을 닫으면 게임이 다시 흐른다")
	sol.interact(_player)
	await _frames(2)
	await _close_dialog(dialogs)
	_expect(Relationships.points_of(&"sol") == 20, "같은 날 두 번째 대화는 호감도가 오르지 않는다")

	# 선물: 마늘은 솔이 아주 좋아한다(+80). 하루 한 번만.
	Inventory.add_item(&"garlic", 2)
	_select(&"garlic")
	_expect(sol.get_prompt(_player) == tr("선물하기"), "선물할 수 있는 물건을 들면 안내가 '선물하기'")
	sol.interact(_player)
	await _frames(2)
	await _close_dialog(dialogs)
	_expect(Relationships.points_of(&"sol") == 100 and Inventory.count_of(&"garlic") == 1, "좋아하는 선물로 호감도 +80 (%d)" % Relationships.points_of(&"sol"))
	sol.interact(_player)
	await _frames(2)
	await _close_dialog(dialogs)
	_expect(Relationships.points_of(&"sol") == 100 and Inventory.count_of(&"garlic") == 1, "선물은 하루 한 번만 받는다")
	_expect(Relationships.hearts(&"sol") == 0 and is_equal_approx(Relationships.hearts_f(&"sol"), 0.4), "하트 1칸 = 250점")

	# 미라는 계산대에서 고르기 창을 띄운다.
	mira.interact(_player)
	await _frames(2)
	_expect(dialogs.is_open(), "계산대의 미라에게 말을 걸면 고르기 창")
	dialogs.emit_signal(&"_chosen", 1)  # 이야기하기
	await _frames(2)
	await _close_dialog(dialogs)
	_expect(Relationships.points_of(&"mira") == 20, "미라와 이야기해서 호감도 20")

	# 저녁 7시가 지나면 미라는 가게 안으로 들어간다.
	GameClock.minutes = 21 * 60 + 30
	mira._plan_day()
	_expect(not mira.visible, "밤에는 집(가게) 안에 들어가 보이지 않는다")
	GameClock.minutes = 10 * 60

	await World.travel(&"farm", &"from_town")
	await _frames(3)
	_refresh_refs()
	_expect(World.location == &"farm", "마을 → 농장으로 돌아왔다")
	_expect(_grid.has_crop(cell) and _grid.state(cell)["crop"] == &"garlic", "마을에 다녀와도 밭이 그대로다")
	var from_town: Node3D = _farm.get_node("Spawns/from_town")
	_expect(_player.global_position.distance_to(from_town.global_position) < 0.3, "농장 남쪽 길 출발점에 섰다")


func _test_pass_out_in_town() -> void:
	await World.travel(&"town", &"from_farm")
	await _frames(3)
	var day0 := GameClock.day
	SaveGame.save()
	PlayerState.money = 2000
	GameClock.end_day(true)
	for i in 120:
		if World.location == &"farm" and GameClock.running:
			break
		await get_tree().process_frame
	await _frames(3)
	_refresh_refs()
	_expect(World.location == &"farm" and GameClock.day == day0 + 1, "마을에서 쓰러지면 다음 날 농장에서 깬다")
	var wake: Node3D = _farm.get_node("Spawns/wake")
	_expect(_player.global_position.distance_to(wake.global_position) < 0.3, "집 앞에서 아침을 맞는다")
	_expect(PlayerState.energy == PlayerState.max_energy / 2, "쓰러진 다음 날 기력은 절반")
	_expect(PlayerState.money == 1800, "쓰러지면 가진 돈의 10%%를 잃는다 (2000 → %d)" % PlayerState.money)


func _test_rain() -> void:
	var cell := Vector2i(13, 10)
	_clear(cell)
	_grid.do_tool_action(&"till", cell)
	_grid.plant(cell, &"turnip")
	World.forced_weather = World.RAIN
	GameClock.end_day()
	await _frames(2)
	_expect(World.is_raining(), "비 오는 날")
	_expect(_grid.state(cell)["watered"], "비 오는 아침에는 밭이 저절로 젖는다")
	var fresh := Vector2i(14, 10)
	_clear(fresh)
	_grid.do_tool_action(&"till", fresh)
	_expect(_grid.state(fresh)["watered"], "비 오는 날 간 땅은 바로 젖는다")
	World.forced_weather = World.SUNNY
	GameClock.end_day()
	await _frames(2)
	_expect(not World.is_raining() and not _grid.state(cell)["watered"], "맑은 날은 다시 직접 물을 줘야 한다")


## 딸기를 심고 봄이 끝날 때까지 날마다 물을 주며 거둔다. 여름 첫날 봄 작물은 시든다.
func _test_spring_to_summer() -> void:
	# 봄 1일부터 다시 시작한다.
	GameClock.day = 1
	GameClock.season = GameClock.Season.SPRING
	var cell := Vector2i(4, 8)
	_clear(cell)
	_grid.do_tool_action(&"till", cell)
	_grid.plant(cell, &"strawberry")
	var harvests := 0
	var days := 0
	while GameClock.season == GameClock.Season.SPRING and days < 40:
		if _grid.harvestable(cell):
			if not _grid.harvest(cell).is_empty():
				harvests += 1
		_grid.water(cell)
		GameClock.end_day()
		await _frames(1)
		days += 1
	_expect(days == 28, "봄 28일을 끝까지 넘겼다 (%d일)" % days)
	_expect(GameClock.season == GameClock.Season.SUMMER and GameClock.day == 1, "여름 1일이 됐다 (%s)" % GameClock.format_date())
	# 1일에 심은 딸기: 8일에 다 자라고 4일마다 다시 열림 → 봄 안에 5번
	_expect(harvests == 5, "딸기는 다시 열려 봄 동안 5번 거둔다 (%d)" % harvests)
	_expect(_grid.is_dead(cell), "계절이 바뀌면 봄 작물은 시든다")
	_expect(not _grid.harvestable(cell), "시든 작물은 거둘 수 없다")
	_expect(_grid.tool_action(ItemData.Tool.HOE, cell) == &"clear_dead", "시든 작물은 괭이로 치울 수 있다")
	_grid.do_tool_action(&"clear_dead", cell)
	_expect(_grid.is_tilled(cell) and not _grid.has_crop(cell), "치운 칸은 갈린 흙으로 남는다")
	_expect(not _grid.can_plant(cell, &"turnip"), "여름에는 봄 씨앗을 심을 수 없다")
	var with_crop := 0
	for c: Vector2i in _grid.cells:
		if _grid.has_crop(c):
			with_crop += 1
	await _frames(2)
	_expect(_grid.crop_instance_count() == with_crop, "작물 모습 묶음이 밭과 맞다 (%d/%d)" % [_grid.crop_instance_count(), with_crop])
	var summer_seeds := ItemDB.shop_items(GameClock.season).filter(func(i: ItemData) -> bool: return i.kind == ItemData.Kind.SEED)
	_expect(summer_seeds.all(func(i: ItemData) -> bool: return ItemDB.crop(i.crop_id).seasons.has(GameClock.Season.SUMMER)), "여름 가게에는 봄 씨앗이 없다")
	_expect(summer_seeds.size() >= 3, "여름 가게에 여름 씨앗이 있다 (%d종)" % summer_seeds.size())
	_expect(_grid.can_plant(cell, &"tomato"), "여름에는 여름 씨앗(토마토)을 심을 수 있다")


## 선물은 하루 1번·주 2번, 주를 꽉 채우면 다음 주 보너스, 말을 안 걸면 조금씩 준다(기준 게임과 같은 규칙).
func _test_gift_rules() -> void:
	Relationships.reset()
	GameClock.year = 1
	GameClock.season = GameClock.Season.SPRING
	GameClock.day = 1
	Relationships._start_of_day()
	_expect(Relationships.gift(&"sol", &"garlic") == &"loved" and Relationships.points_of(&"sol") == 80, "아주 좋아하는 선물 +80")
	_expect(Relationships.gift(&"sol", &"garlic") == &"", "같은 날 두 번째 선물은 받지 않는다")
	GameClock.day = 2
	Relationships._start_of_day()
	_expect(Relationships.gift(&"sol", &"potato") == &"liked" and Relationships.points_of(&"sol") == 125, "다음 날 좋아하는 선물 +45")
	GameClock.day = 3
	Relationships._start_of_day()
	_expect(not Relationships.can_gift(&"sol"), "한 주에 선물은 2번까지")
	Relationships._end_of_day()
	_expect(Relationships.points_of(&"sol") == 123, "말을 안 건 날은 호감도 -2 (%d)" % Relationships.points_of(&"sol"))
	GameClock.day = 8
	Relationships._start_of_day()
	_expect(Relationships.can_gift(&"sol") and Relationships.points_of(&"sol") == 133, "새 주: 다시 선물할 수 있고 지난주 선물 보너스 +10 (%d)" % Relationships.points_of(&"sol"))


# ---------------------------------------------------------------- 도우미

func _refresh_refs() -> void:
	_farm = World.current_scene()
	_player = _farm.get_node("Player")
	_grid = _farm.get_node_or_null("FarmGrid")


func _clear(cell: Vector2i) -> void:
	if _grid.debris_at(cell) != &"":
		_grid.do_tool_action(&"clear", cell)
	if _grid.is_tilled(cell):
		_grid.cells.erase(cell)


func _select(id: StringName) -> void:
	for i in Inventory.SIZE:
		if Inventory.item_at(i) and Inventory.item_at(i).id == id:
			Inventory.selected = i
			return


func _close_dialog(dialogs: Node) -> void:
	# 글자가 다 나오게 한 번, 닫게 한 번
	for i in 2:
		if dialogs.is_open() and dialogs.get("_talk_label") != null:
			dialogs.call("_advance")
		await _frames(2)
	await _frames(2)

func _teleport(cell: Vector2i, facing: Vector3) -> void:
	_player.global_position = Player.cell_center(cell)
	_player.velocity = Vector3.ZERO
	_player.facing = facing
	_player._update_facing_cell(true)
	_player._update_target()


func _use() -> void:
	_player.use_tool()
	await _idle()


## 플레이어 동작(괭이질·수확 등)이 끝날 때까지 기다린다.
func _idle() -> void:
	await _frames(2)
	while _player.is_busy():
		await get_tree().process_frame
	await _frames(2)


func _delete_save() -> void:
	var path := SaveGame.SLOT_PATH % 0
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)


func _finish() -> void:
	if _failures.is_empty():
		print("스모크 테스트 통과")
		get_tree().quit(0)
	else:
		print("스모크 테스트 실패: %d건" % _failures.size())
		get_tree().quit(1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout
