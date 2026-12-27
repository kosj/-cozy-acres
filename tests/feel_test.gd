extends Node
## 손맛 검사: 누른 채로 이어서 일하기, 미리 누르기, 알림 쌓기.
##   godot --headless --path . res://tests/feel_test.tscn
## 입력 액션을 실제로 눌러서 본다(버튼·키·패드가 모두 같은 액션을 누른다).

var _failures: PackedStringArray = []
var _farm: Node3D
var _player: Player
var _grid: FarmGrid


func _ready() -> void:
	Locale.set_language("ko", false)
	SaveGame.delete_slot()
	Inventory.reset()
	PlayerState.reset()
	Relationships.reset()
	World.forced_weather = World.SUNNY
	World.weather = World.SUNNY
	Platform.is_touch = true  # 마우스 위치가 대상 칸 고르기에 끼어들지 않게 한다
	Quality.auto_adjust = false
	_farm = load("res://scenes/farm.tscn").instantiate()
	add_child(_farm)
	await _frames(5)
	_player = _farm.get_node("Player")
	_grid = _farm.get_node("FarmGrid")
	_grid.debris.clear()
	_grid.cells.clear()

	await _hold_to_till()
	await _hold_same_work_only()
	await _hold_to_harvest()
	await _hold_stops_when_tired()
	await _press_ahead()
	await _toasts()

	SaveGame.delete_slot()
	print("손맛 검사 통과" if _failures.is_empty() else "손맛 검사 실패: %d건" % _failures.size())
	get_tree().quit(0 if _failures.is_empty() else 1)


## 괭이를 누른 채 걸으면 지나는 칸을 차례로 간다.
func _hold_to_till() -> void:
	var row := _grid.area.position.y + 5
	var x0 := _grid.area.position.x + 1
	_select(&"hoe")
	_stand(Vector2i(x0, row), Vector3.RIGHT)
	Input.action_press(&"use_tool")
	Input.action_press(&"move_right")
	await _wait(5.0)
	Input.action_release(&"move_right")
	Input.action_release(&"use_tool")
	await _idle()
	var n := 0
	while _grid.is_tilled(Vector2i(x0 + 1 + n, row)):
		n += 1
	_expect(n >= 4, "괭이를 누른 채 걸으면 이어서 간다 (5초에 %d칸)" % n)
	var before := _grid.cells.size()
	Input.action_press(&"move_right")
	await _wait(0.8)
	Input.action_release(&"move_right")
	await _idle()
	_expect(_grid.cells.size() == before, "단추를 떼면 걸어도 갈지 않는다")


## 돌을 캔 채로 누르고 있어도 옆의 갈아 둔 땅을 되돌리지 않는다.
func _hold_same_work_only() -> void:
	var row := _grid.area.position.y + 8
	var x := _grid.area.position.x + 2
	_grid._add_debris(Vector2i(x + 1, row), &"stone")
	_grid.do_tool_action(&"till", Vector2i(x + 2, row))
	_select(&"pickaxe")
	_stand(Vector2i(x, row), Vector3.RIGHT)
	Input.action_press(&"use_tool")
	await _wait(1.2)
	Input.action_press(&"move_right")
	await _wait(1.2)
	Input.action_release(&"move_right")
	Input.action_release(&"use_tool")
	await _idle()
	_expect(_grid.debris_at(Vector2i(x + 1, row)) == &"" and _grid.is_tilled(Vector2i(x + 2, row)), "돌을 캐던 손으로 갈아 둔 땅을 되돌리지 않는다")


## 행동 단추를 누르고 있으면 둘레의 다 자란 작물을 모두 거둔다.
func _hold_to_harvest() -> void:
	var me := _grid.area.position + Vector2i(6, 3)
	var ripe: Array[Vector2i] = [me + Vector2i(1, 0), me + Vector2i(1, 1), me + Vector2i(0, 1)]
	for c in ripe:
		_grid.cells[c] = {"tilled": true, "watered": false, "crop": &"turnip", "age": 99, "dead": false}
		_grid._changed(c)
	if not _grid.harvestable(ripe[0]):
		var id: StringName = ItemDB.crops.keys()[0]
		for c in ripe:
			_grid.cells[c]["crop"] = id
			_grid._changed(c)
	_stand(me, Vector3.RIGHT)
	Input.action_press(&"interact")
	await _wait(4.5)
	Input.action_release(&"interact")
	await _idle()
	var left := ripe.filter(func(c: Vector2i) -> bool: return _grid.harvestable(c)).size()
	_expect(left == 0, "행동 단추를 누르고 있으면 둘레 작물을 이어서 거둔다 (남은 %d)" % left)


