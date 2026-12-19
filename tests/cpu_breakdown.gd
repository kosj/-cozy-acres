extends Node
## 스크립트가 프레임마다 쓰는 CPU 시간: 장소를 헤드리스로 띄워(그리기 없음) 시계를 돌리고,
## 스크립트 종류마다 _process/_physics_process 를 꺼 가며 한 프레임에 드는 시간이 얼마나 주는지 잰다.
##   godot --headless --path . res://tests/cpu_breakdown.tscn -- --location=town [--frames=1500] [--walk]
## 결과: CPU 줄(아끼는 µs 큰 순), 끝에 CPU_BASE 줄.

var _frames := 1500


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Locale.set_language("ko", false)
	var save_path := SaveGame.SLOT_PATH % 0
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	_frames = int(args.get("frames", "1500"))
	var location: String = args.get("location", "town")
	var scene: Node = load("res://scenes/%s.tscn" % location).instantiate()
	add_child(scene)
	GameClock.minutes = 9 * 60
	GameClock.running = true
	for i in 30:
		await get_tree().process_frame
	if args.has("walk"):
		Input.action_press(&"move_right", 0.6)
		Input.action_press(&"move_up", 0.4)
	# 스크립트 종류별로 묶는다(처리를 켠 것만)
	var groups := {}
	for n in scene.find_children("*", "", true, false):
		var s: Script = n.get_script()
		if s == null or not (n.is_processing() or n.is_physics_processing()):
			continue
		var key := s.resource_path.get_file() if not s.resource_path.is_empty() else "(inline)"
		if not groups.has(key):
			groups[key] = []
		groups[key].append(n)
	# 자동 로드(시계·날씨·소리 등)도
	for n in get_tree().root.get_children():
		if n == self or n == scene:
			continue
		var s: Script = n.get_script()
		if s and (n.is_processing() or n.is_physics_processing()):
			groups["autoload " + n.name] = [n]
	var base := await _measure()
	var rows: Array = []
	for key: String in groups:
		var list: Array = groups[key]
		var states: Array = []
		for n: Node in list:
			states.append([n.is_processing(), n.is_physics_processing()])
			n.set_process(false)
			n.set_physics_process(false)
		var t := await _measure()
		for i in list.size():
			var n: Node = list[i]
			n.set_process(states[i][0])
			n.set_physics_process(states[i][1])
		var b2 := await _measure()
		var b := (base + b2) * 0.5
		base = b2
		rows.append([b - t, key, list.size()])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r: Array in rows:
		print("CPU %7.1fµs  %-40s n=%d" % [r[0], r[1], r[2]])
	print("CPU_BASE location=%s us_per_frame=%.1f" % [location, base])
	Input.action_release(&"move_right")
	Input.action_release(&"move_up")
	get_tree().quit()


## 프레임당 이 프로세스가 실제로 쓴 CPU µs (처리+물리, 그리기 없음). 헤드리스는 프레임 사이에 쉬므로 벽시계가 아니라
## /proc/self/stat 의 utime+stime(1/100초)으로 잰다.
func _measure() -> float:
	for i in 20:
		await get_tree().process_frame
	var t0 := _cpu_ticks()
	for i in _frames:
		await get_tree().process_frame
	return float(_cpu_ticks() - t0) * 10000.0 / _frames


func _cpu_ticks() -> int:
	var f := FileAccess.open("/proc/%d/stat" % OS.get_process_id(), FileAccess.READ)
	var parts := f.get_line().split(") ")[1].split(" ")
	return int(parts[11]) + int(parts[12])
