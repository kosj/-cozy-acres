extends Node3D
## 동작 검사: 도구 동작을 여러 순간에 멈춰 놓고 자세를 숫자로 확인한다.
##   godot --headless --path . res://tests/anim_test.tscn
## - 오른손(손목)이 자루 쥐는 자리에서 7cm 안 (모든 순간)
## - 두 손으로 쥐는 동안 왼손도 자루에서 9cm 안
## - 내려치는 순간 날 끝이 땅(높이 0~6cm)에 닿고, 몸 앞 0.35~1.2m 에 떨어진다
## - 발은 대기 자세 자리에서 4cm 넘게 미끄러지지 않는다(다리 IK)
## - 도구 날이 머리를 뚫지 않는다(머리 뼈에서 18cm 넘게 떨어져 있다)
## - 자루가 얼굴 앞이나 머리를 지나가지 않는다(머리 가운데에서 자루 선분까지 17cm 넘게)
## - 도구를 들고 서 있거나 걷고 뛰는 동안: 오른손이 자루에 붙어 있고, 세워 든 도구는 머리를 뚫거나 땅에 끌리지 않으며
##   날이 손보다 높이, 몸 오른쪽 바깥에 있다(게임 카메라에서 손에 쥔 도구로 보이게)
## - 낚싯대: 들고 다닐 때와 낚는 자세 모두 손바닥이 손잡이를 감싸고, 대 끝은 손보다 높이·앞에, 대가 머리를 지나가지 않는다
## - 쥔 손(HandGrip): 손가락 끝이 손바닥 앞으로 말려 들어오고, 손 밖 정점은 움직이지 않는다.
##   도구를 들면 오른손을 쥐고, 두 손으로 휘두를 때는 왼손도 쥐고, 빈손이면 편다.
## 눈으로 보는 검수표는 tests/anim_sheet.gd.

const CASES := [
	[&"swing", ItemData.Tool.HOE], [&"swing", ItemData.Tool.AXE], [&"swing", ItemData.Tool.PICKAXE],
	[&"water", ItemData.Tool.WATERING_CAN],
	[&"pull", -1], [&"sow", -1],
]
const STEPS := 24

var _failures: PackedStringArray = []
var _checks := 0


