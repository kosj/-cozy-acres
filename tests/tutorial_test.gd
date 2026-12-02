extends Node
## 튜토리얼("할 일" 카드) 검사. 헤드리스로 돌린다.
##   godot --headless --path . res://tests/tutorial_test.tscn
## 실제 농장·마을 씬에서 플레이어 동작으로 단계를 하나씩 해내며
## 단계가 넘어가는지, 장소를 옮기거나 저장·불러와도 이어지는지, 끄면 사라지는지 본다.

var _failures: Array[String] = []
var _farm: Node
var _player: Player
var _grid: FarmGrid


func _ready() -> void:
	# 원문(한국어) 글과 비교하므로 기기 언어와 상관없이 한국어로 돌린다.
	Locale.set_language("ko", false)
	_delete_save()
	Inventory.reset()
	PlayerState.reset()
	Relationships.reset()
	World.auto_continue = true
	World.forced_weather = World.SUNNY
	World.weather = World.SUNNY
	Platform.is_touch = true

	_farm = load("res://scenes/farm.tscn").instantiate()
	add_child(_farm)
	await _frames(5)
	_refresh_refs()
	_grid.from_dict({"cells": {}, "debris": {}})
	_grid.weeds_per_night = 0

	var t := _tut()
	_expect(t != null and t.visible, "새 게임에서 할 일 카드가 보인다")
	_expect(t.current_id() == &"till", "첫 단계는 밭 갈기 (%s)" % t.current_id())
	_expect(t.position.x >= 0 and t.position.y > 80, "카드는 주민 버튼 아래에 있다 (%s)" % t.position)

	# 1~3: 갈기 → 심기 → 물주기 (실제 플레이어 동작)
	var cell := Vector2i(6, 5)
	_stand_left_of(cell)
	Inventory.select(0)
	await _use()
	await _step_wait()
	_expect(t.current_id() == &"plant", "괭이질하면 다음 단계(심기) (%s)" % t.current_id())
	Inventory.select(4)
	await _use()
	await _step_wait()
	_expect(t.current_id() == &"water", "씨앗을 심으면 다음 단계(물주기) (%s)" % t.current_id())
	Inventory.select(1)
	await _use()
	await _step_wait()
	_expect(t.current_id() == &"plant_all", "물을 주면 다음 단계(모두 심기) (%s)" % t.current_id())
	_expect(t._body.text.contains("14"), "남은 씨앗 수를 보여 준다 (%s)" % t._body.text)

	# 4: 나머지 씨앗 14개 (빠르게 땅 API로 심고 가방에서 뺀다)
	for i in 14:
		var c := Vector2i(2 + i, 3)
		_grid.do_tool_action(&"till", c)
		_grid.plant(c, &"turnip")
		_grid.water(c)
	_grid.water(cell)
	Inventory.remove_at(_seed_slot(), 14)
	await _step_wait()
	_expect(t.current_id() == &"sleep", "씨앗을 다 심으면 잠자기 단계 (%s)" % t.current_id())

	# 5: 잠자기 → 2일
	GameClock.end_day()
	await _frames(3)
	await _step_wait()
	t = _tut()
	_expect(t.current_id() == &"go_town", "다음 날 아침에는 마을 가기 단계 (%s)" % t.current_id())

	# 저장·불러오기
	SaveGame.save()
	t.step = 0
	SaveGame.load_slot()
	_expect(_tut().current_id() == &"go_town", "저장한 단계를 불러온다 (%s)" % _tut().current_id())
	# 불러오기는 그날 아침으로 돌아가므로(게임에서는 농장이 바로 하루를 시작한다) 여기서도 시작한다.
	GameClock.start_day()
	await _step_wait()
	_expect(_tut().current_id() == &"go_town", "마을에 가기 전에는 마을 가기 단계 그대로 (%s)" % _tut().current_id())

	# 6: 마을 가기 (장소를 옮기면 HUD 가 새로 생겨도 이어진다)
	GameClock.minutes = 10 * 60
	await World.travel(&"town", &"from_farm")
	await _frames(3)
	await _step_wait()
	t = _tut()
	_expect(t != null and t.get_parent() != null and World.location == &"town", "마을에도 카드가 있다")
	_expect(t.current_id() == &"talk", "마을에 오면 인사하기 단계 (%s)" % t.current_id())

	# 7: 인사하기
	var town := World.current_scene()
	_player = town.get_node("Player")
	var dialogs: Node = get_tree().get_first_node_in_group(&"dialogs")
	var sol: Npc = town.get_node("Npcs/sol")
	sol.interact(_player)
	await _frames(2)
	await _close_dialog(dialogs)
	await _step_wait()
	_expect(t.current_id() == &"buy", "마을 사람과 이야기하면 씨앗 사기 단계 (%s)" % t.current_id())

	# 8: 씨앗 사기 (상점과 같은 길)
	dialogs.call("_buy", ItemDB.item(&"potato_seeds"), 1, func() -> void: pass)
	await _step_wait()
	_expect(t.current_id() == &"harvest", "씨앗을 사면 거두기 단계 (%s)" % t.current_id())

	# 농장으로 돌아와도 그대로
	await World.travel(&"farm", &"from_town")
	await _frames(3)
	_refresh_refs()
	t = _tut()
	_expect(t.current_id() == &"harvest", "농장으로 돌아와도 단계가 이어진다 (%s)" % t.current_id())

	# 9: 순무가 자랄 때까지 물을 주며 사흘 더
	for d in 3:
		_grid.water_all()
		GameClock.end_day()
		await _frames(3)
	_refresh_refs()
	_expect(_grid.harvestable(cell), "5일째 아침 순무가 다 자랐다 (%s)" % GameClock.format_date())
	_stand_left_of(cell)
	_player.interact()
	await _idle()
	await _step_wait()
	t = _tut()
	_expect(t.current_id() == &"ship", "거두면 출하 단계 (%s)" % t.current_id())

	# 10: 출하
	for i in Inventory.SIZE:
		var it := Inventory.item_at(i)
		if it and it.id == &"turnip":
			Inventory.selected = i
	_farm.get_node("Props/ShippingBin").interact(_player)
	await _step_wait()
	_expect(t.current_id() == &"settle", "출하하면 정산 보기 단계 (%s)" % t.current_id())

	# 11: 다음 날 아침 정산 → 끝
	GameClock.end_day()
	await _frames(3)
	await _step_wait()
	t = _tut()
	_expect(t.current_id() == &"done" and t.visible, "정산을 보면 '이제 자유롭게!' (%s)" % t.current_id())
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	t._on_gui_input(click)
	_expect(t.finished and not t.visible, "마지막 카드를 누르면 닫힌다")

	# 끄기
	t.finished = false
	t.step = 2
	t._refresh()
	_expect(t.visible, "다시 켠 상태로 되돌림")
	t.turn_off()
	_expect(not t.visible and not t.is_active(), "안내를 끄면 사라진다")
	await World.travel(&"town", &"from_farm")
	await _frames(3)
	_expect(not _tut().visible, "끈 안내는 장소를 옮겨도 꺼져 있다")
	await World.travel(&"farm", &"from_town")
	await _frames(3)

	# 튜토리얼 기록이 없는 옛 저장(7일 넘게 진행)은 끝난 것으로 본다
	SaveGame._pending.erase("tutorial")
	GameClock.day = 10
	var old := Tutorial.new()
	add_child(old)
	await _frames(2)
	_expect(old.finished and not old.visible, "기록 없는 옛 저장(10일째)은 안내를 띄우지 않는다")
	old.queue_free()

	_delete_save()
	if _failures.is_empty():
		print("튜토리얼 검사 통과")
	else:
		print("튜토리얼 검사 실패: %d건" % _failures.size())
	get_tree().quit(0 if _failures.is_empty() else 1)


