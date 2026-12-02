extends Node
## 성능 측정: 장소 하나를 띄워 몇 초 돌리며 프레임 시간·그리기 수·삼각형 수를 잰다.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 res://tests/perf_probe.tscn -- \
##       --location=farm --quality=low --seconds=4 [--no-shadows] [--no-grass] [--no-glow] [--scale=0.7] [--at=x,z]
## 이 컴퓨터의 GPU(소프트웨어 렌더러)는 휴대폰과 다르므로 절대값이 아니라 설정끼리 비교하는 데 쓴다.
## 결과는 한 줄: PERF location=… quality=… frame_ms=… cpu_ms=… gpu_ms=… draws=… prims=… objects=…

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
	Quality.apply({"low": Quality.Preset.LOW, "medium": Quality.Preset.MEDIUM, "high": Quality.Preset.HIGH}[q])
	if args.has("scale"):
		get_viewport().scaling_3d_scale = float(args["scale"])
	var location: String = args.get("location", "farm")
	var scene: Node = load("res://scenes/%s.tscn" % location).instantiate()
	add_child(scene)
	await get_tree().process_frame
	# 시작할 때 도는 자동 품질 낮추기는 끈다(설정끼리 비교하려고).
	Quality.set_process(false)
	if args.has("at"):
		var xz: PackedStringArray = args["at"].split(",")
		var p: Node3D = scene.get_node("Player")
		p.global_position = Vector3(float(xz[0]), 0.0, float(xz[1]))
		scene.get_node("CameraRig").global_position = p.global_position
	GameClock.minutes = 10 * 60
	if args.has("no-shadows"):
		for l in scene.find_children("*", "DirectionalLight3D", true, false):
			(l as DirectionalLight3D).shadow_enabled = false
	if args.has("no-grass"):
		for g in scene.find_children("*", "MultiMeshInstance3D", true, false):
			if String(g.name).to_lower().contains("grass") or String(g.get_parent().name).to_lower().contains("grass"):
				g.visible = false
	if args.has("no-glow"):
		for we in scene.find_children("*", "WorldEnvironment", true, false):
			(we as WorldEnvironment).environment.glow_enabled = false
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	await get_tree().create_timer(1.0).timeout
	var seconds := float(args.get("seconds", "4"))
	var frames := 0
	var t0 := Time.get_ticks_usec()
	var cpu := 0.0
	var gpu := 0.0
	var proc := 0.0
	while Time.get_ticks_usec() - t0 < seconds * 1e6:
		await get_tree().process_frame
		frames += 1
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0 + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var elapsed := (Time.get_ticks_usec() - t0) / 1e6
	var rs := RenderingServer
	var flags := PackedStringArray()
	for f in ["no-shadows", "no-grass", "no-glow", "scale", "at"]:
		if args.has(f):
			flags.append(f + ("=" + args[f] if args[f] != "1" else ""))
	print("PERF location=%s quality=%s %s frame_ms=%.1f script_ms=%.2f render_cpu_ms=%.2f render_gpu_ms=%.2f draws=%d prims=%d objects=%d" % [
		location, q, ",".join(flags), elapsed * 1000.0 / frames, proc / frames, cpu / frames, gpu / frames,
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
	])
	get_tree().quit()
