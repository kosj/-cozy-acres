extends Node
## 월드 꾸미기(Decor) 검사.
##   godot --headless --path . res://tests/decor_test.tscn
## - 농장·마을에 꽃·덤불·숲 가장자리 나무가 놓였는가
## - 꽃·덤불이 밭(괭이질하는 곳), 흙길, 광장, 연못, 건물 문 앞, 마을 사람 일과 자리를 막지 않는가
## - 숲 나무가 걸어 다니는 범위 밖에 있고, 남쪽 줄이 카메라와 플레이어 사이를 가리지 않는가
## - 범위 안 덤불에는 부딪힘이 있는가
## - 그리기 횟수 예산(MultiMesh 개수)과 삼각형 수를 넘지 않는가
## - 덤불 메시에 보이지 않는 세모(땅에 눌린 바닥, 다른 덩어리 속)가 없다(2026-12 성능: 덤불 하나 576 → 400개 밑)
## - 빛 번짐(glow)은 낮에는 끄고 저녁·밤에만 켠다(MEDIUM). 장소에 막 들어온 몇 프레임은 셰이더를 데우려고 켠다.

const MAX_MULTIMESHES := 40
const MAX_TRIANGLES := 260000

var _failures: Array[String] = []


func _ready() -> void:
	World.forced_weather = World.SUNNY
	World.weather = World.SUNNY
	_check_bush_mesh()
	await _check_glow()
	await _check("res://scenes/farm.tscn")
	await _check("res://scenes/town.tscn")
	if _failures.is_empty():
		print("DECOR OK")
		get_tree().quit(0)
	else:
		for f in _failures:
			printerr("FAIL: ", f)
		get_tree().quit(1)


func _check_bush_mesh() -> void:
	var d := Decor.new()
	var m: ArrayMesh = d._bush_mesh()
	var v: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var flat := 0
	for i in range(0, v.size(), 3):
		if v[i].y <= 0.0 and v[i + 1].y <= 0.0 and v[i + 2].y <= 0.0:
			flat += 1
	_expect(v.size() / 3 < 400 and flat == 0, "덤불 메시에 보이지 않는 세모가 없다 (%d개, 바닥 %d)" % [v.size() / 3, flat])
	d.free()


func _check_glow() -> void:
	Quality.apply(Quality.Preset.MEDIUM)
	var loc: Location = load("res://scenes/farm.tscn").instantiate()
	add_child(loc)
	var env: Environment = null
	for we in loc.find_children("*", "WorldEnvironment", true, false):
		env = (we as WorldEnvironment).environment
	var dl: Node = null
	for n in loc.find_children("*", "", true, false):
		if n.has_method("night_amount"):
			dl = n
	_expect(env != null and dl != null, "농장에 환경과 하루 빛이 있다")
	if env == null or dl == null:
		loc.queue_free()
		return
	_expect(env.glow_enabled, "장소에 막 들어온 프레임에는 빛 번짐 셰이더를 데우려고 켠다")
	GameClock.minutes = 10 * 60
	for i in 20:
		await get_tree().process_frame
	_expect(not env.glow_enabled, "한낮에는 빛 번짐을 끈다")
	GameClock.minutes = 21 * 60
	await get_tree().process_frame
	await get_tree().process_frame
	_expect(env.glow_enabled, "밤에는 빛 번짐을 켠다(창문·가로등 불빛)")
	Quality.apply(Quality.Preset.LOW)
	await get_tree().process_frame
	_expect(not env.glow_enabled, "LOW 에서는 밤에도 빛 번짐을 끈다")
	Quality.apply(Quality.Preset.MEDIUM)
	GameClock.minutes = 6 * 60
	loc.queue_free()
	await get_tree().process_frame


