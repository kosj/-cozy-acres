extends Node
## 넓힌 연못(낚시터) 둘레를 실제로 걸어 본다(물리). 2026-12 "캐릭터가 낚시터와 의자 사이에 끼어서 나오지 않아" 뒤로.
## - 벤치와 연못 사이 물가 길이 넉넉하고(1.4m 넘게), 그 길 가운데서 벤치·연못 쪽이 아니면 어느 쪽으로든 걸어 나온다.
## - 강아지가 그 길을 막고 서 있어도 지나간다(강아지는 몸이 없다). 강아지를 데리고 오가도 끼지 않는다.
## - 물가를 따라 연못을 한 바퀴 돈다(어디에도 끼지 않는다).
## - 꾸미기는 벤치와 그 앞 물가 길에 놓을 수 없다(막다른 곳이 생기지 않게).

var _failures: Array[String] = []
var _player: Player


func _ready() -> void:
	Locale.set_language("ko", false)
	Inventory.reset()
	PlayerState.reset()
	World.forced_weather = World.SUNNY
	World.weather = World.SUNNY
	World.auto_continue = true
	Platform.is_touch = true
	Pet.adopted = true
	GameClock.minutes = 10 * 60
	var farm: Node = load("res://scenes/farm.tscn").instantiate()
	add_child(farm)
	await _frames(5)
	_player = farm.get_node("Player")
	_dog = farm.get_node_or_null("PetDog")
	_expect(_dog != null, "강아지가 있다(따라다니는 강아지에 막히지 않는지도 본다)")
	if _dog:
		_expect(_dog.find_children("*", "CollisionObject3D", true, false).is_empty(), "강아지는 몸(부딪힘)이 없어 길을 막지 않는다")
	await _test_bench_gap()
	await _test_round_trip()
	await _test_corridor_with_dog()
	_finish()


var _dog: Node3D


## 강아지를 데리고 벤치와 연못 사이를 북→남, 남→북으로 지나간다.
func _test_corridor_with_dog() -> void:
	var theta := deg_to_rad(FarmPond.BENCH_ANGLE)
	var north := FarmPond.edge_point(theta + 0.45, 0.4)
	var south := FarmPond.edge_point(theta - 0.45, 0.4)
	for leg in [[north, south, "북→남"], [south, north, "남→북"]]:
		var a: Vector3 = leg[0]
		var b: Vector3 = leg[1]
		_player.global_position = a
		_player.velocity = Vector3.ZERO
		if _dog:
			_dog.global_position = a + (a - b).normalized() * 1.2
		await _seconds(1.0)
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 6000:
			var p := _player.global_position
			var to := Vector2(b.x - p.x, b.z - p.z)
			if to.length() < 0.35:
				break
			_press(to)
			await get_tree().physics_frame
		_press(Vector2.ZERO)
		var left := Vector2(b.x - _player.global_position.x, b.z - _player.global_position.z).length()
		_expect(left < 0.5, "강아지를 데리고 벤치 옆 물가를 %s 으로 지나간다 (%.2fm 남음)" % [leg[2], left])


## 플레이어를 p 에 두고 dir(월드 xz) 쪽으로 seconds 동안 걷는다. 걸은 뒤 자리.
func _walk(from: Vector3, dir: Vector2, seconds: float) -> Vector3:
	_player.global_position = from
	_player.velocity = Vector3.ZERO
	await _frames(2)
	_press(dir)
	await _seconds(seconds)
	_press(Vector2.ZERO)
	await _frames(2)
	return _player.global_position


func _press(dir: Vector2) -> void:
	for a in [&"move_left", &"move_right", &"move_up", &"move_down"]:
		Input.action_release(a)
	if dir == Vector2.ZERO:
		return
	var d := dir.normalized()
	if d.x < 0.0:
		Input.action_press(&"move_left", -d.x)
	elif d.x > 0.0:
		Input.action_press(&"move_right", d.x)
	if d.y < 0.0:
		Input.action_press(&"move_up", -d.y)
	elif d.y > 0.0:
		Input.action_press(&"move_down", d.y)


