extends Node
## 헤드리스 스모크 테스트. CI와 로컬에서 실행한다.
##   godot --headless --path . res://tests/smoke_test.tscn
## 농장 씬을 띄워 이동, 시간, 하루 농사 한 바퀴(갈기→심기→물주기→성장→수확→출하→정산), 저장·불러오기를 확인한다.
## 하나라도 실패하면 종료 코드 1로 끝난다.

var _failures: Array[String] = []
var _farm: Node3D
var _player: Player
var _grid: FarmGrid


func _ready() -> void:
	_delete_save()
	Inventory.reset()
	PlayerState.reset()
	Platform.is_touch = true  # 마우스 위치가 대상 칸 고르기에 끼어들지 않게 한다

	_farm = load("res://scenes/farm.tscn").instantiate()
	_farm.auto_continue = true
	add_child(_farm)
	await _frames(5)
	_player = _farm.get_node("Player")
	_grid = _farm.get_node("FarmGrid")

	await _test_movement()
	await _test_farming_loop()
	await _test_save_load()
	await _test_clock()

	Quality.apply(Quality.Preset.LOW)
	_expect(is_equal_approx(get_viewport().scaling_3d_scale, 0.7), "LOW 프리셋에서 3D 해상도 0.7배")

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
	_expect(PlayerState.energy == PlayerState.MAX_ENERGY, "잠을 자면 기력이 다 찬다")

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
	GameClock.game_minutes_per_second = 1.0
	_expect(GameClock.day == day0 + 1, "26:00에 다음 날로 넘어감 (%d → %d)" % [day0, GameClock.day])
	_expect(PlayerState.energy == PlayerState.MAX_ENERGY / 2, "쓰러지면 기력이 절반만 찬다 (%d)" % PlayerState.energy)
	_expect(SaveGame.has_save(0), "하루가 끝나면 자동 저장됨")


# ---------------------------------------------------------------- 도우미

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