func _check(path: String) -> void:
	var loc: Location = load(path).instantiate()
	add_child(loc)
	await get_tree().process_frame
	await get_tree().process_frame
	var decor := loc.get_node_or_null("Decor") as Decor
	if decor == null:
		_failures.append("%s: Decor 없음" % path)
		loc.queue_free()
		return
	var name := path.get_file().get_basename()
	var flowers := 0
	for k in Decor.FLOWERS:
		flowers += decor.count(k)
	var bushes := decor.count(Decor.Kind.BUSH)
	var trees := decor.count(Decor.Kind.TREE)
	_expect(flowers >= 150, "%s: 꽃이 너무 적다 (%d)" % [name, flowers])
	_expect(bushes >= 40, "%s: 덤불이 너무 적다 (%d)" % [name, bushes])
	_expect(trees >= 60, "%s: 숲 가장자리 나무가 너무 적다 (%d)" % [name, trees])

	var mmis := 0
	var tris := 0
	var bounds := loc.bounds
	var keep_clear := _keep_clear(loc)
	for c in decor.get_children():
		if c is MultiMeshInstance3D:
			mmis += 1
			tris += _triangles(c.multimesh.mesh) * c.multimesh.instance_count
	for entry: Array in decor.placements():
		var group: String = entry[0]
		var o: Vector3 = (entry[1] as Transform3D).origin
		var p := Vector2(o.x, o.z)
		if group == "TREE":
			_expect(not bounds.grow(0.5).has_point(p), "%s: 숲 나무가 걸어 다니는 범위 안에 있다 %s" % [name, p])
			# 카메라는 남쪽 위에서 본다: 남쪽 경계 바로 뒤 나무는 플레이어를 가린다.
			_expect(not (p.y > bounds.end.y and p.y < bounds.end.y + 3.5 and p.x > bounds.position.x and p.x < bounds.end.x),
					"%s: 남쪽 숲 나무가 경계에 너무 가깝다 %s" % [name, p])
		elif group == "FLOWER" or group == "BUSH":
			for r: Rect2 in keep_clear:
				_expect(not r.has_point(p), "%s: %s 가 비워야 할 곳 %s 에 있다 %s" % [name, group, r, p])
			if loc.has_node("FarmGrid"):
				var q := Vector3(p.x, 0.0, p.y)
				_expect(not FarmPond.contains(q, FarmPond.BANK) and not FarmPond.on_dock(q), "%s: %s 가 연못·물가·잔교에 있다 %s" % [name, group, p])
			for s: Vector4 in loc.paths:
				_expect(Decor._seg_dist(p, Vector2(s.x, s.y), Vector2(s.z, s.w)) > 0.85, "%s: %s 가 흙길 위에 있다 %s" % [name, group, p])
			for pl: Vector4 in loc.plazas:
				_expect(p.distance_to(Vector2(pl.x, pl.y)) > pl.z, "%s: %s 가 광장 위에 있다 %s" % [name, group, p])
	_expect(mmis <= MAX_MULTIMESHES, "%s: MultiMesh 가 너무 많다 (%d > %d)" % [name, mmis, MAX_MULTIMESHES])
	_expect(tris <= MAX_TRIANGLES, "%s: 꾸미기 삼각형이 너무 많다 (%d > %d)" % [name, tris, MAX_TRIANGLES])

	var solid := decor.get_node_or_null("BushCollision") as StaticBody3D
	_expect(solid != null and solid.get_child_count() > 0, "%s: 범위 안 덤불에 부딪힘이 없다" % name)
	print("%s: 꽃 %d, 덤불 %d, 나무 %d, MultiMesh %d, 삼각형 %d" % [name, flowers, bushes, trees, mmis, tris])
	loc.queue_free()
	await get_tree().process_frame


## 꽃·덤불이 있으면 안 되는 곳
func _keep_clear(loc: Location) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var grid := loc.get_node_or_null("FarmGrid") as FarmGrid
	if grid:
		out.append(Rect2(Vector2(grid.area.position), Vector2(grid.area.size)))
		out.append(_around(loc.get_node("Props/Door").global_position, 0.8))
		out.append(_around(loc.get_node("Props/ShippingBin").global_position, 0.6))
		out.append(_around(FarmPond.CENTER, FarmPond.RADIUS * 0.7))
		out.append(_around(FarmPond.dock_end() - FarmPond.dock_dir() * FarmPond.DOCK_LEN * 0.5, 0.6))
	var markers := loc.get_node_or_null("Markers")
	if markers:
		for m: Node3D in markers.get_children():
			if m.name != "FlowerBed":
				out.append(_around(m.global_position, 0.5))
	return out


func _around(p: Vector3, r: float) -> Rect2:
	return Rect2(p.x - r, p.z - r, r * 2.0, r * 2.0)


func _triangles(mesh: Mesh) -> int:
	var t := 0
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		t += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] else a[Mesh.ARRAY_VERTEX].size()) / 3
	return t


func _expect(ok: bool, message: String) -> void:
	if not ok and not message in _failures:
		_failures.append(message)