func _ready() -> void:
	Locale.set_language("ko", false)
	var player: Player = (load("res://scenes/player.tscn") as PackedScene).instantiate()
	add_child(player)
	await get_tree().process_frame
	player.set_process(false)
	player.set_physics_process(false)
	var rig: ToolRig = player.get_node("Visual/ToolRig")
	var sk: Skeleton3D = player.find_child("Skeleton3D", true, false)
	var vis: Node3D = player.get_node("Visual")
	var anim: AnimationPlayer = player.find_child("AnimationPlayer", true, false)
	anim.play("idle")
	anim.seek(0.0, true)
	anim.pause()
	await get_tree().process_frame
	var feet := {}
	for f in ["RightFoot", "LeftFoot"]:
		feet[f] = _bone(sk, vis, f)
	_check_grip_shape(sk)

	for c in CASES:
		var anim_name: StringName = c[0]
		var tool: int = c[1]
		var label := "%s/%s" % [anim_name, ItemData.Tool.keys()[tool].to_lower() if tool >= 0 else "hand"]
		var timing := rig.timing(anim_name)
		var worst_right := 0.0
		var worst_left := 0.0
		var worst_foot := 0.0
		var closest_head := INF
		var closest_handle := INF
		var worst_palm := 0.0
		for i in STEPS + 1:
			var t := timing.y * i / STEPS
			player.debug_action(anim_name, tool, t)
			# 모디파이어(IK) 결과는 skeleton_updated 동안에만 뼈에 남아 있다.
			await sk.skeleton_updated
			var targets := rig.grip_targets()
			var right := _bone(sk, vis, "RightHand").distance_to(vis.to_local(targets[0].global_position))
			worst_right = maxf(worst_right, right)
			if tool == ItemData.Tool.WATERING_CAN:
				worst_palm = maxf(worst_palm, rig.palm_point(ToolRig.TOOLS[tool]["palm"]).distance_to(rig.handle_point()))
			if rig.left_weight() >= 0.999:
				worst_left = maxf(worst_left, _bone(sk, vis, "LeftHand").distance_to(vis.to_local(targets[1].global_position)))
			for f: String in feet:
				worst_foot = maxf(worst_foot, _bone(sk, vis, f).distance_to(feet[f]))
			if tool >= 0 and tool != ItemData.Tool.WATERING_CAN:
				closest_head = minf(closest_head, rig.contact_point().distance_to(_bone(sk, vis, "Head") + Vector3(0, 0.08, 0)))
				# 머리(뼈 위 14cm가 얼굴 가운데쯤)에서 쥔 손~날 끝 선분까지
				var head := _bone(sk, vis, "Head") + Vector3(0, 0.14, 0.02)
				var grip := vis.to_local(targets[0].global_position)
				var seg := Geometry3D.get_closest_point_to_segment(head, grip, rig.contact_point())
				closest_handle = minf(closest_handle, seg.distance_to(head))
		_expect(worst_right <= 0.07, "%s 오른손이 자루에 붙어 있다 (가장 멀 때 %.3fm)" % [label, worst_right])
		if tool == ItemData.Tool.WATERING_CAN:
			_expect(worst_palm <= 0.03, "%s 손바닥이 위 손잡이를 덮는다 (가장 멀 때 %.3fm)" % [label, worst_palm])
		if anim_name == &"swing":
			_expect(worst_left <= 0.09, "%s 왼손도 자루를 쥔다 (가장 멀 때 %.3fm)" % [label, worst_left])
			_expect(closest_head >= 0.18, "%s 날이 머리를 뚫지 않는다 (가장 가까울 때 %.2fm)" % [label, closest_head])
			_expect(closest_handle >= 0.17, "%s 자루가 얼굴·머리를 지나가지 않는다 (가장 가까울 때 %.2fm)" % [label, closest_handle])
			player.debug_action(anim_name, tool, timing.x)
			await sk.skeleton_updated
			var tip := rig.contact_point()
			_expect(tip.y >= -0.01 and tip.y <= 0.06, "%s 내려치는 순간 날 끝이 땅에 닿는다 (높이 %.3fm)" % [label, tip.y])
			_expect(tip.z >= 0.35 and tip.z <= 1.2, "%s 날이 몸 앞 칸에 떨어진다 (앞 %.2fm)" % [label, tip.z])
		_expect(worst_foot <= 0.04, "%s 발이 미끄러지지 않는다 (가장 많이 %.3fm)" % [label, worst_foot])

	rig.stop()
	await _check_carry(player, rig, sk, vis, anim)
	# 걷기·뛰기 재생 속도가 모델의 실제 발 속도와 맞는지(어긋나면 발이 미끄러진다).
	_check_foot_speed("플레이어 걷기", "res://assets/models/characters/char_player.glb", "walk", player.walk_anim_speed)
	_check_foot_speed("플레이어 뛰기", "res://assets/models/characters/char_player.glb", "run", player.run_anim_speed)
	_expect(player.walk_speed > player.run_above, "키보드 이동 속도(%.1fm/s)에서 뛰기 동작이 나온다" % player.walk_speed)
	_expect(player.walk_speed / player.run_anim_speed <= 1.5, "뛰기 재생 배속이 지나치지 않다 (%.2f배)" % (player.walk_speed / player.run_anim_speed))
	for id: StringName in Relationships.npcs:
		var npc := Relationships.npc(id)
		_check_foot_speed("%s 걷기" % npc.display_name, npc.model_path, "walk", npc.walk_anim_speed)

	print("동작 검사 %d개 중 실패 %d" % [_checks, _failures.size()])
	for f in _failures:
		print("  FAIL  ", f)
	print("동작 검사 통과" if _failures.is_empty() else "동작 검사 실패")
	get_tree().quit(0 if _failures.is_empty() else 1)


