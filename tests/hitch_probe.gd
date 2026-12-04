extends Node
## 끊김 찾기: 실제 농장·마을에서 봇이 걷고, 도구를 쓰고, 마을을 오가며 하루를 보내는 동안 프레임마다 시간을 재고,
## 오래 걸린 프레임에 그때 일어난 일(EventBus 신호, 장소 이동, 봇 행동, 노드·리소스 수 변화)을 붙여 적는다.
##   godot --headless --path . res://tests/hitch_probe.tscn -- [--seconds=150] [--clock=8] [--seed=3] [--spike=6]
## 헤드리스는 그리기를 하지 않으므로 스크립트·물리·노드 만들기·불러오기 같은 CPU 쪽 끊김만 본다.
## (그리기 쪽은 화면 있는 실행: xvfb-run godot --path . --rendering-driver opengl3 res://tests/hitch_probe.tscn -- ...)
## 마지막 줄: HITCH frames=… median_ms=… p99_ms=… max_ms=… spikes=… (CI 기록용, 실패 판정은 하지 않는다)

var _rng := RandomNumberGenerator.new()
var _seconds := 150.0
var _spike_ms := 6.0
var _t := 0.0
var _last_end := 0
var _frames: PackedFloat32Array = []
var _spikes: Array[Dictionary] = []
## 이번 프레임에 일어난 일
var _tags: PackedStringArray = []
var _objects := 0
var _resources := 0
var _nodes := 0
var _held: StringName = &""
var _hold_left := 0.0
var _cooldown := 0.0
var _next_travel := 35.0
var _started := false
var _warm := 0

const MOVES := [&"move_left", &"move_right", &"move_up", &"move_down"]

## 프레임에서 가장 먼저 도는 물리·처리 콜백 시각을 찍는다(일한 시간 = 끝 - 시작, 쉬는 시간은 빼고).
class _Start extends Node:
	var probe: Node
	var physics_at := 0
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = -(1 << 30)
		process_physics_priority = -(1 << 30)
	func _physics_process(_d: float) -> void:
		if physics_at == 0:
			physics_at = Time.get_ticks_usec()
	func _process(_d: float) -> void:
		probe.call(&"_frame_started", physics_at if physics_at != 0 else Time.get_ticks_usec(), Time.get_ticks_usec())
		physics_at = 0

var _work_start := 0
var _process_start := 0
var _work: PackedFloat32Array = []
var _proc_only: PackedFloat32Array = []


func _ready() -> void:
	Locale.set_language("ko", false)
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 모든 노드의 _process 가 끝난 뒤에 돈다: 프레임 끝 시각을 찍는다.
	process_priority = 1 << 30
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_rng.seed = int(args.get("seed", "3"))
	_seconds = float(args.get("seconds", "150"))
	_spike_ms = float(args.get("spike", "6"))
	var save_path := SaveGame.SLOT_PATH % 0
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	Inventory.reset()
	PlayerState.reset()
	Relationships.reset()
	World.auto_continue = true
	Platform.is_touch = false
	for s in EventBus.get_signal_list():
		var sig: String = s["name"]
		EventBus.connect(sig, _on_event.bind(sig))
	var start := _Start.new()
	start.probe = self
	add_child(start)
	add_child(load("res://scenes/farm.tscn").instantiate())
	for i in 30:
		await get_tree().process_frame
	# 튜토리얼 카드는 그대로 둔다(실제 첫날과 같게). 시계만 빨리 돌린다.
	GameClock.game_minutes_per_second = GameClock.default_speed() * float(args.get("clock", "8"))
	PlayerState.energy = PlayerState.max_energy
	_started = true
	_last_end = Time.get_ticks_usec()
	_snapshot()
	print("끊김 찾기: %.0f초, 시계 %s배, 끊김 기준 %.1fms" % [_seconds, args.get("clock", "8"), _spike_ms])


## variadic 로 받을 수 없으니 신호 인자 수만큼 넉넉히 받는다.
func _on_event(a: Variant = null, b: Variant = null, c: Variant = null, sig: String = "") -> void:
	if sig.is_empty():
		# bind 한 이름이 앞 인자 자리로 밀려 들어온 경우
		for v in [c, b, a]:
			if v is String:
				sig = v
				break
	_tags.append(sig)


func _snapshot() -> void:
	_objects = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	_resources = int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	_nodes = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))


func _frame_started(work_start: int, process_start: int) -> void:
	_work_start = work_start
	_process_start = process_start


func _process(delta: float) -> void:
	if not _started:
		return
	var now := Time.get_ticks_usec()
	var wall := (now - _last_end) / 1000.0
	var ms := (now - _work_start) / 1000.0
	_last_end = now
	_warm += 1
	if _warm > 5:
		_frames.append(wall)
		_work.append(ms)
		_proc_only.append((now - _process_start) / 1000.0)
		if ms >= _spike_ms:
			var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
			var res := int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
			_spikes.append({"t": _t, "ms": ms, "tags": ",".join(_tags), "loc": World.location,
				"clock": "%02d:%02d" % [GameClock.minutes / 60, GameClock.minutes % 60],
				"nodes": nodes - _nodes, "res": res - _resources, "busy": World.is_busy()})
	_tags = PackedStringArray()
	_snapshot()
	_t += delta
	if _t >= _seconds:
		_finish()
		return
	_bot(delta)


