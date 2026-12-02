extends Node
## 헤드리스 스모크 테스트. CI와 로컬에서 실행한다.
##   godot --headless --path . res://tests/smoke_test.tscn
## 농장 씬을 띄워 이동·바라보는 타일·시간 흐름·하루 종료 저장을 확인하고, 실패하면 종료 코드 1로 끝난다.

var _failures: Array[String] = []


func _ready() -> void:
	# 테스트가 실제 저장 파일을 건드리지 않도록 슬롯을 비운다.
	var save_path := SaveGame.SLOT_PATH % 0
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))

	var farm: Node3D = load("res://scenes/farm.tscn").instantiate()
	add_child(farm)
	await _frames(5)
	var player: Player = farm.get_node("Player")

	# 1. 이동: 오른쪽 입력 1초 → x가 늘어나야 한다
	var start := player.global_position
	Input.action_press(&"move_right")
	await _seconds(1.0)
	Input.action_release(&"move_right")
	_expect(player.global_position.x - start.x > 2.0, "오른쪽 입력 1초에 2m 이상 이동 (실제 %.2fm)" % (player.global_position.x - start.x))
	_expect(absf(player.global_position.y) < 0.05, "땅 위에 서 있음 (y=%.3f)" % player.global_position.y)

	# 2. 바라보는 타일: 오른쪽을 보면 앞 칸 x가 플레이어 칸보다 크다
	var player_cell_x := floori(player.global_position.x)
	_expect(player.facing_cell.x >= player_cell_x, "오른쪽을 볼 때 앞 칸이 오른쪽 (%s)" % player.facing_cell)

	# 3. 시간: 빨리 감아서 10분 이상 흐르는지
	var t0 := GameClock.minutes
	GameClock.game_minutes_per_second = 600.0
	await _seconds(0.2)
	_expect(GameClock.minutes - t0 >= 10, "시간이 흐름 (%d분)" % (GameClock.minutes - t0))

	# 4. 하루 종료 → 다음 날 + 자동 저장
	var day0 := GameClock.day
	GameClock.minutes = GameClock.DAY_END_MINUTES - 1
	await _seconds(0.2)
	GameClock.game_minutes_per_second = 1.0
	_expect(GameClock.day == day0 + 1, "26:00에 다음 날로 넘어감 (%d → %d)" % [day0, GameClock.day])
	_expect(SaveGame.has_save(0), "하루가 끝나면 자동 저장됨")

	# 5. 불러오기: 날짜가 복원되는지
	GameClock.day = 99
	SaveGame.load_slot(0)
	_expect(GameClock.day == day0 + 1, "저장한 날짜를 불러옴 (%d)" % GameClock.day)

	# 6. 품질 프리셋 적용
	Quality.apply(Quality.Preset.LOW)
	_expect(is_equal_approx(get_viewport().scaling_3d_scale, 0.7), "LOW 프리셋에서 3D 해상도 0.7배")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	_finish()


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
