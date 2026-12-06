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


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _expect(ok: bool, what: String) -> void:
	_checks += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failures.append(what)
