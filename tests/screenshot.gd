extends Node
## 화면 캡처 도구. 아트·조명 확인과 기기 크기별 UI 확인에 쓴다.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##       res://tests/screenshot.tscn -- --out=/tmp/shot.png --time=10:00 [--touch] [--quality=low] [--env=속성:값,...]
## 지정한 시각으로 맞추고 1.5초 기다린 뒤 화면을 PNG로 저장하고 끝낸다.

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"

	if args.has("touch"):
		Platform.is_touch = true
	if args.has("quality"):
		Quality.apply({"low": Quality.Preset.LOW, "medium": Quality.Preset.MEDIUM, "high": Quality.Preset.HIGH}[args["quality"]])

	var farm: Node = load("res://scenes/farm.tscn").instantiate()
	add_child(farm)
	await get_tree().process_frame
	if args.has("touch"):
		EventBus.input_mode_changed.emit(true)
	if args.has("time"):
		var hm: PackedStringArray = args["time"].split(":")
		var minutes := int(hm[0]) * 60 + int(hm[1])
		if minutes < GameClock.DAY_START_MINUTES:
			minutes += 24 * 60
		GameClock.minutes = minutes
		EventBus.time_changed.emit(minutes)
	GameClock.running = false
	# --env=속성:값,... 으로 Environment 값을 덮어써서 조명 실험을 할 수 있다(예: --env=ambient_light_energy:0).
	if args.has("env"):
		await get_tree().process_frame
		farm.set_process(false)
		var env: Environment = farm.get_node("WorldEnvironment").environment
		for pair: String in args["env"].split(","):
			var kv := pair.split(":")
			env.set(kv[0], str_to_var(kv[1]))

	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var out: String = args.get("out", "user://screenshot.png")
	img.save_png(out)
	print("saved ", out, " ", img.get_size())
	get_tree().quit()
