extends Node
## 무작위 플레이 검사(몽키 테스트). 사람이 하지 않을 법한 순서로 마구 누르고 다니면서
## 스크립트 오류와 상태 깨짐(돈·기력 음수, 땅 밑으로 빠짐, 맵 밖으로 나감 등)을 찾는다.
##   godot --headless --path . res://tests/fuzz_test.tscn -- [--seed=1] [--seconds=90]
## 같은 시드면 같은 순서로 누른다(실패를 다시 볼 수 있게). CI는 출력에 SCRIPT ERROR 가 있어도 실패로 본다.

var _rng := RandomNumberGenerator.new()
var _failures: Array[String] = []
var _actions := 0
var _days := 0
var _travels := 0
var _held: StringName = &""
var _hold_left := 0.0
var _cooldown := 0.0
var _deadline := 0.0
var _started := false

const MOVES := [&"move_left", &"move_right", &"move_up", &"move_down"]


func _ready() -> void:
	# 원문(한국어) 글과 비교하므로 기기 언어와 상관없이 한국어로 돌린다.
	Locale.set_language("ko", false)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_rng.seed = int(args.get("seed", "1"))
	_deadline = float(args.get("seconds", "90"))
	print("무작위 플레이 검사: seed=%d, %d초" % [_rng.seed, _deadline])

	var save_path := SaveGame.SLOT_PATH % 0
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	Inventory.reset()
	PlayerState.reset()
	Relationships.reset()
	World.auto_continue = true
	World.forced_weather = &""
	# --season=N --day=N: 그 날짜에서 시작(축제·겨울 같은 특별한 날 검사)
	if args.has("season"):
		GameClock.season = int(args["season"]) as GameClock.Season
		SeasonLook.apply(GameClock.season)
	if args.has("day"):
		GameClock.day = int(args["day"])
	Platform.is_touch = true
	Engine.time_scale = 3.0
	EventBus.day_started.connect(func(_d: int) -> void:
		_days += 1
		_check_invariants("하루 시작"))
	add_child(load("res://scenes/farm.tscn").instantiate())
	# 하루가 빨리 지나가게 한다(현실 1초 = 게임 25분, 시간 배율 3배).
	GameClock.game_minutes_per_second = 25.0
	# 돈을 조금 줘서 상점 구매도 해 보게 한다.
	PlayerState.add_money(3000)
	_started = true


func _process(delta: float) -> void:
	if not _started:
		return
	_deadline -= delta / maxf(Engine.time_scale, 0.01)
	if _deadline <= 0.0:
		_finish()
		return
	if _held != &"":
		_hold_left -= delta
		if _hold_left <= 0.0:
			Input.action_release(_held)
			_held = &""
	_cooldown -= delta
	if _cooldown > 0.0:
		return
	_cooldown = _rng.randf_range(0.05, 0.3)
	_act()


func _act() -> void:
	_actions += 1
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs and dialogs.call("is_open"):
		_poke_dialog(dialogs)
		return
	if World.is_busy() or get_tree().paused:
		return
	var player := _player()
	if player == null:
		return
	var r := _rng.randf()
	if r < 0.30:
		_press_move()
	elif r < 0.45:
		Inventory.select(_rng.randi_range(0, Inventory.HOTBAR_SIZE - 1))
	elif r < 0.62:
		player.use_tool()
	elif r < 0.80:
		player.interact()
	elif r < 0.90:
		_teleport_somewhere(player)
	elif r < 0.93:
		_travel()
	elif r < 0.95 and dialogs:
		dialogs.call("open_social")
	elif r < 0.97:
		# 출하 상자에 가방 아무 칸이나 넣어 본다.
		var bin := World.current_scene().get_node_or_null("Props/ShippingBin")
		if bin:
			Inventory.selected = _rng.randi_range(0, Inventory.SIZE - 1)
			bin.call("interact", player)
	else:
		EventBus.open_shop.emit()


