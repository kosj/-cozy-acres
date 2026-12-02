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

	# 캡처는 항상 새 게임 상태에서 찍는다(저장 파일 무시).
	var save_path := SaveGame.SLOT_PATH % 0
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	var farm: Node = load("res://scenes/farm.tscn").instantiate()
	add_child(farm)
	await get_tree().process_frame
	if args.has("demo"):
		_build_demo(farm)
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

	if args.has("shop"):
		EventBus.open_shop.emit()
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var out: String = args.get("out", "user://screenshot.png")
	img.save_png(out)
	print("saved ", out, " ", img.get_size())
	get_tree().quit()


## 여러 성장 단계의 작물과 젖은 흙을 깔아 화면 확인용 농장을 만든다.
func _build_demo(farm: Node) -> void:
	var grid: FarmGrid = farm.get_node("FarmGrid")
	var data := {"cells": {}, "debris": {}}
	var crops := [&"turnip", &"carrot", &"potato"]
	for row in 3:
		var crop := ItemDB.crop(crops[row])
		for x in 6:
			var age := mini(x, crop.total_days())
			data["cells"]["%d,%d" % [2 + x, 2 + row]] = {"tilled": true, "watered": x % 2 == 0, "crop": String(crops[row]), "age": age}
	for x in 4:
		data["cells"]["%d,6" % (2 + x)] = {"tilled": true, "watered": x < 2, "crop": "", "age": 0}
	for p in [[11, 3, "stone"], [12, 7, "twig"], [9, 9, "weed"], [13, 2, "weed"], [10, 6, "stone"]]:
		data["debris"]["%d,%d" % [p[0], p[1]]] = p[2]
	grid.from_dict(data)
	var player: Player = farm.get_node("Player")
	player.global_position = Player.cell_center(Vector2i(5, 7))
	player.facing = Vector3.FORWARD
	Inventory.add_item(&"turnip", 6)
	Inventory.add_item(&"carrot_seeds", 5)
