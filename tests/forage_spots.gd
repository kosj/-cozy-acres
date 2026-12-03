extends Node
## 채집물이 놓일 자리 찾기(개발 도구). 장소를 띄워 걸을 수 있는 빈 풀밭을 고른 뒤 서로 멀리 떨어진 자리를 뽑아
## Forage.SPOTS 에 붙여 넣을 GDScript 배열로 찍는다.
##   godot --headless --path . res://tests/forage_spots.tscn -- --location=farm --count=16

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var loc_name: String = args.get("location", "farm")
	var count := int(args.get("count", "16"))
	var loc: Location = load("res://scenes/%s.tscn" % loc_name).instantiate()
	add_child(loc)
	for i in 4:
		await get_tree().physics_frame
	var space := loc.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = 0.65
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	var high := PhysicsShapeQueryParameters3D.new()
	var big := SphereShape3D.new()
	big.radius = 2.2
	high.shape = big
	var b := loc.bounds.grow(-1.8)
	var exits: Array[Vector3] = []
	for n in loc.find_children("*", "Node3D", true, false):
		if n is LocationExit or n is Interactable:
			exits.append((n as Node3D).global_position)
	var markers := loc.get_node_or_null("Markers")
	if markers:
		for m in markers.get_children():
			exits.append((m as Node3D).global_position)
	var ok: Array[Vector2] = []
	var x := b.position.x
	while x <= b.end.x:
		var z := b.position.y
		while z <= b.end.y:
			var p := Vector2(x, z)
			if _free(p, loc, loc_name, exits):
				q.transform = Transform3D(Basis(), Vector3(x, 0.95, z))
				var clear := space.intersect_shape(q, 1).is_empty()
				# 지붕 처마·나무 갓 아래도 안 된다(위에서 내려다보는 카메라에 가린다)
				high.transform = Transform3D(Basis(), Vector3(x, 3.4, z + 1.2))
				if clear and space.intersect_shape(high, 1).is_empty():
					ok.append(p)
			z += 1.0
		x += 1.0
	print("빈 자리 %d개" % ok.size())
	# 서로 멀리 떨어진 자리부터(가장 먼 점 뽑기)
	var picked: Array[Vector2] = []
	if not ok.is_empty():
		picked.append(ok[ok.size() / 2])
	while picked.size() < count and picked.size() < ok.size():
		var best := Vector2.ZERO
		var best_d := -1.0
		for p in ok:
			var d := INF
			for s in picked:
				d = minf(d, p.distance_to(s))
			if d > best_d:
				best_d = d
				best = p
		picked.append(best)
	var parts := PackedStringArray()
	for p in picked:
		parts.append("Vector2(%.1f, %.1f)" % [p.x, p.y])
	print("SPOTS %s: [%s]" % [loc_name, ", ".join(parts)])
	get_tree().quit()


func _free(p: Vector2, loc: Location, loc_name: String, avoid: Array[Vector3]) -> bool:
	for seg: Vector4 in loc.paths:
		var a := Vector2(seg.x, seg.y)
		var c := Vector2(seg.z, seg.w)
		if Geometry2D.get_closest_point_to_segment(p, a, c).distance_to(p) < 1.6:
			return false
	for pl: Vector4 in loc.plazas:
		if p.distance_to(Vector2(pl.x, pl.y)) < pl.z + 1.0:
			return false
	for v in avoid:
		if p.distance_to(Vector2(v.x, v.z)) < 2.0:
			return false
	if loc_name == "farm":
		if Rect2(-1.0, -1.0, 18.0, 14.0).has_point(p):
			return false
		if p.distance_to(Vector2(-6.0, 7.0)) < 3.8:
			return false
	return true