## 기력이 떨어지면 멈추고, 같은 알림을 거듭 띄우지 않는다.
func _hold_stops_when_tired() -> void:
	var row := _grid.area.position.y + 10
	var x0 := _grid.area.position.x + 1
	PlayerState.energy = Balance.data.tool_energy
	var tired := [0]
	var count := func(t: String) -> void:
		if t == tr("너무 지쳤어요. 오늘은 쉬세요"):
			tired[0] += 1
	EventBus.toast.connect(count)
	_select(&"hoe")
	_stand(Vector2i(x0, row), Vector3.RIGHT)
	Input.action_press(&"use_tool")
	Input.action_press(&"move_right")
	await _wait(3.0)
	Input.action_release(&"move_right")
	Input.action_release(&"use_tool")
	EventBus.toast.disconnect(count)
	_expect(tired[0] == 1, "기력이 떨어지면 한 번만 알리고 멈춘다 (%d번)" % tired[0])
	PlayerState.energy = PlayerState.max_energy


## 동작이 끝나기 조금 전에 누른 것도 씹히지 않는다. 막 시작했을 때 누른 것은 버린다.
func _press_ahead() -> void:
	var row := _grid.area.position.y + 1
	var x := _grid.area.position.x + 3
	_select(&"hoe")
	_stand(Vector2i(x, row), Vector3.RIGHT)
	await _tap(&"use_tool")
	while _player._busy > Player.BUFFER_SECONDS * 0.5:
		await get_tree().process_frame
	_player.facing = Vector3.LEFT
	_player._update_facing_cell(true)
	await _tap(&"use_tool")
	await _idle()
	_expect(_grid.is_tilled(Vector2i(x + 1, row)) and _grid.is_tilled(Vector2i(x - 1, row)), "동작이 끝나기 조금 전에 누른 것도 이어서 한다 (%s → %s, 갈린 칸 %s)" % [Vector2i(x, row), _player.target_cell, _grid.cells.keys()])


## 알림이 겹치면 쌓이고, 같은 글은 한 장만, 일력과 버튼 줄을 가리지 않는다.
func _toasts() -> void:
	var hud := _farm.find_child("Hud", true, false) as Control
	if hud == null:
		for n in find_children("*", "Control", true, false):
			if "_toast" in n:
				hud = n
	var stack: ToastStack = hud.get("_toast")
	EventBus.toast.emit("")
	EventBus.toast.emit("하나")
	EventBus.toast.emit("둘")
	EventBus.toast.emit("둘")
	_expect(stack.texts() == PackedStringArray(["하나", "둘"]), "알림이 겹치면 쌓이고 같은 글은 한 장만 (%s)" % ", ".join(stack.texts()))
	EventBus.toast.emit("셋")
	EventBus.toast.emit("넷")
	_expect(stack.texts() == PackedStringArray(["둘", "셋", "넷"]), "세 장을 넘으면 오래된 것부터 걷는다")
	EventBus.toast.emit("")
	EventBus.toast.emit(tr("물뿌리개가 비었어요. 바닥 화살표를 따라 광장 분수에 가서 채우세요") + " " + tr("물뿌리개가 비었어요. 연못 가에 서서 물뿌리개를 쓰면 채워져요"))
	await _frames(3)
	var cal: Control = hud.get("_calendar")
	var pause: Control = hud.get("_pause")
	_expect(not stack.get_global_rect().intersects(cal.get_global_rect()) and not stack.get_global_rect().intersects(pause.get_global_rect()),
		"긴 알림은 줄을 바꿔 일력과 버튼을 가리지 않는다 (%s)" % stack.get_global_rect())
	await _wait(ToastStack.MAX_SECONDS + 0.3)
	_expect(not stack.is_showing(), "알림은 시간이 지나면 사라진다")


# ---------------------------------------------------------------- 도우미

func _select(id: StringName) -> void:
	for i in Inventory.HOTBAR_SIZE:
		var it := Inventory.item_at(i)
		if it and it.id == id:
			Inventory.select(i)
			return
	Inventory.add_item(id, 1)
	_select(id)


func _stand(cell: Vector2i, dir: Vector3) -> void:
	_player.global_position = Player.cell_center(cell)
	_player.velocity = Vector3.ZERO
	_player.face_direction(dir)
	_player._update_target()


## 짧게 눌렀다 뗀다.
func _tap(action: StringName) -> void:
	# 타이머가 끝난 직후(노드 처리 뒤)에 누르면 "방금 눌림"을 아무도 보지 못하고 지나간다. 다음 프레임 앞에서 누른다.
	await get_tree().process_frame
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)
	await _frames(1)


func _idle() -> void:
	await _frames(2)
	while _player.is_busy():
		await get_tree().process_frame
	await _frames(2)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _expect(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)