func _bot(delta: float) -> void:
	if World.is_busy() or get_tree().paused:
		return
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs and dialogs.call("is_open"):
		if dialogs.get("_talk_label") != null:
			dialogs.call("_advance")
		else:
			dialogs.emit_signal(&"_chosen", -1)
			dialogs.emit_signal(&"_closed", false)
			dialogs.emit_signal(&"_menu_closed", null)
		_tags.append("bot:close_dialog")
		return
	var player := World.current_scene().get_node_or_null("Player") as Player if is_instance_valid(World.current_scene()) else null
	if player == null:
		return
	if _t >= _next_travel:
		_next_travel = _t + _rng.randf_range(30.0, 45.0)
		_tags.append("bot:travel")
		if World.location == &"farm":
			World.travel(&"town", &"from_farm")
		else:
			World.travel(&"farm", &"from_town")
		return
	if _held != &"":
		_hold_left -= delta
		if _hold_left <= 0.0:
			Input.action_release(_held)
			_held = &""
	_cooldown -= delta
	if _cooldown > 0.0:
		return
	_cooldown = _rng.randf_range(0.4, 1.2)
	var r := _rng.randf()
	if r < 0.55:
		if _held != &"":
			Input.action_release(_held)
		_held = MOVES[_rng.randi_range(0, 3)]
		_hold_left = _rng.randf_range(0.5, 2.0)
		Input.action_press(_held)
		# 맵 밖으로 나가지 않게 가끔 가운데로
		var loc := World.current_scene() as Location
		if loc and not loc.bounds.grow(-2.0).has_point(Vector2(player.global_position.x, player.global_position.z)):
			var c := loc.bounds.get_center()
			player.global_position = Vector3(c.x, 0.05, c.y)
			_tags.append("bot:recenter")
	elif r < 0.7:
		Inventory.select(_rng.randi_range(0, 4))
		_tags.append("bot:select")
	elif r < 0.9:
		player.use_tool()
		_tags.append("bot:use")
	else:
		player.interact()
		_tags.append("bot:interact")


func _finish() -> void:
	_started = false
	if _held != &"":
		Input.action_release(_held)
	for pair in [["프레임 간격(벽시계)", _frames], ["일한 시간(물리+처리)", _work], ["처리(_process)만", _proc_only]]:
		var v: PackedFloat32Array = pair[1].duplicate()
		v.sort()
		var m := v.size()
		print("%s %d개: 중앙 %.2fms, 95%% %.2fms, 99%% %.2fms, 최대 %.1fms" % [pair[0], m, v[m / 2], v[int(m * 0.95)], v[int(m * 0.99)], v[m - 1]])
	var sorted := _work.duplicate()
	sorted.sort()
	var n := sorted.size()
	var pct := func(p: float) -> float: return sorted[clampi(int(n * p), 0, n - 1)]
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	print("끝 상태: %s %02d:%02d, 시계 %s, 멈춤 %s, 창 %s" % [World.location, GameClock.minutes / 60, GameClock.minutes % 60, GameClock.running, get_tree().paused, dialogs.call("is_open") if dialogs else "-"])
	# 걸린 프레임: 일어난 일로 묶어 본다(이동 중 화면이 어두운 프레임은 따로).
	var by_tag := {}
	for s: Dictionary in _spikes:
		var key: String = s["tags"] if not String(s["tags"]).is_empty() else "(신호 없음)"
		if s["busy"]:
			key = "[이동 중] " + key
		var e: Dictionary = by_tag.get(key, {"n": 0, "total": 0.0, "max": 0.0})
		e["n"] += 1
		e["total"] += s["ms"]
		e["max"] = maxf(e["max"], s["ms"])
		by_tag[key] = e
	var keys := by_tag.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return by_tag[a]["max"] > by_tag[b]["max"])
	print("== %.1fms 넘은 프레임 %d개, 일어난 일별(가장 긴 순)" % [_spike_ms, _spikes.size()])
	for k: String in keys.slice(0, 25):
		var e: Dictionary = by_tag[k]
		print("  %5.1fms 최대, %3d번, 평균 %5.1fms  %s" % [e["max"], e["n"], e["total"] / e["n"], k.substr(0, 150)])
	var top := _spikes.duplicate()
	top.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["ms"] > b["ms"])
	print("== 가장 긴 프레임 15개")
	for s: Dictionary in top.slice(0, 15):
		print("  %6.1fms  %5.1fs %s %s 노드%+d 리소스%+d %s %s" % [s["ms"], s["t"], s["loc"], s["clock"], s["nodes"], s["res"], "이동중" if s["busy"] else "", String(s["tags"]).substr(0, 120)])
	var outside := _spikes.filter(func(s: Dictionary) -> bool: return not s["busy"])
	print("HITCH frames=%d median_ms=%.2f p99_ms=%.2f max_ms=%.1f spikes=%d spikes_playing=%d" % [n, pct.call(0.5), pct.call(0.99), sorted[n - 1], _spikes.size(), outside.size()])
	get_tree().quit(0)
