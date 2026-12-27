extends Node
## 화면 캡처 도구. 아트·조명 확인과 기기 크기별 UI 확인에 쓴다.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##       res://tests/screenshot.tscn -- --out=/tmp/shot.png --time=10:00 [--touch] [--quality=low] [--env=속성:값,...]
##       [--location=town] [--at=x,z] [--rain] [--talk=npc_id] [--zoom=거리]
##       [--step=튜토리얼 단계 id] [--deliver] [--emptycan] [--greenhouse=built|pending]
##       [--lang=ko|en] [--shop] [--ui=summary|faint|social|confirm|choose|toast|board|upgrades|bag|ship|journal|chest|crafts]
## 지정한 시각으로 맞추고 1.5초 기다린 뒤 화면을 PNG로 저장하고 끝낸다.

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"

	# --lang=ko|en (없으면 ko). 설정 파일에는 남기지 않는다.
	Locale.set_language(args.get("lang", "ko"), false)
	Quality.auto_adjust = false  # 화면 캡처는 늘 같은 품질로
	# --fast → 기다리는 동안 그리지 않고 마지막 몇 프레임만 그린다(GPU 없는 컴퓨터에서 몇 배 빠르다).
	# 그리지 않은 프레임은 아주 짧으므로 --fixed-fps 60 과 함께 쓴다. GPU 파티클을 쓰게 되면 이 옵션은 빼야 한다(그린 프레임에서만 움직인다).
	var fast := args.has("fast")
	if fast:
		RenderingServer.render_loop_enabled = false
	# --open_hand → 쥔 손 블렌드 셰이프 없이(손을 편 예전 모습, 비교용)
	HandGrip.disabled = args.has("open_hand")
	# --no_icon_cache → 먹선 그림을 굽지 않고 선으로(비교용)
	InkIcon.cache_enabled = not args.has("no_icon_cache")
	if args.has("touch"):
		Platform.is_touch = true
	if args.has("quality"):
		Quality.apply({"low": Quality.Preset.LOW, "medium": Quality.Preset.MEDIUM, "high": Quality.Preset.HIGH}[args["quality"]])

	# 캡처는 항상 새 게임 상태에서 찍는다(저장 파일 무시).
	var save_path := SaveGame.SLOT_PATH % 0
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	if args.has("rain"):
		World.weather = World.RAIN
	if args.has("snow"):
		World.weather = World.SNOW
	var location: String = args.get("location", "farm")
	# --location=boot → 첫 화면(--save 를 주면 저장이 있는 것처럼, --newgame 이면 새 게임 확인)
	if location == "boot":
		if args.has("save"):
			SaveGame.save()
		var boot: Control = load("res://scenes/boot.tscn").instantiate()
		add_child(boot)
		if args.has("newgame"):
			await get_tree().process_frame
			boot.call("_ask_new")
		if args.has("credits"):
			await get_tree().process_frame
			boot.call("_open_credits")
		await get_tree().create_timer(0.8).timeout
		await _draw_again(fast)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args.get("out", "user://screenshot.png"))
		get_tree().quit()
		return
	# --intro → 첫 화면에서 "새 게임"을 고른 것처럼(첫 아침 할아버지의 편지)
	if args.has("intro"):
		World.intro_pending = true
	# --news=n_pet 등 → 기본 할 일을 마친 뒤 그 새 소식을 띄운 상태
	if args.has("news"):
		SaveGame._pending["tutorial"] = {"step_id": "done", "finished": true, "enabled": true, "flags": {"intro": true},
			"news_done": [], "news_now": String(args["news"])}
	# --day=N(+ --season) 은 장소를 만들기 전에 맞춘다(축제 장식·주민 일과가 날짜를 본다).
	if args.has("year"):
		GameClock.year = int(args["year"])
	if args.has("day"):
		GameClock.day = int(args["day"])
	if args.has("season"):
		GameClock.season = int(args["season"]) as GameClock.Season
	if args.has("time"):
		var hm0: PackedStringArray = args["time"].split(":")
		GameClock.minutes = int(hm0[0]) * 60 + int(hm0[1])
	Forage.on_new_day()  # 그날 채집물(장소를 만들 때 세운다)
	# --life → 강아지·마당 꾸미기·안 읽은 편지·아는 요리(농장 마을 살이 화면). --spouse=id → 결혼한 상태
	# --projects → 마을 가꾸기 셋을 다 지은 상태. --wedding=id → 오늘이 그 사람과의 혼례 날
	if args.has("life"):
		Pet.adopted = true
		Pet.set_name_index(0)
		Cooking.learn(&"potato_pancake")
		Mail.send(&"welcome", 0)
		var spots := {Vector2i(-11, -2): &"deco_jangdok", Vector2i(-9, 1): &"deco_pyeongsang", Vector2i(-9, -2): &"deco_lantern",
			Vector2i(-6, 0): &"deco_sotdae", Vector2i(-11, 4): &"deco_scarecrow", Vector2i(-3, 1): &"deco_cairn"}
		# --decor=gifts: 큰 주문 선물 네 가지
		if args.get("decor", "") == "gifts":
			spots = {Vector2i(11, 13): &"deco_pinwheels", Vector2i(15, 13): &"deco_lotus", Vector2i(12, 14): &"deco_mums", Vector2i(16, 13): &"deco_stonelamp"}
		for a: Vector2i in spots:
			Decorations.placed[a] = {"id": spots[a], "rot": 0}
	if args.has("spouse"):
		Romance.spouse = StringName(args["spouse"])
		Romance.married_on = 0
	if args.has("projects"):
		for id: StringName in TownProjects.ORDER:
			TownProjects.finished[id] = -1
	if args.has("wedding"):
		for id: StringName in Relationships.npcs:
			Relationships.met[id] = true
		Romance.partner = StringName(args["wedding"])
		Romance.engaged = true
		Romance.wedding_day = GameClock.total_days()
	var farm: Node = load("res://scenes/%s.tscn" % location).instantiate()
	add_child(farm)
	await get_tree().process_frame
	if args.has("demo"):
		_build_demo(farm)
	# --clean: 할 일 꼬리표를 숨긴다(홍보용 화면)
	# --nohud → 화면 정보 없이(첫 화면 배경용)
	if args.has("nohud"):
		# 밭 칸 커서도 그리지 않는다(카메라 층에서 뺀다)
		for c in farm.get_children():
			if c is VisualInstance3D and String(c.name).begins_with("TileCursor"):
				(c as VisualInstance3D).layers = 0
		var hud := farm.get_node_or_null("HUD")
		if hud:
			hud.visible = false
			for c in hud.find_children("*", "CanvasItem", false, false):
				(c as CanvasItem).visible = false
	# --step=go_town 등 → 튜토리얼을 그 단계로(길 안내 확인용). --deliver → 건넬 수 있는 게시판 부탁 하나
	if args.has("step"):
		for t in get_tree().get_nodes_in_group(&"tutorial"):
			for i in Tutorial.STEPS.size():
				if Tutorial.STEPS[i]["id"] == StringName(args["step"]):
					t.set("step", i)
			t.call("_refresh")
	if args.has("deliver"):
		for d in [1, 8]:
			GameClock.day = d
			Requests.on_new_day()
		Inventory.add_item(Requests.active[0]["item"], int(Requests.active[0]["count"]))
	# --greenhouse=built|pending → 온실을 다 지은(짓는 중인) 상태로
	if args.has("greenhouse"):
		if args["greenhouse"] == "pending":
			Buildings.pending[Buildings.GREENHOUSE] = 2
			Buildings.changed.emit()
		else:
			Journal.done[&"greenhouse"] = true  # 찍는 화면에 일지 보상 알림이 뜨지 않게
			Buildings.debug_build(Buildings.GREENHOUSE)
			# 온실 안에 여러 계절 작물(다 자란 것, 자라는 것)
			var grid: FarmGrid = farm.get_node("FarmGrid")
			var kinds := [&"tomato", &"strawberry", &"pumpkin", &"cauliflower", &"corn", &"carrot"]
			for z in range(Greenhouse.CELLS.position.y, Greenhouse.CELLS.end.y - 1):
				for x in range(Greenhouse.CELLS.position.x, Greenhouse.CELLS.end.x):
					var crop := ItemDB.crop(kinds[(z - Greenhouse.CELLS.position.y) % kinds.size()])
					var cell := Vector2i(x, z)
					grid.cells[cell] = {"tilled": true, "watered": x % 3 != 0, "crop": crop.id, "age": crop.total_days() if x % 2 == 0 else x - 4, "dead": false}
					grid._update_crop_visual(cell)
			grid._soil_dirty = true
	# --snowman=0..3 → 겨울 집 앞 눈더미·눈사람 단계(--season=3 --day=2 이상과 함께)
	# --lod=0 → 메시 LOD 를 끈다(비교용). 기본 1.0 픽셀.
	if args.has("lod"):
		get_viewport().mesh_lod_threshold = float(args["lod"])
	if args.has("snowman"):
		WinterDays.snowman = int(args["snowman"])
		WinterDays.changed.emit()
	# --emptycan → 빈 물뿌리개를 든다(물 채우기 길 안내 확인용)
	if args.has("emptycan"):
		for i in Inventory.HOTBAR_SIZE:
			var it := Inventory.item_at(i)
			if it and it.tool == ItemData.Tool.WATERING_CAN:
				Inventory.select(i)
		PlayerState.water = 0
		PlayerState.water_changed.emit(0, PlayerState.max_water)
	if args.has("clean"):
		for t in get_tree().get_nodes_in_group(&"tutorial"):
			t.set("finished", true)
			t.set("enabled", false)  # 새 소식 쪽지도 띄우지 않는다
			t.call("_refresh")
	if args.has("at"):
		var xz: PackedStringArray = args["at"].split(",")
		var p: Player = farm.get_node("Player")
		p.global_position = Vector3(float(xz[0]), 0.0, float(xz[1]))
		farm.get_node("CameraRig").global_position = p.global_position
	if args.has("zoom"):
		var rig: Node = farm.get_node("CameraRig")
		rig.distance = float(args["zoom"])
		rig.call("_apply_offset")
	# --cam=x,y,z:tx,ty,tz[:fov] → 게임 카메라 대신 이 자리에서 이 점을 본다(첫 화면 배경용)
	if args.has("cam"):
		var parts: PackedStringArray = args["cam"].split(":")
		var a := parts[0].split(",")
		var b := parts[1].split(",")
		var cam := Camera3D.new()
		cam.fov = float(parts[2]) if parts.size() > 2 else 40.0
		cam.far = 400.0
		farm.add_child(cam)
		cam.global_position = Vector3(float(a[0]), float(a[1]), float(a[2]))
		cam.look_at(Vector3(float(b[0]), float(b[1]), float(b[2])))
		cam.make_current()
	if args.has("touch"):
		EventBus.input_mode_changed.emit(true)
	if args.has("time"):
		var hm: PackedStringArray = args["time"].split(":")
		var minutes := int(hm[0]) * 60 + int(hm[1])
		if minutes < GameClock.DAY_START_MINUTES:
			minutes += 24 * 60
		GameClock.minutes = minutes
		EventBus.time_changed.emit(minutes)
		# 마을 사람을 그 시각에 있을 자리에 세운다.
		for npc in get_tree().get_nodes_in_group(Interactable.GROUP):
			if npc is Npc:
				npc.call("_plan_day")
	# --season=0~3 → 그 계절 풍경(SeasonLook). 0 봄, 1 여름, 2 가을, 3 겨울
	if args.has("season"):
		GameClock.season = int(args["season"]) as GameClock.Season
		SeasonLook.apply(GameClock.season)
	GameClock.running = false
	# --env=속성:값,... 으로 Environment 값을 덮어써서 조명 실험을 할 수 있다(예: --env=ambient_light_energy:0).
	if args.has("env"):
		await get_tree().process_frame
		farm.get_node("DayLighting").set_process(false)
		var env: Environment = farm.get_node("WorldEnvironment").environment
		for pair: String in args["env"].split(","):
			var kv := pair.split(":")
			env.set(kv[0], str_to_var(kv[1]))

	# --pose=동작:초[:도구[:방향]] → 플레이어를 그 동작의 그 순간에 멈춰 세운다(동작 확인용).
	# 예: --pose=swing:0.25, --pose=swing:0.31:pickaxe:east (방향: south 기본, north, east, west)
	if args.has("pose"):
		var parts: PackedStringArray = args["pose"].split(":")
		var player: Player = farm.get_node("Player")
		var tool := {"swing": ItemData.Tool.HOE, "water": ItemData.Tool.WATERING_CAN}.get(parts[0], -1) as int
		if parts.size() > 2:
			tool = ItemData.Tool.keys().find(parts[2].to_upper())
		player.set_process(false)
		player.set_physics_process(false)
		# 기본은 앞모습(카메라 쪽, 남쪽 +Z)
		var dirs := {"south": Vector3.BACK, "north": Vector3.FORWARD, "east": Vector3.RIGHT, "west": Vector3.LEFT}
		var dir: Vector3 = dirs.get(parts[3] if parts.size() > 3 else "south", Vector3.BACK)
		player.face_direction(dir)
		player.debug_action(StringName(parts[0]), tool, float(parts[1]))
	if args.has("shop"):
		EventBus.open_shop.emit()
	if args.has("talk"):
		var who: Npc = farm.get_node("Npcs/%s" % args["talk"])
		var dialogs := get_tree().get_first_node_in_group(&"dialogs")
		dialogs.call("show_dialogue", who.data, Dialogue.pick(who.data.id, "intro"), 1.0)
	# --interact=npc → 이미 아는 사이로 두고 말을 건다(고르기 창·축제 놀거리 확인용)
	if args.has("interact"):
		var who: Npc = farm.get_node("Npcs/%s" % args["interact"])
		Relationships.met[who.data.id] = true
		who.interact(farm.get_node("Player"))
	# --ui=summary|social|confirm|choose|toast → 그 창을 띄운 채 찍는다(UI 모습 확인용).
	if args.has("ui"):
		var dialogs := get_tree().get_first_node_in_group(&"dialogs")
		match args["ui"]:
			"summary":
				dialogs.call("show_day_summary", {
					"date": "봄 5일", "lines": [
						{"name": "순무", "count": 12, "subtotal": 420},
						{"name": "마늘", "count": 3, "subtotal": 180},
					], "total": 600, "money": 1240, "weather": "맑음", "tomorrow": "비",
				})
			"crop":
				# 축제에 낼 작물 고르기: --location=town --season=2 --day=22 --time=12 --ui=crop (수박 잔치는 --season=1 --day=20)
				for id: StringName in [&"potato", &"pumpkin", &"corn", &"watermelon"]:
					Inventory.add_item(id, 2)
				Inventory.select(0)
				(farm.get_node("Npcs/sol") as Npc).call("_festival_crop", dialogs, Festivals.today()["id"])
			"year":
				# 한 해를 보낸 새해 아침의 돌아보기 창
				GameClock.year = 2
				GameClock.season = GameClock.Season.SPRING
				GameClock.day = 1
				Journal.rewards_enabled = false
				for e: Array in [[&"strawberry", 214], [&"tomato", 180], [&"corn", 96], [&"pumpkin", 74], [&"turnip", 60]]:
					EventBus.item_shipped.emit(e[0], e[1])
				Journal.total_earned = 86420
				for f in [&"crucian_carp", &"carp", &"smelt"]:
					for k in 9:
						Fishing.record(f, 18 + k * 4)
				Requests.done_count = 17
				Cooking.cooked = {&"potato_pancake": 12, &"grilled_corn": 5}
				for id: StringName in Relationships.npcs:
					Relationships.met[id] = true
				Relationships.add_points(&"mira", 1700)
				Festivals.played = {"1:0": 0.92, "1:1": true, "1:3": 1.0}
				EventBus.show_year_review.emit(YearBook.review())
			"faint":
				dialogs.call("show_day_summary", {
					"date": "봄 6일", "passed_out": true, "lost": 124, "lines": [],
					"total": 0, "money": 1116, "weather": "비", "tomorrow": "맑음",
				})
			"social":
				Relationships.talk(&"mira")
				Relationships.met[&"bau"] = true
				dialogs.call("open_social")
			"confirm":
				dialogs.call("confirm", tr("오늘은 이만 잘까요?"), tr("잠자기"), tr("더 있기"))
			"choose":
				var npc := Relationships.npc(&"mira")
				dialogs.call("choose", npc, tr("어서 와요! 뭐가 필요해요?"), PackedStringArray([tr("물건 사기"), tr("이야기하기"), tr("선물하기")]))
			"menu":
				dialogs.call("open_menu")
			"settings":
				dialogs.call("open_settings")
			"mail":
				for id: StringName in [&"welcome", &"dodam_hello", &"recipe_potato_pancake", &"festival_flower"]:
					Mail.send(id, 0, ["yunseul"] if id == &"recipe_potato_pancake" else [])
				Mail.open_letter(Mail.inbox.size() - 1)
				dialogs.call("open_mail")
			"letter":
				Mail.send(&"recipe_potato_pancake", 0, ["yunseul"], {"recipe": &"potato_pancake"})
				dialogs.call("_letter", 0)
			"cooking":
				for r: StringName in [&"potato_pancake", &"grilled_corn", &"braised_carp", &"roasted_sweet_potato"]:
					Cooking.learn(r)
				Inventory.add_item(&"potato", 4)
				Inventory.add_item(&"sweet_potato", 1)
				Inventory.add_item(&"wood", 3)
				dialogs.call("open_cooking")
			"projects":
				PlayerState.money = 15000
				Inventory.add_item(&"wood", 22)
				TownProjects.given[&"flowers"] = {"money": 7000, "items": {&"fiber": 30}}
				dialogs.call("open_projects", Relationships.npc(&"sol"))
			"controls":
				dialogs.call("open_controls")
			"board":
				# 붙이는 날 둘을 지나 부탁 두 개, 하나는 건넬 수 있게
				for d in [1, 8]:
					GameClock.day = d
					Requests.on_new_day()
				Inventory.add_item(Requests.active[0]["item"], int(Requests.active[0]["count"]))
				# --year=2: 큰 주문도, 조금 모은 채로
				if GameClock.year >= 2:
					GameClock.day = 9
					Requests.on_new_day()
					var part: Dictionary = Requests.big["parts"][0]
					part["got"] = int(part["count"]) / 2
					Requests.big["parts"][2]["got"] = Requests.big["parts"][2]["count"]
					Inventory.add_item(part["item"], 5)
				dialogs.call("open_board")
			"bag", "ship":
				for id in [&"turnip", &"carrot", &"wood", &"stone", &"fiber", &"potato", &"garlic_seeds", &"strawberry", &"cauliflower", &"tomato_seeds", &"pumpkin"]:
					Inventory.add_item(id, 7)
				Inventory.swap(1, 9)
				if args["ui"] == "ship":
					var bin := World.current_scene().get_node_or_null("Props/ShippingBin")
					bin.call("ship_slot", 5)
					dialogs.call("open_bag", bin)
				else:
					dialogs.call("open_bag")
			"chest", "crafts":
				var chest := World.current_scene().get_node_or_null("Props/StorageChest")
				for id in [&"turnip", &"carrot", &"wood", &"stone", &"fiber", &"potato"]:
					Inventory.add_item(id, 9)
				chest.call("add", &"wood", 120)
				chest.call("add", &"stone", 45)
				chest.call("add", &"strawberry", 14)
				chest.call("add", &"garlic_seeds", 20)
				if args["ui"] == "chest":
					dialogs.call("open_chest", chest)
				else:
					PlayerState.money = 600
					dialogs.call("open_crafts", Relationships.npc(&"bau"))
			"journal":
				for id in [&"turnip", &"potato", &"carrot", &"strawberry", &"garlic"]:
					EventBus.item_shipped.emit(id, 12)
				Journal.add_sales(1240)
				for f in [&"crucian_carp", &"carp", &"smelt"]:
					Fishing.record(f, 24)
				dialogs.call("open_journal")
			"upgrades":
				PlayerState.money = 900
				Inventory.add_item(&"wood", 12)
				Inventory.add_item(&"stone", 4)
				PlayerState.tool_levels[&"axe"] = 2
				dialogs.call("open_upgrades", Relationships.npc(&"bau"))
			"buildings":
				PlayerState.money = 16000
				Inventory.add_item(&"wood", 40)
				Inventory.add_item(&"stone", 12)
				dialogs.call("open_buildings", Relationships.npc(&"bau"))
			"upgrades3":
				PlayerState.money = 3500
				Inventory.add_item(&"wood", 25)
				for id in [&"hoe", &"watering_can", &"axe"]:
					PlayerState.tool_levels[id] = 2
				PlayerState.tool_levels[&"pickaxe"] = 3
				dialogs.call("open_upgrades", Relationships.npc(&"bau"))
			"winter_shop":
				GameClock.season = GameClock.Season.WINTER
				Buildings.debug_build(Buildings.GREENHOUSE)
				PlayerState.money = 3000
				dialogs.call("open_shop")
			"toast":
				EventBus.toast.emit(tr("돈이 모자라요"))
				EventBus.prompt_changed.emit(tr("출하 상자"))
	# --fish=wait|reel → 연못 가에서 낚시하는 모습(기다리기 또는 감기 막대)
	if args.has("fish") and World.location == &"farm":
		var fp: Player = farm.get_node("Player")
		Inventory.add_item(Fishing.ROD, 1)
		for i in Inventory.SIZE:
			var it := Inventory.item_at(i)
			if it and it.tool == ItemData.Tool.ROD:
				Inventory.select(i)
		# 잔교 끝에서 연못 가운데를 보고 선다(--fish_shore → 동쪽 물가에서 서쪽을 보고)
		if args.has("fish_shore"):
			fp.global_position = FarmPond.edge_point(0.0, 0.5)
			fp.face_direction(Vector3.LEFT)
		else:
			fp.global_position = FarmPond.fishing_spot()
			fp.face_direction(FarmPond.dock_dir())
		farm.get_node("CameraRig").global_position = fp.global_position
		await get_tree().create_timer(0.3).timeout
		FishingSession.debug_wait = 0.4 if args["fish"] == "reel" else 99.0
		# --fish=hold → 낚싯대를 들고 서 있기만 한다(손에 쥔 모양 확인용)
		if args["fish"] != "hold":
			fp.use_tool()
		if args["fish"] == "reel":
			while fp.fishing and fp.fishing.state != FishingSession.State.BITE:
				await get_tree().process_frame
			fp.use_tool()
			await get_tree().create_timer(0.35).timeout
			fp.fishing.set_process(false)
	# --play=flower|melon|harvest|stars → 그 축제 놀이를 봇이 하는 모습(--after=초, 날짜는 --season --day --time 으로)
	if args.has("play"):
		await get_tree().create_timer(0.5).timeout
		var fp: Player = farm.get_node("Player")
		var game := FestivalGame.begin(fp, StringName(args["play"]), ItemDB.item(StringName(args.get("item", "potato"))))
		add_child(preload("res://tests/festival_bot.gd").new(game, float(args.get("skill", "1"))))
		await get_tree().create_timer(maxf(float(args.get("after", "5")) - 1.5, 0.0)).timeout
	await get_tree().create_timer(1.5).timeout
	await _draw_again(fast)
	# --toast=글|글 → 알림을 띄운다(쌓이는 모습)
	if args.has("toast"):
		EventBus.toast.emit("")
		for t: String in args["toast"].split("|"):
			EventBus.toast.emit(tr(t))
		await get_tree().create_timer(0.5).timeout
		await _draw_again(fast)
	# --quiet → 알림 글(토스트)을 지운다(홍보용 화면). 찍기 바로 전에 한다(그 전에 뜬 알림까지).
	if args.has("quiet"):
		for c: Dictionary in EventBus.toast.get_connections():
			EventBus.toast.disconnect(c["callable"])
		for n in get_tree().root.find_children("*", "Control", true, false):
			if not ("_toast" in n):
				continue
			var t: Variant = n.get("_toast")
			if t is CanvasItem:
				(t as CanvasItem).visible = false
		await get_tree().process_frame
	# --confetti → 혼례 꽃가루를 뿌린다(--wedding 과 함께, 혼례 대사를 기다리지 않고)
	if args.has("confetti") and farm.has_method("_confetti"):
		# --confetti=N → N번 뿌린다(조금씩 시간을 두고)
		for i in maxi(1, int(args["confetti"])):
			farm.call("_confetti")
			await get_tree().create_timer(0.25).timeout
		await get_tree().create_timer(float(args.get("confetti_wait", "0.4"))).timeout
	# --frames=N --every=K → 화면 N장을 K프레임마다 찍는다(움직이는 표지용). --out 은 %03d 를 넣은 경로.
	# 시간이 일정하게 흐르도록 godot 을 --fixed-fps 60 으로 띄운다.
	if args.has("frames"):
		var every := int(args.get("every", "6"))
		var pattern: String = args.get("out", "user://frame_%03d.png")
		for f in int(args["frames"]):
			for k in every:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(pattern % f)
		print("saved %d frames" % int(args["frames"]))
		get_tree().quit()
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var out: String = args.get("out", "user://screenshot.png")
	img.save_png(out)
	print("saved ", out, " ", img.get_size())
	# 성능 예산 확인용 수치(드로우콜·삼각형·메모리). 그림자 패스를 포함한 한 프레임 값이다.
	var rs := RenderingServer
	print("STATS draw_calls=%d primitives=%d objects=%d video_mem=%.1fMB texture_mem=%.1fMB buffer_mem=%.1fMB" % [
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0,
	])
	get_tree().quit()


