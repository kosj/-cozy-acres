extends Node
## 무엇이 프레임을 잡아먹나: 장소 하나를 띄워 그림을 셰이더·모델 종류별로 묶고, 한 묶음씩 숨겨 가며
## 프레임 시간이 얼마나 주는지 잰다. 설정(그림자·빛 번짐·MSAA·쥔 손 블렌드 셰이프)도 하나씩 꺼 본다.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 960x540 res://tests/perf_breakdown.tscn -- \
##       --location=farm [--at=x,z] [--quality=medium] [--seconds=2]
## 이 컴퓨터는 소프트웨어 렌더러라 절대값은 의미 없고, 묶음끼리의 비율(픽셀·정점 일의 몫)을 본다.
## 결과: BREAKDOWN 줄(아끼는 시간 큰 순), 끝에 BASE 줄.

var _vp: RID
var _secs := 2.0


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Locale.set_language("ko", false)
	var save_path := SaveGame.SLOT_PATH % 0
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	Quality.auto_adjust = false
	var q: String = args.get("quality", "medium")
	Quality.apply(Quality.NAMES[q])
	_secs = float(args.get("seconds", "2"))
	var location: String = args.get("location", "farm")
	HandGrip.disabled = args.has("open_hand")
	var scene: Node = load("res://scenes/%s.tscn" % location).instantiate()
	add_child(scene)
	await get_tree().process_frame
	Quality.set_process(false)
	# --scale=1 → 3D 해상도 고정, --no_msaa → MSAA 끔(소프트웨어 렌더러에서 MSAA 는 실제 기기와 너무 다르다)
	if args.has("scale"):
		get_viewport().scaling_3d_scale = float(args["scale"])
	if args.has("no_msaa"):
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	var player: Node3D = scene.get_node("Player")
	if args.has("at"):
		var xz: PackedStringArray = args["at"].split(",")
		player.global_position = Vector3(float(xz[0]), 0.0, float(xz[1]))
		scene.get_node("CameraRig").global_position = player.global_position
	if args.has("hold"):
		Inventory.select(0)
	GameClock.minutes = int(float(args.get("hour", "10")) * 60.0)
	GameClock.running = false
	for dl in scene.find_children("*", "", true, false):
		if dl.has_method("night_amount"):
			dl.call("update", GameClock.get_day_fraction())
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	await get_tree().create_timer(1.5).timeout
	# 묶기
	var groups := {}
	for gi: GeometryInstance3D in scene.find_children("*", "GeometryInstance3D", true, false):
		if not gi.is_visible_in_tree():
			continue
		var key := _key(gi)
		if args.has("only") and not key.contains(args["only"]):
			continue
		if not groups.has(key):
			groups[key] = []
		groups[key].append(gi)
	if args.has("counts"):
		# 그림 수만: 묶음별 삼각형(본 화면+그림자)과 그리기 수
		var c0 := await _measure()
		for key: String in groups:
			for gi: GeometryInstance3D in groups[key]:
				gi.visible = false
			var c := await _measure()
			for gi: GeometryInstance3D in groups[key]:
				gi.visible = true
			print("COUNT prims=%-7d draws=%-4d n=%-4d %s" % [c0[2] - c[2], c0[1] - c[1], groups[key].size(), key])
		print("COUNT_BASE prims=%d draws=%d" % [c0[2], c0[1]])
		# 2D(HUD 등 CanvasLayer)
		var layers: Array = []
		for cl in get_tree().root.find_children("*", "CanvasLayer", true, false):
			if (cl as CanvasLayer).visible:
				layers.append(cl)
				(cl as CanvasLayer).visible = false
		var c2 := await _measure()
		for cl in layers:
			cl.visible = true
		print("COUNT_2D draws=%d (CanvasLayer %d개)" % [c0[1] - c2[1], layers.size()])
		for cl: CanvasLayer in layers:
			cl.visible = false
			var c3 := await _measure()
			cl.visible = true
			print("COUNT_LAYER draws=%-4d %s" % [c0[1] - c3[1], cl.get_path()])
		# HUD 안: 보이는 Control 을 깊이 3까지 하나씩 숨겨 그리기 수 차이
		var hud := scene.get_node_or_null("HUD")
		if hud:
			await _hud_draws(hud, c0[1], 0)
		var light: DirectionalLight3D = scene.find_children("*", "DirectionalLight3D", true, false)[0]
		light.shadow_enabled = false
		var c4 := await _measure()
		light.shadow_enabled = true
		print("COUNT_SHADOW draws=%d prims=%d" % [c0[1] - c4[1], c0[2] - c4[2]])
		get_tree().quit()
		return
	if args.has("noise"):
		var ms: Array[float] = []
		var last: Array = []
		for i in int(args.get("noise_n", "6")):
			last = await _measure()
			ms.append(last[0])
			print("NOISE ", last)
		ms.sort()
		print("FRAME location=%s hour=%s median_ms=%.1f draws=%d prims=%d" % [location, args.get("hour", "10"), ms[ms.size() / 2], last[1], last[2]])
		get_tree().quit()
		return
	var base := await _measure()
	var rows: Array = []
	var repeat := int(args.get("repeat", "1"))
	var keys: Array = []
	for r in repeat:
		keys.append_array(groups.keys())
	for key: String in keys:
		var list: Array = groups[key]
		# 화면에도 그림자에도 안 그려지는 묶음은 건너뛴다
		for gi: GeometryInstance3D in list:
			gi.visible = false
		await get_tree().process_frame
		await get_tree().process_frame
		var d_off := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		for gi: GeometryInstance3D in list:
			gi.visible = true
		await get_tree().process_frame
		await get_tree().process_frame
		if RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME) == d_off:
			continue
		for gi: GeometryInstance3D in list:
			gi.visible = false
		var t := await _measure()
		for gi: GeometryInstance3D in list:
			gi.visible = true
		# 앞뒤 기준을 다시 재 평균(시간에 따라 흔들리는 몫을 지운다)
		var b2 := await _measure()
		var b: float = (base[0] + b2[0]) * 0.5
		base = b2
		rows.append([b - t[0], key, list.size(), base[1] - t[1], base[2] - t[2]])
	# 2D 화면(HUD): 그리기 수가 많다
	var hud_node := scene.get_node_or_null("HUD") as CanvasLayer
	if hud_node and (not args.has("only") or args["only"] == "hud"):
		hud_node.visible = false
		var th := await _measure()
		hud_node.visible = true
		var bh := await _measure()
		rows.append([(base[0] + bh[0]) * 0.5 - th[0], "[2D] HUD", 1, base[1] - th[1], 0])
		base = bh
	# 설정
	var light: DirectionalLight3D = scene.find_children("*", "DirectionalLight3D", true, false)[0]
	light.shadow_enabled = false
	var t2 := await _measure()
	light.shadow_enabled = true
	rows.append([base[0] - t2[0], "[설정] 그림자", 0, base[1] - t2[1], base[2] - t2[2]])
	var env: Environment = null
	for we in scene.find_children("*", "WorldEnvironment", true, false):
		env = (we as WorldEnvironment).environment
	if env == null:
		env = get_viewport().world_3d.environment
	if env and env.glow_enabled:
		env.glow_enabled = false
		var t3 := await _measure()
		env.glow_enabled = true
		rows.append([base[0] - t3[0], "[설정] 빛 번짐", 0, 0, 0])
	var msaa := get_viewport().msaa_3d
	if msaa != Viewport.MSAA_DISABLED:
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		var t4 := await _measure()
		get_viewport().msaa_3d = msaa
		rows.append([base[0] - t4[0], "[설정] MSAA", 0, 0, 0])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r: Array in rows:
		print("BREAKDOWN %6.1f%% %8.1fms  %-55s n=%-4d draws=%-4d prims=%d" % [100.0 * r[0] / base[0], r[0], r[1], r[2], r[3], r[4]])
	print("BASE location=%s quality=%s frame_ms=%.1f draws=%d prims=%d" % [location, q, base[0], base[1], base[2]])
	get_tree().quit()