# ---------------------------------------------------------------- 도우미

func _tut() -> Tutorial:
	for n in get_tree().get_nodes_in_group(&"tutorial"):
		if n.is_inside_tree() and not n.is_queued_for_deletion():
			return n as Tutorial
	return null


func _refresh_refs() -> void:
	_farm = World.current_scene()
	_player = _farm.get_node("Player")
	_grid = _farm.get_node_or_null("FarmGrid")


func _seed_slot() -> int:
	for i in Inventory.SIZE:
		var it := Inventory.item_at(i)
		if it and it.id == &"turnip_seeds":
			return i
	return -1


func _stand_left_of(cell: Vector2i) -> void:
	_player.global_position = Player.cell_center(cell - Vector2i(1, 0))
	_player.velocity = Vector3.ZERO
	_player.facing = Vector3.RIGHT
	_player._update_facing_cell(true)
	_player._update_target()


func _use() -> void:
	_player.use_tool()
	await _idle()


func _idle() -> void:
	await _frames(2)
	while _player.is_busy():
		await get_tree().process_frame
	await _frames(2)


## 체크 표시가 끝나고 다음 단계로 넘어갈 때까지 기다린다.
func _step_wait() -> void:
	await get_tree().create_timer(Tutorial.CHECK_SECONDS + 0.3, true, false, true).timeout
	await _frames(2)


func _close_dialog(dialogs: Node) -> void:
	for i in 2:
		if dialogs.is_open() and dialogs.get("_talk_label") != null:
			dialogs.call("_advance")
		await _frames(2)
	await _frames(2)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _delete_save() -> void:
	var path := SaveGame.SLOT_PATH % 0
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)