func _poke_dialog(dialogs: Node) -> void:
	var r := _rng.randf()
	if dialogs.get("_talk_label") != null:
		dialogs.call("_advance")
	elif r < 0.4:
		# 고르기 창이면 아무거나 고르고, 확인 창·상점이면 닫는다.
		# 게시판(건넬 부탁 번호)·도구 손보기(도구 id)·메뉴는 _menu_closed 로 닫힌다.
		dialogs.emit_signal(&"_chosen", _rng.randi_range(-1, 2))
		dialogs.emit_signal(&"_closed", _rng.randf() < 0.5)
		var picks: Array = [null, -1, 0, 1] + PlayerState.UPGRADES.keys()
		dialogs.emit_signal(&"_menu_closed", picks[_rng.randi_range(0, picks.size() - 1)])
	elif r < 0.7:
		var stock := ItemDB.shop_items(GameClock.season, GameClock.day)
		if not stock.is_empty():
			dialogs.call("_buy", stock[_rng.randi_range(0, stock.size() - 1)], _rng.randi_range(1, 5), func() -> void: pass)
	else:
		dialogs.emit_signal(&"_closed", false)


func _press_move() -> void:
	if _held != &"":
		Input.action_release(_held)
	_held = MOVES[_rng.randi_range(0, 3)]
	_hold_left = _rng.randf_range(0.2, 1.2)
	Input.action_press(_held)


func _teleport_somewhere(player: Player) -> void:
	# 장소 안의 걸을 수 있는 범위에서 아무 데나(밭 쪽을 더 자주).
	var loc := World.current_scene() as Location
	var p: Vector3
	if World.location == &"farm" and _rng.randf() < 0.7:
		p = Player.cell_center(Vector2i(_rng.randi_range(0, 15), _rng.randi_range(0, 11)))
	else:
		var b := loc.bounds.grow(-1.5)
		p = Vector3(_rng.randf_range(b.position.x, b.end.x), 0.0, _rng.randf_range(b.position.y, b.end.y))
	player.global_position = p + Vector3(0, 0.05, 0)
	player.velocity = Vector3.ZERO


func _travel() -> void:
	_travels += 1
	if World.location == &"farm":
		World.travel(&"town", &"from_farm")
	else:
		World.travel(&"farm", &"from_town")


func _player() -> Player:
	var scene := World.current_scene()
	return scene.get_node_or_null("Player") as Player if is_instance_valid(scene) else null


func _check_invariants(when: String) -> void:
	_expect(PlayerState.money >= 0, "%s: 돈이 음수가 아님 (%d)" % [when, PlayerState.money])
	_expect(PlayerState.energy >= 0 and PlayerState.energy <= PlayerState.max_energy, "%s: 기력 범위 (%d)" % [when, PlayerState.energy])
	_expect(PlayerState.water >= 0 and PlayerState.water <= PlayerState.max_water, "%s: 물 범위 (%d)" % [when, PlayerState.water])
	for i in Inventory.SIZE:
		var s: Dictionary = Inventory.slots[i]
		if not s.is_empty():
			_expect(int(s.get("count", 0)) > 0, "%s: 가방 %d칸 개수 양수" % [when, i])
	var player := _player()
	if player:
		var y := player.global_position.y
		_expect(y > -1.0 and y < 3.0, "%s: 플레이어가 땅 위에 있음 (y=%.2f)" % [when, y])
		var loc := World.current_scene() as Location
		var b := loc.bounds.grow(0.5)
		_expect(b.has_point(Vector2(player.global_position.x, player.global_position.z)), "%s: 맵 안에 있음 %s" % [when, player.global_position])


func _expect(ok: bool, what: String) -> void:
	if not ok:
		print("  FAIL  " + what)
		_failures.append(what)


func _finish() -> void:
	_started = false
	if _held != &"":
		Input.action_release(_held)
	_check_invariants("끝")
	# 저장 → 불러오기가 깨지지 않는지
	var ok := SaveGame.save()
	_expect(ok and SaveGame.load_slot(), "끝: 저장 후 불러오기")
	Engine.time_scale = 1.0
	print("행동 %d번, 하루 %d번 넘김, 장소 이동 %d번, 지금 %s %s" % [_actions, _days, _travels, World.location, GameClock.format_date()])
	var save_path := SaveGame.SLOT_PATH % 0
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	if _failures.is_empty():
		print("무작위 플레이 검사 통과")
		get_tree().quit(0)
	else:
		print("무작위 플레이 검사 실패: %d건" % _failures.size())
		get_tree().quit(1)
