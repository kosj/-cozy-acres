extends SceneTree
## 나눈 웹 묶음이 완전한지 확인한다. 내보낸 기본 묶음(index.pck)으로 게임을 띄우고,
## 마을 묶음(town.pck)을 로컬 폴더에서 얹은 뒤 농장 → 마을로 가서 건물·소품·주민 모델이 모두 불러와지는지 본다.
##   godot --headless --main-pack build/web/index.pck --script <저장소>/tests/packs_test.gd -- --pack-dir=build/web
## 받는 중 화면(농장 + 진행률 쪽지)을 찍으려면(화면 있는 실행): -- --pack-dir=build/web --pack-delay=3 --shot=/tmp/wait.png
## 기본 묶음에 마을 에셋이 섞여 있거나(나누기 실패), 마을 묶음에 빠진 파일이 있으면 종료 코드 1.

const TOWN_MODELS := [
	"res://assets/models/buildings/bld_general_store.glb", "res://assets/models/buildings/bld_cottage_a.glb",
	"res://assets/models/buildings/bld_cottage_b.glb", "res://assets/models/props/prop_fountain.glb",
	"res://assets/models/props/prop_lamp_post.glb",
	"res://assets/models/props/prop_notice_board.glb", "res://assets/models/props/prop_seed_stand.glb",
]

var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cp: Node = root.get_node("ContentPacks")
	var world: Node = root.get_node("World")
	root.get_node("Locale").call("set_language", "ko", false)
	_expect(not ResourceLoader.exists(TOWN_MODELS[0]), "기본 묶음에는 마을 에셋이 없다")
	_expect(not cp.is_ready(&"town"), "시작할 때 마을 묶음은 아직 준비되지 않았다")
	_expect(ResourceLoader.exists("res://assets/models/trees/tree_oak.glb"), "공용 에셋(나무)은 기본 묶음에 있다")
	_expect(ResourceLoader.exists("res://assets/models/props/prop_signpost.glb"), "표지판은 농장에도 쓰므로 기본 묶음에 있다")
	_expect(ResourceLoader.exists("res://assets/models/props/prop_bench.glb"), "벤치는 농장 연못가에도 쓰므로 기본 묶음에 있다")

	world.auto_continue = true
	var farm: Node = load("res://scenes/farm.tscn").instantiate()
	root.add_child(farm)
	current_scene = farm
	for i in 5:
		await process_frame
	_expect(farm.get_node_or_null("Props/Pond/Dock") != null and farm.get_node_or_null("Props/Pond/Bench") != null,
		"농장 연못(잔교·벤치)이 기본 묶음만으로 만들어진다")
	# 묶음을 다 얹기 전에 마을 길목에 들어서면 화면을 막지 않고 농장에 머문다(진행률 알림).
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.trim_prefix("--shot=")
	if not cp.is_ready(&"town"):
		# 길목에 들어선다: 농장에 머물다가, 다 받았을 때 아직 길목에 서 있으면 바로 마을로 넘어간다.
		var player: Node3D = farm.get_node("Player")
		player.global_position = (farm.get_node("ToTown") as Node3D).global_position
		for i in 3:
			await physics_frame
		await process_frame
		_expect(world.location == &"farm" and not world.is_busy() and not paused, "묶음이 덜 왔으면 화면을 막지 않고 농장에 머문다")
		if not shot.is_empty():
			await create_timer(1.0, true).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(shot)
			print("saved ", shot)
		var waited := 0.0
		while world.location != &"town" and waited < 30.0:
			await create_timer(0.1, true).timeout
			waited += 0.1
		_expect(world.location == &"town", "다 받았을 때 길목에 서 있으면 바로 마을로 넘어간다")
		while world.is_busy():
			await process_frame
	else:
		await world.travel(&"town", &"from_farm")
	for i in 10:
		await process_frame
	_expect(cp.is_ready(&"town"), "마을 묶음을 얹었다")
	_expect(world.location == &"town", "마을로 넘어갔다 (%s)" % world.location)
	for path: String in TOWN_MODELS:
		var ok := ResourceLoader.exists(path)
		var scene: PackedScene = load(path) if ok else null
		var inst: Node = scene.instantiate() if scene else null
		_expect(inst != null, "불러옴: %s" % path.get_file())
		if inst:
			inst.free()
	var town: Node = world.current_scene()
	for npc in town.get_node("Npcs").get_children():
		_expect(npc.find_child("Skeleton3D", true, false) != null, "%s 모델(뼈대 포함)을 불러왔다" % npc.name)
	var residents := 0
	for f in ResourceLoader.list_directory("res://data/npcs"):
		if f.trim_suffix(".remap").ends_with(".tres"):
			residents += 1
	_expect(residents >= 6 and town.get_node("Npcs").get_child_count() == residents, "주민 %d명 (%d)" % [residents, town.get_node("Npcs").get_child_count()])

	print("묶음 검사 통과" if _failures.is_empty() else "묶음 검사 실패: %d건" % _failures.size())
	quit(0 if _failures.is_empty() else 1)


func _expect(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)