## 들고 다니기: 대기·걷기·뛰기 동작을 여러 순간에 멈춰 손과 도구 자리를 본다.
func _check_carry(player: Player, rig: ToolRig, sk: Skeleton3D, vis: Node3D, anim: AnimationPlayer) -> void:
	for tool: int in [ItemData.Tool.HOE, ItemData.Tool.AXE, ItemData.Tool.PICKAXE, ItemData.Tool.WATERING_CAN, ItemData.Tool.ROD]:
		player.debug_carry(tool)
		var is_rod := tool == ItemData.Tool.ROD
		var label := "들고 다니기/%s" % ItemData.Tool.keys()[tool].to_lower()
		var worst_right := 0.0
		var lowest := INF
		var closest := INF
		var leg_gap := INF
		var rise := INF
		var outmost := -INF
		var worst_palm := 0.0
		var side_hold: bool = ToolRig.TOOLS[tool].has("carry_hand")
		var ahead := INF
		for anim_name in ["idle", "walk", "run"]:
			var a := anim.get_animation(anim_name)
			for i in 16:
				anim.play(anim_name, 0.0)
				anim.seek(a.length * i / 16.0, true)
				anim.speed_scale = 0.0  # pause() 로 멈추면 다음 seek 가 뼈에 입혀지지 않는다
				await sk.skeleton_updated
				var grip := vis.to_local(rig.grip_targets()[0].global_position)
				worst_right = maxf(worst_right, _bone(sk, vis, "RightHand").distance_to(grip))
				var tip := rig.tool_tip(tool)
				lowest = minf(lowest, minf(tip.y, grip.y))
				if is_rod:
					worst_palm = maxf(worst_palm, rig.palm_point(ToolRig.TOOLS[tool]["carry_palm"]).distance_to(rig.handle_point()))
					var head := _bone(sk, vis, "Head") + Vector3(0, 0.14, 0.02)
					closest = minf(closest, Geometry3D.get_closest_point_to_segment(head, grip, tip).distance_to(head))
					rise = minf(rise, tip.y - grip.y)
					ahead = minf(ahead, tip.z - grip.z)
				elif side_hold:
					# 옆에 드는 도끼: 손바닥이 도끼머리 아래 자루를 감싸고, 머리는 손보다 앞에
					worst_palm = maxf(worst_palm, rig.palm_point(ToolRig.TOOLS[tool]["carry_palm"]).distance_to(rig.handle_point()))
					ahead = minf(ahead, tip.z - rig.handle_point().z)
				elif tool != ItemData.Tool.WATERING_CAN:
					var head := _bone(sk, vis, "Head") + Vector3(0, 0.14, 0.02)
					closest = minf(closest, Geometry3D.get_closest_point_to_segment(head, grip, tip).distance_to(head))
					rise = minf(rise, tip.y - grip.y)
					outmost = maxf(outmost, tip.x)
				else:
					worst_palm = maxf(worst_palm, rig.palm_point(ToolRig.TOOLS[tool]["palm"]).distance_to(rig.handle_point()))
					# 통 가운데(손잡이 아래)에서 오른쪽 넓적다리·정강이까지
					var body := rig.handle_point() + Vector3(0, -0.17, 0)
					for seg in [["RightUpLeg", "RightLeg"], ["RightLeg", "RightFoot"]]:
						var la := _bone(sk, vis, seg[0])
						var lb := _bone(sk, vis, seg[1])
						leg_gap = minf(leg_gap, Geometry3D.get_closest_point_to_segment(body, la, lb).distance_to(body))
		_expect(rig.is_shown(tool), "%s 도구가 손에 보인다" % label)
		_expect(worst_right <= 0.07, "%s 오른손이 자루에 붙어 있다 (가장 멀 때 %.3fm)" % [label, worst_right])
		_expect(lowest >= 0.15, "%s 도구가 땅에 끌리지 않는다 (가장 낮을 때 %.2fm)" % [label, lowest])
		if is_rod:
			_expect(worst_palm <= 0.05, "%s 손바닥이 낚싯대 손잡이를 감싼다 (가장 멀 때 %.3fm)" % [label, worst_palm])
			_expect(closest >= 0.17, "%s 대가 머리를 지나가지 않는다 (가장 가까울 때 %.2fm)" % [label, closest])
			_expect(rise >= 0.8 and ahead >= 0.3, "%s 대 끝이 손보다 높이·앞에 있다 (위 %.2fm, 앞 %.2fm)" % [label, rise, ahead])
			await _check_rod_fishing(rig, sk, vis, anim)
		elif side_hold:
			_expect(worst_palm <= 0.04, "%s 손바닥이 도끼머리 아래 자루를 감싼다 (가장 멀 때 %.3fm)" % [label, worst_palm])
			_expect(ahead >= 0.05, "%s 도끼머리가 손보다 앞에 있다 (가장 뒤일 때 %.2fm)" % [label, ahead])
		elif tool != ItemData.Tool.WATERING_CAN:
			_expect(closest >= 0.17, "%s 자루가 머리를 뚫지 않는다 (가장 가까울 때 %.2fm)" % [label, closest])
			_expect(rise >= 0.4, "%s 날이 손보다 위에 있게 세워 든다 (가장 낮을 때 손보다 %.2fm 위)" % [label, rise])
			_expect(outmost <= -0.2, "%s 날이 몸 오른쪽 바깥에 있다 (가장 안쪽일 때 x %.2f)" % [label, outmost])
		else:
			_expect(leg_gap >= 0.16, "%s 걷고 뛸 때 다리가 통을 지나가지 않는다 (가장 가까울 때 %.2fm)" % [label, leg_gap])
			_expect(worst_palm <= 0.04, "%s 손바닥이 위 손잡이를 덮는다 (가장 멀 때 %.3fm)" % [label, worst_palm])
	anim.speed_scale = 1.0
	player.debug_carry(-1)
	await get_tree().process_frame
	_expect(not rig.is_shown(ItemData.Tool.HOE), "빈손이면 도구가 보이지 않는다")
	var gm: MeshInstance3D = rig._grip_mi
	_expect(gm != null and gm.get_blend_shape_value(rig._grip_idx.x) == 0.0, "빈손이면 손을 편다")
	player.debug_carry(ItemData.Tool.ROD)
	await get_tree().process_frame
	_expect(gm != null and gm.get_blend_shape_value(rig._grip_idx.x) == 1.0 and gm.get_blend_shape_value(rig._grip_idx.y) == 0.0,
		"낚싯대를 들면 오른손만 쥔다")
	player.debug_action(&"swing", ItemData.Tool.HOE, rig.timing(&"swing").y * 0.6)
	await sk.skeleton_updated
	_expect(gm != null and gm.get_blend_shape_value(rig._grip_idx.y) > 0.5, "두 손으로 휘두를 때는 왼손도 쥔다 (%.2f)" % (gm.get_blend_shape_value(rig._grip_idx.y) if gm else -1.0))
	player.debug_carry(-1)
	await get_tree().process_frame