func _hud_draws(n: Node, base_draws: int, depth: int) -> void:
	for c in n.get_children():
		if not (c is CanvasItem) or not (c as CanvasItem).visible:
			continue
		(c as CanvasItem).visible = false
		var m := await _measure()
		(c as CanvasItem).visible = true
		var d: int = base_draws - m[1]
		if d >= 3:
			print("COUNT_HUD %s draws=%-4d %s (%s)" % ["  ".repeat(depth), d, c.name, c.get_class()])
			if depth < 3:
				await _hud_draws(c, base_draws, depth + 1)


## 묶음 이름: 셰이더 파일 또는 모델 폴더/파일
func _key(gi: GeometryInstance3D) -> String:
	var mat: Material = gi.material_override
	if mat == null and gi is MeshInstance3D:
		var mi := gi as MeshInstance3D
		if mi.mesh and mi.mesh.get_surface_count() > 0:
			mat = mi.get_active_material(0)
	var mesh: Resource = null
	if gi is MeshInstance3D:
		mesh = (gi as MeshInstance3D).mesh
	elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh:
		mesh = (gi as MultiMeshInstance3D).multimesh.mesh
		if mat == null and mesh and mesh.get_surface_count() > 0:
			mat = mesh.surface_get_material(0)
	var kind := gi.get_class().replace("Instance3D", "")
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader:
		return "%s shader:%s" % [kind, (mat as ShaderMaterial).shader.resource_path.get_file()]
	var src := ""
	if mesh and not mesh.resource_path.is_empty():
		src = mesh.resource_path.get_base_dir().get_file() + "/" + mesh.resource_path.get_file().get_slice("::", 0)
	else:
		# 모델 씬 안의 메시: 씬 파일 이름
		var n: Node = gi
		while n and n.scene_file_path.is_empty():
			n = n.get_parent()
		src = n.scene_file_path.get_file() if n else gi.name
	return "%s %s" % [kind, src]


## [프레임 ms, 그리기 수, 삼각형 수]
func _measure() -> Array:
	for i in 3:
		await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	var last := t0
	var frames := 0
	var draws := 0
	var prims := 0
	var times: Array[float] = []
	while Time.get_ticks_usec() - t0 < _secs * 1e6 or frames < 7:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		frames += 1
		draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	times.sort()
	return [times[times.size() / 2], draws / frames, prims / frames]
