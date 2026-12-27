extends Node
## 게임 흐름 검사: 새 게임 → 저장 → 첫 화면으로 → 이어 하기 → 새로 시작, 언어 바꾸고 장소 다시 그리기.
##   godot --headless --path . res://tests/flow_test.tscn

var _failures: PackedStringArray = []
var _checks := 0


func _ready() -> void:
	# 게임을 시작하면 지금 장면(current_scene)을 지우므로, 검사 노드는 장면에서 빼 둔다.
	await get_tree().process_frame
	get_tree().current_scene = null
	Locale.set_language("ko", false)
	Quality.auto_adjust = false
	SaveGame.delete_slot()

	World.new_game()
	await _frames(4)
	_expect(World.location == &"farm", "새 게임은 농장에서 시작한다")
	_expect(GameClock.day == 1 and GameClock.season == GameClock.Season.SPRING, "새 게임은 봄 1일")
	_expect(PlayerState.money == Balance.data.start_money, "새 게임 돈 %d G" % PlayerState.money)

	# 진행한 척: 돈을 늘리고 날짜를 넘긴 뒤 저장
	PlayerState.add_money(777)
	GameClock.day = 5
	SaveGame.save()
	var saved_money := PlayerState.money

	World.to_title()
	await _frames(3)
	_expect(get_tree().current_scene != null and get_tree().current_scene.scene_file_path == "res://scenes/boot.tscn", "첫 화면으로 돌아간다")
	_expect(PlayerState.money == Balance.data.start_money and GameClock.day == 1, "첫 화면으로 가면 진행 중이던 상태를 비운다")
	_expect(not get_tree().paused, "첫 화면에서는 게임이 멈춰 있지 않다")
	var clock := SaveGame.peek_clock()
	_expect(int(clock.get("day", 0)) == 5, "첫 화면이 저장 날짜를 읽는다 (%d일)" % int(clock.get("day", 0)))

	World.begin_game()
	await _frames(1)
	_expect(World.loading_shown(), "이어 하기: 장소를 읽는 동안 '불러오는 중' 카드가 뜬다")
	await _frames(3)
	_expect(PlayerState.money == saved_money and GameClock.day == 5, "이어 하기는 저장한 상태로 돌아온다 (%d G, %d일)" % [PlayerState.money, GameClock.day])

	await _saves()

	# 마을로 갈 때도 어두운 사이 카드가 뜨고, 다 밝아지면 사라진다
	for i in 120:
		if not World.loading_shown():
			break
		await _frames(1)
	_expect(not World.loading_shown(), "농장이 밝아지면 카드가 사라진다")
	World.travel(&"town", &"from_farm")
	var seen := false
	for i in 240:
		await _frames(1)
		seen = seen or World.loading_shown()
		if World.location == &"town" and not World.is_busy():
			break
	_expect(seen and World.location == &"town", "마을로 가는 동안 '불러오는 중' 카드가 뜬다")
	for i in 30:
		if not World.loading_shown():
			break
		await _frames(1)
	_expect(not World.loading_shown() and not get_tree().paused, "마을이 밝아지면 카드가 사라지고 게임이 이어진다")
	World.travel(&"farm", &"from_town")
	for i in 240:
		await _frames(1)
		if World.location == &"farm" and not World.is_busy():
			break

	# 언어를 바꾸고 장소를 다시 그려도 플레이어 자리는 그대로
	var player: Player = World.current_scene().get_node("Player")
	player.global_position = Vector3(6.5, 0.0, 9.5)
	Locale.set_language("en", false)
	await World.reload_location()
	await _frames(2)
	var again: Player = World.current_scene().get_node("Player")
	_expect(again != player and again.global_position.distance_to(Vector3(6.5, 0.0, 9.5)) < 0.05, "언어를 바꿔 장소를 다시 그려도 플레이어 자리는 그대로")
	_expect(not get_tree().paused and not World.is_busy(), "다시 그린 뒤 게임이 이어진다")
	Locale.set_language("ko", false)

	World.new_game()
	await _frames(4)
	_expect(not SaveGame.has_save(), "새 게임은 저장 파일을 지운다")
	_expect(PlayerState.money == Balance.data.start_money and GameClock.day == 1, "새 게임은 처음 상태")

	SaveGame.delete_slot()
	print("흐름 검사 %d개 중 실패 %d" % [_checks, _failures.size()])
	for f in _failures:
		print("  FAIL  ", f)
	print("흐름 검사 통과" if _failures.is_empty() else "흐름 검사 실패")
	get_tree().quit(0 if _failures.is_empty() else 1)