## 쥔 손 블렌드 셰이프: 손 뼈 공간에서 손가락 끝이 손바닥 앞으로 말려 오고, 손 밖은 그대로.
func _check_grip_shape(sk: Skeleton3D) -> void:
	var mi: MeshInstance3D = null
	for m: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if m.mesh and m.mesh.get_blend_shape_count() > 0:
			mi = m
	_expect(mi != null, "모델 메시에 쥔 손 블렌드 셰이프가 있다")
	if mi == null:
		return
	var mesh := mi.mesh as ArrayMesh
	var base := mesh.surface_get_arrays(0)
	var shapes := mesh.surface_get_blend_shape_arrays(0)
	var v0: PackedVector3Array = base[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = base[Mesh.ARRAY_BONES]
	var per := bones.size() / v0.size()
	for side in ["Right", "Left"]:
		var shape_i := 0 if side == "Right" else 1
		var v1: PackedVector3Array = shapes[shape_i][Mesh.ARRAY_VERTEX]
		var bi := -1
		for b in mi.skin.get_bind_count():
			if mi.skin.get_bind_name(b) == side + "Hand":
				bi = b
		var bind := mi.skin.get_bind_pose(bi)
		var stray := 0
		var tip := -1
		for i in v0.size():
			var on_hand := false
			for k in per:
				on_hand = on_hand or bones[i * per + k] == bi
			if not on_hand and v0[i].distance_to(v1[i]) > 0.0001:
				stray += 1
			if on_hand and (tip < 0 or (bind * v0[i]).y > (bind * v0[tip]).y):
				tip = i
		var a := bind * v0[tip]
		var b2 := bind * v1[tip]
		_expect(stray == 0, "%s 쥔 손: 손 밖 정점은 그대로 (%d개 움직임)" % [side, stray])
		_expect(b2.y < HandGrip.KNUCKLE + 0.01 and b2.z < HandGrip.MID_Z - HandGrip.RADIUS and b2.distance_to(a) > 0.08,
			"%s 쥔 손: 손가락 끝이 손바닥 앞으로 말려 온다 (%s → %s)" % [side, a, b2])


## 낚는 자세: 대를 앞으로 내밀어 들고(손은 손잡이에), 입질에 대가 휘어도 손에서 빠지지 않는다.
func _check_rod_fishing(rig: ToolRig, sk: Skeleton3D, vis: Node3D, anim: AnimationPlayer) -> void:
	var label := "낚는 자세"
	var tool := ItemData.Tool.ROD
	rig.set_rod_fishing(true)
	anim.speed_scale = 1.0
	anim.play("idle", 0.0)
	for i in 40:
		await get_tree().process_frame
	var worst_right := 0.0
	var worst_palm := 0.0
	var ahead := INF
	var rise := {0.0: INF, 0.75: INF}
	for bend: float in [0.0, 0.75]:
		rig.set_rod_bend(bend)
		var a := anim.get_animation("idle")
		for i in 8:
			anim.play("idle", 0.0)
			anim.seek(a.length * i / 8.0, true)
			anim.speed_scale = 0.0
			await sk.skeleton_updated
			var grip := vis.to_local(rig.grip_targets()[0].global_position)
			worst_right = maxf(worst_right, _bone(sk, vis, "RightHand").distance_to(grip))
			worst_palm = maxf(worst_palm, rig.palm_point(ToolRig.TOOLS[tool]["carry_palm"]).distance_to(rig.handle_point()))
			var tip := rig.tool_tip(tool)
			ahead = minf(ahead, tip.z - grip.z)
			rise[bend] = minf(rise[bend], tip.y - grip.y)
	_expect(worst_right <= 0.07, "%s 오른손이 손잡이에 붙어 있다 (가장 멀 때 %.3fm)" % [label, worst_right])
	_expect(worst_palm <= 0.05, "%s 손바닥이 손잡이를 감싼다 (가장 멀 때 %.3fm)" % [label, worst_palm])
	_expect(ahead >= 0.6 and rise[0.0] >= 0.5, "%s 대를 앞으로 내밀어 든다 (앞 %.2fm, 위 %.2fm)" % [label, ahead, rise[0.0]])
	_expect(rise[0.75] >= 0.1 and rise[0.75] < rise[0.0] - 0.1, "%s 입질에 대 끝이 휘어 내려가도 손보다 위 (%.2fm)" % [label, rise[0.75]])
	rig.set_rod_bend(0.0)
	rig.set_rod_fishing(false)
	anim.speed_scale = 1.0
	for i in 30:
		await get_tree().process_frame


## 동작을 1배속으로 틀며 땅에 닿은 발(가장 낮은 5cm 안)이 뒤로 가는 속도의 중앙값을 잰다.
func _check_foot_speed(label: String, path: String, anim_name: String, configured: float) -> void:
	var root: Node3D = (load(path) as PackedScene).instantiate()
	add_child(root)
	var sk: Skeleton3D = root.find_child("Skeleton3D", true, false)
	var anim: AnimationPlayer = root.find_child("AnimationPlayer", true, false)
	if not anim.has_animation(anim_name):
		_expect(false, "%s: %s 동작이 없다" % [label, anim_name])
		root.queue_free()
		return
	var a := anim.get_animation(anim_name)
	anim.play(anim_name)
	var n := 240
	var samples := []
	var low := INF
	for i in n + 1:
		anim.seek(a.length * i / n, true)
		var frame := {}
		for f in ["RightFoot", "LeftFoot"]:
			var p := root.to_local(sk.to_global(sk.get_bone_global_pose(sk.find_bone(f)).origin))
			frame[f] = p
			low = minf(low, p.y)
		samples.append(frame)
	var speeds := []
	for i in range(1, samples.size()):
		for f in ["RightFoot", "LeftFoot"]:
			var p: Vector3 = samples[i][f]
			if p.y < low + 0.05:
				speeds.append(-(p.z - samples[i - 1][f].z) / (a.length / n))
	speeds.sort()
	var measured: float = speeds[speeds.size() / 2] if not speeds.is_empty() else 0.0
	_expect(absf(measured - configured) <= configured * 0.15, "%s 재생 속도가 발 속도와 맞다 (설정 %.2f, 실제 %.2fm/s)" % [label, configured, measured])
	root.queue_free()


func _bone(sk: Skeleton3D, vis: Node3D, name: String) -> Vector3:
	return vis.to_local(sk.to_global(sk.get_bone_global_pose(sk.find_bone(name)).origin))


func _expect(ok: bool, what: String) -> void:
	_checks += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failures.append(what)
