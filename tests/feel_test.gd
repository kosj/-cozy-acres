extends Node
## 손맛 검사: 누른 채로 이어서 일하기, 미리 누르기, 헛손질한 까닭 알려 주기, 알림 쌓기.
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
	await _why_nothing_happens()
	await _slip_past_stone()
	await _tap_the_talk()
	await _talk_ends()
	await _same_key_closes()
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
## 다른 도구가 필요한 칸·물을 줄 수 없는 칸에서는 왜 안 되는지 말해 준다(여러 번 눌러도 잔소리하지 않는다).
func _why_nothing_happens() -> void:
	var row := _grid.area.position.y + 10
	var x := _grid.area.position.x + 4
	var said: Array[String] = []
	var listen := func(text: String) -> void: said.append(text)
	EventBus.toast.connect(listen)
	Hints.reset()
	Hints.shown[&"forage_near"] = true  # 산나물 도움말이 끼어들지 않게
	PlayerState.energy = PlayerState.max_energy
	PlayerState.refill_water()
	_grid._add_debris(Vector2i(x + 1, row), &"twig")
	_select(&"hoe")
	_stand(Vector2i(x, row), Vector3.RIGHT)
	for i in 3:
		await _tap(&"use_tool")
		await _idle()
	_expect(said.size() == 1 and said[0].contains("번 칸 도끼"), "괭이로 나뭇가지를 치면 도끼가 든 칸을 한 번 알려 준다 (%s)" % [said])
	said.clear()
	_select(&"watering_can")
	_stand(Vector2i(x, row + 1), Vector3.RIGHT)
	await _tap(&"use_tool")
	await _idle()
	_expect(said.size() == 1 and said[0].contains("괭이로 간 땅"), "갈지 않은 땅에 물을 주면 알려 준다 (%s)" % [said])
	said.clear()
	_grid.do_tool_action(&"till", Vector2i(x + 1, row + 1))
	await _tap(&"use_tool")
	await _idle()
	await _tap(&"use_tool")
	await _idle()
	_expect(said.size() == 1 and said[0].contains("촉촉"), "젖은 땅에 또 물을 주면 알려 준다 (%s)" % [said])
	EventBus.toast.disconnect(listen)


## 돌에 비스듬히 닿으면 스틱을 민 채로 돌아서 지나간다(모서리에 붙어 멈추지 않는다).
func _slip_past_stone() -> void:
	var c := Vector2i(_grid.area.position.x + 8, _grid.area.position.y + 6)
	var stuck: Array[String] = []
	for spec: Vector2 in [Vector2(-0.5, 0.32), Vector2(-0.4, 0.32), Vector2(-0.25, 0.0), Vector2(0.4, 0.0)]:
		_grid.debris.clear()
		for n: Node in _grid._debris_nodes.values():
			n.queue_free()
		_grid._debris_nodes.clear()
		_grid._add_debris(c, &"stone")
		_stand(c + Vector2i(0, -1), Vector3.BACK)
		_player.global_position.x += spec.x
		await _frames(2)
		Input.action_press(&"move_down", 0.95)
		if spec.y > 0.0:
			Input.action_press(&"move_right", spec.y)
		await _wait(2.0)
		Input.action_release(&"move_down")
		Input.action_release(&"move_right")
		var gone := _player.global_position.z - Player.cell_center(c).z
		if gone < 0.5:
			stuck.append("옆 %.2f 기울기 %.2f → %.2f" % [spec.x, spec.y, gone])
	_expect(stuck.is_empty(), "돌에 비스듬히 닿으면 돌아서 지나간다 (멈춘 곳 %s)" % [stuck])