## 저장 안전: 하던 자리에서 잇기, 망가진 파일에서 되돌리기, 백업 파일 불러오기
func _saves() -> void:
	# 하던 자리: 오늘 쓴 돈·기력·시각·자리가 그대로다. 아침 일(day_started)은 다시 하지 않는다.
	await _bright()
	var player: Player = World.current_scene().get_node("Player")
	player.global_position = Vector3(7.0, 0.0, 10.0)
	player.face_direction(Vector3.LEFT)
	PlayerState.add_money(123)
	PlayerState.energy = 61
	PlayerState.noodle_day = GameClock.total_days()
	GameClock.minutes = 14 * 60 + 26
	var money := PlayerState.money
	World.to_title()
	await _frames(3)
	_expect(int(SaveGame.peek_clock().get("minutes", 0)) == 14 * 60 + 20, "첫 화면이 하던 시각을 읽는다")
	var mornings := [0]
	var count := func(_d: int) -> void: mornings[0] += 1
	EventBus.day_started.connect(count)
	World.begin_game()
	await _frames(6)
	await _bright()
	EventBus.day_started.disconnect(count)
	player = World.current_scene().get_node("Player")
	_expect(GameClock.day == 5 and GameClock.running and GameClock.minutes >= 14 * 60 + 20 and GameClock.minutes < 15 * 60, "이어 하면 하던 시각부터 (%s)" % GameClock.format_time())
	_expect(PlayerState.money == money and PlayerState.energy == 61 and PlayerState.noodle_day == GameClock.total_days(), "오늘 쓴 돈·기력·한 일이 그대로")
	_expect(player.global_position.distance_to(Vector3(7.0, 0.0, 10.0)) < 0.2 and player.facing.x < -0.9, "하던 자리와 방향에서 선다")
	_expect(mornings[0] == 0, "아침 일을 다시 하지 않는다")

	# 마을에서 껐으면 마을에서 잇고, 그사이 농장 상태도 그대로다.
	var grid: FarmGrid = World.current_scene().get_node("FarmGrid")
	var tilled := Vector2i(-1, -1)
	for y in range(grid.area.position.y, grid.area.end.y):
		for x in range(grid.area.position.x, grid.area.end.x):
			if tilled.x < 0 and grid.tool_action(ItemData.Tool.HOE, Vector2i(x, y)) == &"till":
				tilled = Vector2i(x, y)
	grid.do_tool_action(&"till", tilled)
	World.travel(&"town", &"from_farm")
	await _arrive(&"town")
	World.to_title()
	await _frames(3)
	World.begin_game()
	await _frames(6)
	await _bright()
	_expect(World.location == &"town" and GameClock.running, "마을에서 껐으면 마을에서 잇는다")
	World.travel(&"farm", &"from_town")
	await _arrive(&"farm")
	grid = World.current_scene().get_node("FarmGrid")
	_expect(grid.is_tilled(tilled), "마을에서 껐다 켜도 밭이 그대로")

	# 다음 아침 저장이 되면 하루 중간 저장은 사라지고, 앞 저장은 백업으로 남는다.
	_expect(FileAccess.file_exists(SaveGame.TODAY_PATH % 0), "장소를 옮기면 하던 자리를 남긴다")
	GameClock.day = 6
	SaveGame.save()
	GameClock.day = 7
	PlayerState.add_money(50)
	SaveGame.save()
	_expect(not FileAccess.file_exists(SaveGame.TODAY_PATH % 0), "아침 저장을 하면 하루 중간 저장을 지운다")
	_expect(int(SaveGame.peek_clock()["day"]) == 7 and not SaveGame.peek_clock().has("minutes"), "아침 저장이 가장 새 저장")

	# 저장 파일이 쓰다 만 것처럼 잘렸다: 앞날 저장으로 잇고, 망가진 파일은 따로 둔다.
	var good := FileAccess.get_file_as_string(SaveGame.SLOT_PATH % 0)
	_put(SaveGame.SLOT_PATH % 0, good.left(good.length() / 2))
	_expect(SaveGame.has_save() and int(SaveGame.peek_clock()["day"]) == 6, "파일이 망가지면 앞날 저장을 쓴다")
	_expect(SaveGame.load_slot() and SaveGame.recovered and GameClock.day == 6, "앞날 저장으로 이어진다")
	_expect(FileAccess.file_exists(SaveGame.BROKEN_PATH % 0), "망가진 파일은 지우지 않고 옮겨 둔다")
	# 앞날 저장까지 망가지면 새 게임인 척하지 않는다.
	_put(SaveGame.BACKUP_PATH % 0, "{")
	_expect(not SaveGame.has_save() and SaveGame.is_broken() and not SaveGame.load_slot(), "둘 다 망가지면 저장이 없는 것이 아니라 망가졌다고 안다")
	# 백업해 둔 파일로 되살린다. 다른 파일은 받지 않는다.
	_expect(not SaveGame.import_text("{\"systems\": 3}") and not SaveGame.import_text("안녕"), "저장이 아닌 파일은 받지 않는다")
	_expect(SaveGame.import_text(good) and int(SaveGame.peek_clock()["day"]) == 7 and not SaveGame.is_broken(), "백업 파일로 되살린다")
	SaveGame.load_slot()
	GameClock.running = true


func _put(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## 화면이 다 밝아질 때까지
func _bright() -> void:
	for i in 240:
		if not World.loading_shown() and not World.is_busy():
			break
		await _frames(1)
	await get_tree().create_timer(World.FADE_SECONDS + 0.1).timeout


func _arrive(where: StringName) -> void:
	for i in 480:
		await _frames(1)
		if World.location == where and not World.is_busy():
			break


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _expect(ok: bool, what: String) -> void:
	_checks += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failures.append(what)