func _test_bench_gap() -> void:
	var theta := deg_to_rad(FarmPond.BENCH_ANGLE)
	var bench := FarmPond.bench_position()
	var to_bench := Vector2(bench.x - FarmPond.CENTER.x, bench.z - FarmPond.CENTER.z).normalized()
	# 벤치 앞면과 연못 부딪힘 사이 너비
	var front := FarmPond.edge_distance(bench - Vector3(to_bench.x, 0.0, to_bench.y) * FarmPond.BENCH_SIZE.z * 0.5)
	var lane := front + FarmPond.WALL_IN
	_expect(lane > 1.4, "벤치와 연못 사이 물가 길이 넉넉하다 (%.2fm, 몸 폭 0.6m)" % lane)
	var start := FarmPond.edge_point(theta, (front - FarmPond.WALL_IN) * 0.5)
	var stuck := PackedStringArray()
	for i in 8:
		var a := TAU * i / 8.0
		var dir := Vector2(cos(a), sin(a))
		var end := await _walk(start, dir, 1.2)
		var moved := Vector2(end.x - start.x, end.z - start.z)
		# 벤치 쪽(바깥)과 연못 쪽(안쪽)은 막혀 있는 게 맞다. 그 밖의 방향은 걸어 나와야 한다.
		var blocked_side := absf(to_bench.dot(dir)) > 0.6
		print("  벤치 앞 %3d° → %.2fm %s" % [roundi(rad_to_deg(a)), moved.length(), "(벤치·연못 쪽)" if blocked_side else ""])
		if not blocked_side and moved.length() < 1.5:
			stuck.append("%d°" % roundi(rad_to_deg(a)))
	_expect(stuck.is_empty(), "벤치와 연못 사이에서 어느 쪽으로든 걸어 나온다%s" % ("" if stuck.is_empty() else " — 막힘: " + ", ".join(stuck)))
	# 강아지가 길 한가운데 서 있어도 지나간다
	if _dog:
		var tangent := Vector2(-sin(theta), cos(theta))
		var a := start - Vector3(tangent.x, 0.0, tangent.y) * 1.5
		var b := start + Vector3(tangent.x, 0.0, tangent.y) * 1.5
		_player.global_position = a
		_player.velocity = Vector3.ZERO
		_dog.set_process(false)
		_dog.global_position = start
		await _frames(3)
		var left := await _walk_to(b, 3.0)
		_expect(left < 0.5, "강아지가 물가 길을 막고 서 있어도 지나간다 (%.2fm 남음)" % left)
		_dog.set_process(true)
	# 꾸미기로 벤치 앞 길을 막을 수 없다
	var grid := _player.grid
	var lp := FarmPond.edge_point(theta, front * 0.6)
	var lane_cell := Vector2i(floori(lp.x), floori(lp.z))
	_expect(not Decorations.can_place(lane_cell, &"deco_lantern", 0, grid), "벤치 앞 물가 길(%s)에는 꾸미기를 놓을 수 없다" % lane_cell)


## 플레이어가 지금 자리에서 to 까지 걸어간다(쭉 그쪽으로 걷기). 남은 거리.
func _walk_to(to: Vector3, seconds: float) -> float:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(seconds * 1000.0):
		var p := _player.global_position
		var d := Vector2(to.x - p.x, to.z - p.z)
		if d.length() < 0.3:
			break
		_press(d)
		await get_tree().physics_frame
	_press(Vector2.ZERO)
	return Vector2(to.x - _player.global_position.x, to.z - _player.global_position.z).length()


func _test_round_trip() -> void:
	var steps := 36
	var fails := PackedStringArray()
	for i in steps:
		var a0 := TAU * i / steps
		var a1 := TAU * (i + 1) / steps
		var p0 := FarmPond.edge_point(a0, 0.55)
		var p1 := FarmPond.edge_point(a1, 0.55)
		if FarmPond.on_dock(p0, 0.2) or FarmPond.on_dock(p1, 0.2):
			continue  # 잔교 들머리는 아래에서 따로
		_player.global_position = p0
		_player.velocity = Vector3.ZERO
		await _frames(2)
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 2500:
			var p := _player.global_position
			var to := Vector2(p1.x - p.x, p1.z - p.z)
			if to.length() < 0.25:
				break
			_press(to)
			await get_tree().physics_frame
		_press(Vector2.ZERO)
		var left := Vector2(p1.x - _player.global_position.x, p1.z - _player.global_position.z).length()
		if left > 0.5:
			fails.append("%d°→%d° (%.2fm 남음)" % [roundi(rad_to_deg(a0)), roundi(rad_to_deg(a1)), left])
	_expect(fails.is_empty(), "물가를 따라 연못을 한 바퀴 돈다%s" % ("" if fails.is_empty() else " — 못 감: " + ", ".join(fails)))


func _seconds(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _expect(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)


func _finish() -> void:
	if _failures.is_empty():
		print("연못 걷기 테스트 통과")
	else:
		print("연못 걷기 테스트 실패 %d개" % _failures.size())
	get_tree().quit(1 if not _failures.is_empty() else 0)