## 대화창은 창 한가운데·얼굴 그림을 눌러도 넘어간다(첫 번째는 글을 다 보여 주고, 두 번째에 닫는다).
func _tap_the_talk() -> void:
	var dialogs := get_tree().get_first_node_in_group(&"dialogs") as Control
	for spot: String in ["글", "얼굴"]:
		dialogs.call("show_dialogue", Relationships.npc(&"mira"), "어서 와요! 오늘은 날씨가 참 좋네요. 밭일하기 딱 좋은 날이에요.")
		await _frames(4)
		var panel := (dialogs.get("_talk_label") as Control).get_parent().get_parent() as Control
		var at := panel.get_global_rect().get_center()
		if spot == "얼굴":
			at = panel.get_global_rect().position + Vector2(60, -30)
		var taps := 0
		while dialogs.call("is_open") and taps < 5:
			for down: bool in [true, false]:
				var e := InputEventMouseButton.new()
				e.button_index = MOUSE_BUTTON_LEFT
				e.pressed = down
				e.position = at
				e.global_position = at
				get_viewport().push_input(e, true)
			taps += 1
			await _frames(3)
		_expect(taps == 2 and not dialogs.call("is_open"), "대화창의 %s 자리를 눌러도 넘어간다 (%d번)" % [spot, taps])
		if dialogs.call("is_open"):
			dialogs.emit_signal("_closed", false)
			await _frames(2)


## 말을 건 단추(E 키, 터치 "행동" 단추)로 대화를 넘겨 닫으면 거기서 끝난다. 같은 누름이 바로 또 말을 걸지 않는다.
func _talk_ends() -> void:
	var npc := _Neighbor.new()
	_farm.add_child(npc)
	var spot := Vector2i(_grid.area.position.x + 4, _grid.area.position.y + 4)
	_grid.debris.clear()
	_stand(spot, Vector3.RIGHT)
	npc.global_position = _player.global_position + Vector3(0.9, 0, 0)
	var dialogs := get_tree().get_first_node_in_group(&"dialogs") as Control
	var touch := _farm.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return "_button_fingers" in c)[0] as Control
	for by: String in ["키보드", "터치 단추"]:
		npc.talks = 0
		Platform.is_touch = by != "키보드"
		EventBus.input_mode_changed.emit(Platform.is_touch)
		await _wait(0.4)
		var presses := 0
		while presses < 8 and (presses == 0 or dialogs.call("is_open")):
			for down: bool in [true, false]:
				if by == "키보드":
					var k := InputEventKey.new()
					k.physical_keycode = KEY_E
					k.keycode = KEY_E
					k.pressed = down
					Input.parse_input_event(k)
				else:
					var t := InputEventScreenTouch.new()
					t.index = 0
					t.position = get_viewport().get_screen_transform() * (touch.get("_buttons")[1]["center"] as Vector2)
					t.pressed = down
					Input.parse_input_event(t)
				await _frames(2)
			presses += 1
			await _frames(4)
		_expect(npc.talks == 1 and presses == 3 and not dialogs.call("is_open"), "%s: 말 걸기·글 다 보기·닫기 세 번이면 대화가 끝난다 (%d번 눌러 %d번 대화)" % [by, presses, npc.talks])
		if dialogs.call("is_open"):
			dialogs.emit_signal("_closed", false)
			await _frames(2)
	npc.queue_free()


## 가방·일지·수첩은 연 키로 닫는다. 닫은 누름이 바로 또 열지 않는다.
func _same_key_closes() -> void:
	var dialogs := get_tree().get_first_node_in_group(&"dialogs") as Control
	for spec: Array in [["가방", &"bag"], ["일지", &"journal"], ["수첩", &"notebook"]]:
		await _wait(0.4)
		var seen: Array[bool] = []
		for i in 2:
			for down: bool in [true, false]:
				for e: InputEvent in InputMap.action_get_events(spec[1]):
					if e is InputEventKey:
						var k := e.duplicate() as InputEventKey
						k.pressed = down
						Input.parse_input_event(k)
						break
				await _frames(3)
			await _wait(0.3)
			seen.append(dialogs.call("is_open"))
		_expect(seen == [true, false], "%s 키: 한 번 누르면 열리고 또 누르면 닫힌다 (%s)" % [spec[0], seen])
		if dialogs.call("is_open"):
			dialogs.emit_signal("_closed", false)
			dialogs.emit_signal("_menu_closed", null)
			await _frames(2)


class _Neighbor extends Interactable:
	var talks := 0
	func _init() -> void:
		prompt = "대화"
	func interact(_who: Node3D) -> void:
		talks += 1
		var dialogs := get_tree().get_first_node_in_group(&"dialogs")
		dialogs.call("show_dialogue", Relationships.npc(&"mira"), "어서 와요! 오늘은 날씨가 참 좋네요. 밭일하기 딱 좋은 날이에요.")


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