## 여러 성장 단계의 작물과 젖은 흙을 깔아 화면 확인용 농장을 만든다.
func _build_demo(farm: Node) -> void:
	var grid: FarmGrid = farm.get_node("FarmGrid")
	var data := {"cells": {}, "debris": {}}
	var crops := [&"turnip", &"carrot", &"potato"]
	# --crops=tomato,corn,watermelon → 그 작물로 세 줄(계절 화면용)
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("crops"):
		crops.clear()
		for c in args["crops"].split(","):
			crops.append(StringName(c))
	for row in 3:
		var crop := ItemDB.crop(crops[row])
		for x in 6:
			var age := mini(x, crop.total_days())
			if args.has("crops"):
				# 계절 작물 화면: 왼쪽 셋은 자라는 중, 오른쪽 셋은 다 자람
				age = crop.total_days() if x >= 3 else x * 3
			data["cells"]["%d,%d" % [2 + x, 2 + row]] = {"tilled": true, "watered": x % 2 == 0, "crop": String(crops[row]), "age": age}
	for x in 4:
		data["cells"]["%d,6" % (2 + x)] = {"tilled": true, "watered": x < 2, "crop": "", "age": 0}
	for p in [[11, 3, "stone"], [12, 7, "twig"], [9, 9, "weed"], [13, 2, "weed"], [10, 6, "stone"]]:
		data["debris"]["%d,%d" % [p[0], p[1]]] = p[2]
	if args.has("sprinklers"):
		data["sprinklers"] = ["8,3", "5,6"]
	grid.from_dict(data)
	var player: Player = farm.get_node("Player")
	player.global_position = Player.cell_center(Vector2i(5, 7))
	player.facing = Vector3.FORWARD
	Inventory.add_item(&"turnip", 6)
	Inventory.add_item(&"carrot_seeds", 5)


## --fast 로 꺼 둔 그리기를 다시 켜고, 그림자·구운 아이콘까지 자리를 잡게 몇 프레임 그린다.
func _draw_again(fast: bool) -> void:
	if not fast:
		return
	RenderingServer.render_loop_enabled = true
	for i in 8:
		await get_tree().process_frame
