extends Node
## 게임패드 검사: 패드 입력만으로 걷고, 도구 칸을 넘기고, 메뉴·주민 수첩을 열고 닫는다.
##   godot --headless --path . res://tests/gamepad_test.tscn
## 진짜 패드 대신 Input.parse_input_event 로 InputEventJoypadButton/Motion 을 넣는다.

var _failures: PackedStringArray = []
var _checks := 0
var _farm: Node3D
var _player: Player
var _dialogs: Node


func _ready() -> void:
	Locale.set_language("ko", false)
	Inventory.reset()
	PlayerState.reset()
	World.forced_weather = World.SUNNY
	World.weather = World.SUNNY
	World.auto_continue = true
	World.intro_pending = true  # 첫 화면의 "새 게임"으로 시작한 것처럼
	_farm = load("res://scenes/farm.tscn").instantiate()
	add_child(_farm)
	await _frames(5)
	_player = _farm.get_node("Player")
	_dialogs = get_tree().get_first_node_in_group(&"dialogs")

	# 새 게임 첫 아침의 할아버지 편지: 패드 A 로 닫는다("다 읽었어요"에 초점)
	await _seconds(1.2)
	_expect(_dialogs.get("_open"), "새 게임이면 할아버지의 편지가 펼쳐진다")
	await _press(JOY_BUTTON_A)
	await _frames(3)
	_expect(not _dialogs.get("_open"), "패드 A 로 편지를 닫는다")

	# 왼쪽 스틱으로 걷기
	var start := _player.global_position
	_axis(JOY_AXIS_LEFT_X, 1.0)
	await _seconds(0.8)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	await _frames(2)
	_expect(_player.global_position.x - start.x > 1.2, "왼쪽 스틱으로 걷는다 (%.2fm)" % (_player.global_position.x - start.x))
	_expect(Platform.is_pad and not Platform.is_touch, "패드 입력이면 패드 모드가 된다")
	_expect(Platform.button_name(&"interact") == "A", "행동 안내가 패드 단추(A)로 바뀐다")

	# 도구 칸: RB 다음, LB 이전, 십자 오른쪽도 다음
	Inventory.select(2)
	await _press(JOY_BUTTON_RIGHT_SHOULDER)
	_expect(Inventory.selected == 3, "RB 로 다음 칸 (%d)" % Inventory.selected)
	await _press(JOY_BUTTON_LEFT_SHOULDER)
	await _press(JOY_BUTTON_LEFT_SHOULDER)
	_expect(Inventory.selected == 1, "LB 로 이전 칸 (%d)" % Inventory.selected)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	_expect(Inventory.selected == 2, "십자 오른쪽으로 다음 칸 (%d)" % Inventory.selected)

	# Start 로 메뉴, 십자 아래로 초점 이동, B 로 닫기
	await _press(JOY_BUTTON_START)
	_expect(_dialogs.call("is_open"), "Start 로 메뉴가 열린다")
	var first := get_viewport().gui_get_focus_owner()
	_expect(first != null, "메뉴를 열면 단추에 초점이 있다")
	await _press(JOY_BUTTON_DPAD_DOWN)
	var second := get_viewport().gui_get_focus_owner()
	_expect(second != null and second != first, "십자 아래로 초점이 옮겨 간다 (%s → %s)" % [first, second])
	await _press(JOY_BUTTON_B)
	await _frames(3)
	_expect(not _dialogs.call("is_open"), "B 로 메뉴를 닫는다")

	# Y 로 주민 수첩, B 로 닫기
	await _press(JOY_BUTTON_Y)
	await _frames(2)
	_expect(_dialogs.call("is_open"), "Y 로 주민 수첩이 열린다")
	await _press(JOY_BUTTON_B)
	await _frames(3)
	_expect(not _dialogs.call("is_open"), "B 로 주민 수첩을 닫는다")

	# 조작 안내가 패드 단추로 나온다
	_dialogs.call("open_controls")
	await _frames(2)
	var found := false
	for l in _dialogs.find_children("*", "Label", true, false):
		if (l as Label).text == "LB / RB, ← →":
			found = true
	_expect(found, "조작 안내에 패드 단추가 나온다")
	await _press(JOY_BUTTON_B)
	await _frames(2)

	# 키보드를 누르면 다시 키보드 안내
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SHIFT
	key.pressed = true
	Input.parse_input_event(key)
	await _frames(2)
	_expect(not Platform.is_pad and Platform.button_name(&"interact") == "E", "키보드를 쓰면 키 안내로 돌아온다")

	print("게임패드 검사 %d개 중 실패 %d" % [_checks, _failures.size()])
	for f in _failures:
		print("  FAIL  ", f)
	print("게임패드 검사 통과" if _failures.is_empty() else "게임패드 검사 실패")
	get_tree().quit(0 if _failures.is_empty() else 1)


func _axis(axis: JoyAxis, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	Input.parse_input_event(ev)


func _press(button: JoyButton) -> void:
	for pressed in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await _frames(2)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _expect(ok: bool, what: String) -> void:
	_checks += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failures.append(what)
